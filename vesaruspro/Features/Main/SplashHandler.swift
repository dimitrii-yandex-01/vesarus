import Combine
import Foundation
import SwiftUI

@MainActor
class SplashHandler: ObservableObject {
  @Published var statusMessage: String = "loading_settings".localized
  @Published var isError: Bool = false
  @Published var showOnboarding: Bool = false
  @Published var showAppOutdated: Bool = false

  func checkOnboarding() {
    // Onboarding moved to standard mode first switch
    startInitialization()
  }

  func startInitialization() {
    resetState()
    fetchRemoteConfig()
  }

  private func resetState() {
    isError = false
    statusMessage = "fetching_config".localized
  }

  private func fetchRemoteConfig() {
    RemoteConfigManager.shared.fetchConfig { [weak self] result in
      Task { @MainActor in
        guard let self = self else { return }

        switch result {
        case .success(let settings):
          self.handleRemoteConfigSuccess(settings)
        case .failure(let error):
          self.handleRemoteConfigFailure(error)
        }
      }
    }
  }

  private func handleRemoteConfigSuccess(_ settings: GlobalSettings) {
    if settings.isMaintenance {
      statusMessage = "maintenance_mode".localized
      isError = true
      return
    }

    if !isVersionValid(settings.minAppVersion) {
      withAnimation {
        showAppOutdated = true
      }
      return
    }

    // Activate the VPN system extension as early as possible.
    // This shows the "password dialog" on first install and is a no-op if already active.
    #if os(macOS)
      SystemExtensionManager.shared.activateIfNeeded()
    #endif

    // Load app options in parallel with device authentication
    Task {
      await loadAppOptions()
    }

    authenticateDevice()
  }

  private func loadAppOptions() async {
    statusMessage = "loading_options".localized

    let optionsService = OptionsService.shared
    await optionsService.fetchOptions()

    // Perform fake version check during app loading
    await performFakeVersionCheck(optionsService)

    #if DEBUG
      if let error = optionsService.error {
        print("[SplashHandler] Options loading failed: \(error)")
      } else {
        print("[SplashHandler] Options loaded successfully")
      }
    #endif

    // Options are loaded in background, no need to halt the app if they fail
    // The app can continue with cached/default values
  }

  private func performFakeVersionCheck(_ optionsService: OptionsService) async {
    guard let currentVersion = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String
    else {
      return
    }

    let fakeVersion = optionsService.fakeVersion
    let shouldHideButtons = (fakeVersion == currentVersion && !fakeVersion.isEmpty)

    // Store result globally for subscription view
    UserDefaults.standard.set(shouldHideButtons, forKey: "should_hide_subscription_buttons")

    #if DEBUG
      print("[SplashHandler] Fake version check:")
      print("[SplashHandler] Current version: \(currentVersion)")
      print("[SplashHandler] Fake version: \(fakeVersion)")
      print("[SplashHandler] Should hide buttons: \(shouldHideButtons)")
    #endif
  }

  private func handleRemoteConfigFailure(_ error: Error) {
    statusMessage = String(format: "config_error".localized, error.localizedDescription)
    isError = true
  }

  private func isVersionValid(_ minimumVersion: String) -> Bool {
    let currentVersion =
      Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "1.0.0"
    return compareVersions(currentVersion, minimumVersion)
  }

  private func authenticateDevice() {
    statusMessage = "authenticating".localized

    APIClient.shared.authenticateDevice { [weak self] result in
      Task { @MainActor in
        guard let self = self else { return }

        switch result {
        case .success(let token):
          UserDefaults.standard.set(token, forKey: "vpn_api_token")

          // Start automatic token refresh after successful authentication
          #if DEBUG
            print("[SplashHandler] Authentication successful, starting token refresh")
          #endif
          TokenRefreshManager.shared.startTokenRefresh()

          await self.loadRegionsAndServers(token: token)
        case .failure(let error):
          self.statusMessage = String(format: "auth_error".localized, error.localizedDescription)
          self.isError = true
        }
      }
    }
  }

  private func loadRegionsAndServers(token: String) async {
    statusMessage = "loading_regions".localized

    // Проверяем режим Agent - пропускаем загрузку регионов и проверку подписки
    let appModeManager = AppModeManager.shared
    if appModeManager.currentMode == .agent {
      #if DEBUG
        print("[SplashHandler] Agent Mode detected - skipping regions and subscription check")
      #endif

      // Для Agent Mode сразу переходим к основному экрану
      NotificationCenter.default.post(name: .splashLoadingCompleted, object: AppState.mainContent)
      return
    }

    // Use defaultKeyRegion from OptionsService if available, otherwise fallback to GlobalSettingsManager
    let defaultRegion =
      OptionsService.shared.defaultKeyRegion.isEmpty
      ? GlobalSettingsManager.shared.defaultRegion : OptionsService.shared.defaultKeyRegion

    #if DEBUG
      print("[SplashHandler] Using default region: \(defaultRegion)")
    #endif

    await RegionServerManager.shared.setupInitialRegionAndServer(defaultRegionCode: defaultRegion)

    guard !RegionServerManager.shared.regions.isEmpty else {
      statusMessage = "regions_load_error".localized
      isError = true
      return
    }

    // Setup traffic limiting for selected region
    if let selectedRegion = RegionServerManager.shared.selectedRegion {
      if selectedRegion.trafficLimited {
        TrafficLimitManager.shared.setTrafficLimited(true, for: selectedRegion.code)
      } else {
        TrafficLimitManager.shared.setTrafficLimited(false, for: selectedRegion.code)
      }
    }

    checkSubscription(token: token)
  }

