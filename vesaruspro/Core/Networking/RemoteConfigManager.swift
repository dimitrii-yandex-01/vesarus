import Combine
import FirebaseCore
import FirebaseRemoteConfig
import Foundation

enum ConfigError: LocalizedError {
  case invalidBackendURL
  case invalidVersion
  case fetchTimeout
  case configurationInvalid
  case firebaseNotConfigured

  var errorDescription: String? {
    switch self {
    case .invalidBackendURL:
      return NSLocalizedString(
        "invalid_backend_url", value: "Invalid backend URL", comment: "Invalid backend URL error")
    case .invalidVersion:
      return NSLocalizedString(
        "invalid_version", value: "Invalid app version", comment: "Invalid version error")
    case .fetchTimeout:
      return NSLocalizedString(
        "fetch_timeout", value: "Configuration fetch timeout", comment: "Fetch timeout error")
    case .configurationInvalid:
      return NSLocalizedString(
        "configuration_invalid", value: "Configuration is invalid",
        comment: "Configuration invalid error")
    case .firebaseNotConfigured:
      return NSLocalizedString(
        "firebase_not_configured", value: "Firebase not configured",
        comment: "Firebase not configured error")
    }
  }
}

private enum Environment {
  static var current: EnvironmentType {
    #if DEBUG
      return .development
    #else
      return .production
    #endif
  }

  enum EnvironmentType {
    case development, production

    var minimumFetchInterval: TimeInterval {
      switch self {
      case .development: return 0
      case .production: return 3600  // 1 hour
      }
    }
  }
}

class RemoteConfigManager: ObservableObject {
  static let shared = RemoteConfigManager()

  @Published var globalSettings: GlobalSettings?
  @Published var isError: Bool = false

  private lazy var remoteConfig: RemoteConfig = {
    let config = RemoteConfig.remoteConfig()
    return config
  }()

  private let configQueue = DispatchQueue(label: "remoteConfig", qos: .utility)
  private let configLock = NSLock()
  private var _isConfigured = false

  private var isConfigured: Bool {
    get { configLock.withLock { _isConfigured } }
    set { configLock.withLock { _isConfigured = newValue } }
  }

  private init() {}

  private func configureRemoteConfig() throws {
    guard !isConfigured else { return }
    guard FirebaseApp.app() != nil else {
      throw ConfigError.firebaseNotConfigured
    }

    isConfigured = true
    let settings = RemoteConfigSettings()
    settings.minimumFetchInterval = Environment.current.minimumFetchInterval
    remoteConfig.configSettings = settings

    // Default values - should be fetched from Firebase
    let defaults: [String: NSObject] = [
      "backend_url": "" as NSObject,
      "backendUrl": "" as NSObject,
      "backendUrls": "" as NSObject,
      "is_maintenance": false as NSObject,
      "min_app_version": "1.0.0" as NSObject,
      "default_region_code": "" as NSObject,
      "review_mode": false as NSObject,
      "privacy_policy_url": "" as NSObject,
      "privacyPolicyUrl": "" as NSObject,
      "supportUrl": "" as NSObject,
      "usageRulesUrl": "" as NSObject,
      "accountUrl": "" as NSObject,
      "siteUrl": "" as NSObject,
    ]
    remoteConfig.setDefaults(defaults)
  }

  private func validateConfiguration(_ settings: GlobalSettings) throws {
    if let backendURL = settings.backendURL, !backendURL.isEmpty {
      guard URL(string: backendURL) != nil else {
        throw ConfigError.invalidBackendURL
      }
    }

    guard !settings.minAppVersion.isEmpty else {
      throw ConfigError.invalidVersion
    }
  }

  func fetchConfig(completion: @escaping (Result<GlobalSettings, Error>) -> Void) {
    configQueue.async { [weak self] in
      guard let self = self else { return }

      do {
        try self.configureRemoteConfig()
      } catch {
        DispatchQueue.main.async {
          self.isError = true
          completion(.failure(error))
        }
        return
      }

      self.fetchWithRetry(attempt: 0, completion: completion)
    }
  }

  private func fetchWithRetry(
    attempt: Int, completion: @escaping (Result<GlobalSettings, Error>) -> Void
  ) {
    let maxAttempts = 3

    remoteConfig.fetch { [weak self] status, error in
      guard let self = self else { return }

      if let error = error, attempt < maxAttempts {
        let delay = pow(2.0, Double(attempt))
        self.configQueue.asyncAfter(deadline: .now() + delay) {
          self.fetchWithRetry(attempt: attempt + 1, completion: completion)
        }
        return
      }

      if let error = error {
        DispatchQueue.main.async {
          self.isError = true
          completion(.failure(error))
        }
        return
      }

      self.remoteConfig.activate { [weak self] changed, activationError in
        guard let self = self else { return }

        if let activationError = activationError {
          DispatchQueue.main.async {
            completion(.failure(activationError))
          }
          return
        }

        let settings = self.createGlobalSettings()

        do {
          try self.validateConfiguration(settings)
        } catch {
          DispatchQueue.main.async {
            completion(.failure(error))
          }
          return
        }

        DispatchQueue.main.async {
          self.globalSettings = settings
          self.updateAPIClient(with: settings)
          completion(.success(settings))
        }
      }
    }
  }

  private func createGlobalSettings() -> GlobalSettings {
    let backendURL = remoteConfig["backend_url"].stringValue
    let isMaintenance = remoteConfig["is_maintenance"].boolValue
    let minVersion = remoteConfig["min_app_version"].stringValue
    let defaultRegion = remoteConfig["default_region_code"].stringValue
    let reviewMode = remoteConfig["review_mode"].boolValue
    let privacyURL = remoteConfig["privacyPolicyUrl"].stringValue
    let supportURL = remoteConfig["supportUrl"].stringValue
    let backendUrls = remoteConfig["backendUrls"].stringValue
    let usageRulesURL = remoteConfig["usageRulesUrl"].stringValue
    let accountURL = remoteConfig["accountUrl"].stringValue
    let siteURL = remoteConfig["siteUrl"].stringValue

    // Debug: Print account URL value
    print("[DEBUG] Firebase accountUrl value: '\(accountURL)'")

    return GlobalSettings(
      isMaintenance: isMaintenance,
      minAppVersion: minVersion,
      defaultRegionCode: defaultRegion,
      reviewMode: reviewMode,
      privacyPolicyURL: privacyURL,
      supportURL: supportURL,
      backendURL: backendURL,
      backendUrls: backendUrls,
      usageRulesURL: usageRulesURL,
      accountURL: accountURL,
      siteURL: siteURL
    )
  }

  private func updateAPIClient(with settings: GlobalSettings) {
    if let backendURL = settings.backendURL, !backendURL.isEmpty {
      APIClient.shared.configure(url: backendURL)
    }

    if let backendUrls = settings.backendUrls, !backendUrls.isEmpty {
      APIClient.shared.configureBackupURLs(from: backendUrls)
    }
  }

  func getBackendURL() -> String? {
    do {
      try configureRemoteConfig()
    } catch {
      return nil
    }

    let backendUrl = remoteConfig["backend_url"].stringValue
    if !backendUrl.isEmpty {
      return backendUrl
    }

    let alternativeUrl = remoteConfig["backendUrl"].stringValue
    if !alternativeUrl.isEmpty {
      return alternativeUrl
    }

    return nil
  }
}
