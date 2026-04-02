import Combine
import Foundation

/// Service for managing app options and configuration from the server
@MainActor
class OptionsService: ObservableObject {
  static let shared = OptionsService()

  // MARK: - Published Properties

  @Published var isLoading = false
  @Published var options: [AppOption] = []
  @Published var error: Error?

  // MARK: - Private Properties

  private let apiClient = EnhancedAPIClient.shared
  private let cacheKey = "cached_options"
  private let cacheExpirationKey = "options_cache_expiration"
  private let cacheExpirationInterval: TimeInterval = 3600  // 1 hour

  // MARK: - Initialization

  private init() {
    loadCachedOptions()
  }

  // MARK: - Public Methods

  /// Fetch options from server with caching support
  func fetchOptions(forceRefresh: Bool = false) async {
    // Check cache first if not forcing refresh
    if !forceRefresh && isCacheValid() {
      return
    }

    isLoading = true
    error = nil

    do {
      let fetchedOptions = try await apiClient.fetchOptions()
      options = fetchedOptions
      cacheOptions(fetchedOptions)

      #if DEBUG
        print("[OptionsService] Fetched \(fetchedOptions.count) options")
        for option in fetchedOptions {
          print("[OptionsService] \(option.name): \(option.value.stringValue)")
        }
      #endif

    } catch {
      self.error = error

      #if DEBUG
        print("[OptionsService] Failed to fetch options: \(error)")
      #endif

      // If network fails, try to use cached data
      if options.isEmpty {
        loadCachedOptions()
      }
    }

    isLoading = false
  }

  /// Get option value by name
  /// - Parameter name: Option name
  /// - Returns: Option value or nil if not found
  func getOption(_ name: String) -> AppOption? {
    return options.first { $0.name == name }
  }

  /// Get string value for option
  /// - Parameters:
  /// - name: Option name
  /// - defaultValue: Default value if option not found
  /// - Returns: String value
  func getString(_ name: String, defaultValue: String = "") -> String {
    return getOption(name)?.value.stringValue ?? defaultValue
  }

  /// Get boolean value for option
  /// - Parameters:
  /// - name: Option name
  /// - defaultValue: Default value if option not found
  /// - Returns: Boolean value
  func getBool(_ name: String, defaultValue: Bool = false) -> Bool {
    return getOption(name)?.value.boolValue ?? defaultValue
  }

  /// Get minimum app version requirement
  var minimumAppVersion: String {
    return getString("opt_min_version", defaultValue: "1.0.0")
  }

  /// Get minimum required version
  var minimumRequiredVersion: String {
    return getString("req_min_version", defaultValue: "1.0.0")
  }

  /// Get default key region
  var defaultKeyRegion: String {
    return getString("default_key_region", defaultValue: "us")
  }

  /// Check if app is in fake mode
  var isFakeMode: Bool {
    return getBool("is_fake", defaultValue: false)
  }

  /// Get fake version string
  var fakeVersion: String {
    return getString("fake_version", defaultValue: "1.0.0")
  }

  /// Get technical works message
  var techWorksMessage: String {
    return getString("tech_works_message")
  }

  /// Get update message
  var updateMessage: String {
    return getString("update_message")
  }

  // MARK: - Private Methods

  private func loadCachedOptions() {
    guard let data = UserDefaults.standard.data(forKey: cacheKey),
      let cachedOptions = try? JSONDecoder().decode([AppOption].self, from: data)
    else {
      return
    }

    options = cachedOptions

    #if DEBUG
      print("[OptionsService] Loaded \(cachedOptions.count) cached options")
    #endif
  }

  private func cacheOptions(_ options: [AppOption]) {
    guard let data = try? JSONEncoder().encode(options) else { return }

    UserDefaults.standard.set(data, forKey: cacheKey)
    UserDefaults.standard.set(Date(), forKey: cacheExpirationKey)

    #if DEBUG
      print("[OptionsService] Cached \(options.count) options")
    #endif
  }

  private func isCacheValid() -> Bool {
    guard let expirationDate = UserDefaults.standard.object(forKey: cacheExpirationKey) as? Date
    else {
      return false
    }

    return Date().timeIntervalSince(expirationDate) < cacheExpirationInterval
  }
}

// MARK: - Convenience Extensions

extension OptionsService {

  /// Convenience method to check if version meets minimum requirement
  /// - Parameter currentVersion: Current app version
  /// - Returns: True if version meets requirements
  func meetsMinimumVersion(_ currentVersion: String) -> Bool {
    return compareVersions(currentVersion, minimumAppVersion) >= 0
  }

  /// Convenience method to check if version meets required version
  /// - Parameter currentVersion: Current app version
  /// - Returns: True if version meets required version
  func meetsRequiredVersion(_ currentVersion: String) -> Bool {
    return compareVersions(currentVersion, minimumRequiredVersion) >= 0
  }

  /// Compare two version strings
  /// - Parameters:
  /// - version1: First version
  /// - version2: Second version
  /// - Returns: -1 if version1 < version2, 0 if equal, 1 if version1 > version2
  private func compareVersions(_ version1: String, _ version2: String) -> Int {
    let v1Components = version1.split(separator: ".").compactMap { Int($0) }
    let v2Components = version2.split(separator: ".").compactMap { Int($0) }

    let maxCount = max(v1Components.count, v2Components.count)

    for i in 0..<maxCount {
      let v1Value = i < v1Components.count ? v1Components[i] : 0
      let v2Value = i < v2Components.count ? v2Components[i] : 0

      if v1Value < v2Value {
        return -1
      } else if v1Value > v2Value {
        return 1
      }
    }

    return 0
  }
}