  private func checkSubscription(token: String) {
    statusMessage = "checking_subscription".localized

    #if DEBUG
      print("[SplashHandler.checkSubscription] Starting subscription check")
      print("[SplashHandler.checkSubscription] Token: \(token.prefix(20))...")
    #endif

    APIClient.shared.checkSubscription(token: token) { [self] result in
      #if DEBUG
        print("[SplashHandler.checkSubscription] Completion handler called")
      #endif

      Task { @MainActor [self] in
        #if DEBUG
          print("[SplashHandler.checkSubscription] Inside Task @MainActor")
          print("[SplashHandler.checkSubscription] Processing result")
        #endif

        switch result {
        case .success(let subInfo):
          #if DEBUG
            print("[SplashHandler.checkSubscription] Subscription API success:")
            print("[SplashHandler.checkSubscription] ID: \(subInfo.id)")
            print("[SplashHandler.checkSubscription] Name: \(subInfo.name)")
            print("[SplashHandler.checkSubscription] Is Active: \(subInfo.isActive)")
            print("[SplashHandler.checkSubscription] Active Until: \(subInfo.activeUntil)")
            print(
              "[SplashHandler.checkSubscription] Devices: \(subInfo.devicesCount)/\(subInfo.maxDevices ?? -1)"
            )
            print("[SplashHandler.checkSubscription] Role: \(subInfo.role)")
          #endif
          self.handleSubscriptionSuccess(subInfo)
        case .failure(let error):
          #if DEBUG
            print("[SplashHandler.checkSubscription] Subscription check failed: \(error)")
          #endif
          NotificationCenter.default.post(
            name: .splashLoadingCompleted, object: AppState.mainContent)
        }
      }
    }
  }

  private func handleSubscriptionSuccess(_ subInfo: SubscriptionInfo) {
    #if DEBUG
      print("[SplashHandler.handleSubscriptionSuccess] Method called!")
      print("[SplashHandler.handleSubscriptionSuccess] Saving subscription data to UserDefaults:")
      print("[SplashHandler.handleSubscriptionSuccess] subscription_active = \(subInfo.isActive)")
      print(
        "[SplashHandler.handleSubscriptionSuccess] subscription_expiry_date = \(subInfo.formattedExpirationDate)"
      )
      print(
        "[SplashHandler.handleSubscriptionSuccess] subscription_active_until = \(subInfo.activeUntil)"
      )
    #endif

    UserDefaults.standard.set(subInfo.isActive, forKey: "subscription_active")
    UserDefaults.standard.set(subInfo.formattedExpirationDate, forKey: "subscription_expiry_date")
    UserDefaults.standard.set(subInfo.activeUntil, forKey: "subscription_active_until")
    UserDefaults.standard.set(subInfo.role, forKey: "subscription_role")

    #if DEBUG
      print("[SplashHandler.handleSubscriptionSuccess] Data saved to UserDefaults")
      print("[SplashHandler.handleSubscriptionSuccess] Verifying saved values:")
      print(
        "[SplashHandler.handleSubscriptionSuccess] subscription_active = \(UserDefaults.standard.bool(forKey: "subscription_active"))"
      )
      print(
        "[SplashHandler.handleSubscriptionSuccess] subscription_expiry_date = \(UserDefaults.standard.string(forKey: "subscription_expiry_date") ?? "nil")"
      )
      print(
        "[SplashHandler.handleSubscriptionSuccess] subscription_active_until = \(UserDefaults.standard.string(forKey: "subscription_active_until") ?? "nil")"
      )
    #endif

    let targetState: AppState = subInfo.isActive ? .mainContent : .paywall

    #if DEBUG
      print(
        "[SplashHandler.handleSubscriptionSuccess] Target app state: \(targetState == .mainContent ? "MainContent" : "Paywall")"
      )
    #endif

    if subInfo.isActive {
      statusMessage = "welcome_back".localized
      DispatchQueue.main.asyncAfter(deadline: .now() + SplashConstants.welcomeDelay) {
        NotificationCenter.default.post(name: .splashLoadingCompleted, object: targetState)
      }
    } else {
      NotificationCenter.default.post(name: .splashLoadingCompleted, object: targetState)
    }
  }

  private func compareVersions(_ currentVersion: String, _ minimumVersion: String) -> Bool {
    let currentComponents = currentVersion.split(separator: ".").compactMap { Int($0) }
    let minimumComponents = minimumVersion.split(separator: ".").compactMap { Int($0) }

    let maxLength = max(currentComponents.count, minimumComponents.count)
    let current =
      currentComponents + Array(repeating: 0, count: maxLength - currentComponents.count)
    let minimum =
      minimumComponents + Array(repeating: 0, count: maxLength - minimumComponents.count)

    for i in 0..<maxLength {
      if current[i] > minimum[i] {
        return true
      } else if current[i] < minimum[i] {
        return false
      }
    }

    return true
  }
}

// MARK: - Constants
enum SplashConstants {
  static let welcomeDelay: TimeInterval = 0.5
  static let animationSize: CGFloat = 300
  static let bottomPadding: CGFloat = 50
  static let spacing: CGFloat = 20
  static let errorSpacing: CGFloat = 15
  static let appStoreURL = "https://apps.apple.com/app/vezaruspro/id6770987814"
}

// MARK: - Notifications
extension Notification.Name {
  static let splashLoadingCompleted = Notification.Name("splashLoadingCompleted")
}
