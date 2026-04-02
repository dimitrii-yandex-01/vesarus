import AppKit
import Combine
import Foundation
import NetworkExtension
import WireGuardKit

class VPNManager: NSObject, ObservableObject {
  static let shared = VPNManager()

  @Published var status: TunnelStatus = .inactive
  @Published var isConnected: Bool = false
  @Published var availableRegions: [Region] = []
  @Published var errorMessage: String?

  var providerManager: NETunnelProviderManager?
  private var providerBundleIdentifier: String?
  private var serverAddress: String?
  private let queue = DispatchQueue(label: "com.vesaruspro.vpnmanager", qos: .userInitiated)
  private var isAttemptingConnection = false

  private override init() {
    super.init()
    loadProviderManager()
    startObservingTunnelStatus()
  }

  deinit {
    NotificationCenter.default.removeObserver(self)
  }

  func loadProviderManager() {
    // Сначала очищаем дубликаты, потом загружаем
    cleanupDuplicateTunnels { [weak self] cleanupError in
      if let cleanupError = cleanupError {
        NSLog("VesarusPro: Cleanup error (non-critical): \(cleanupError)")
      }

      // Теперь загружаем менеджер
      NETunnelProviderManager.loadAllFromPreferences { [weak self] managers, error in
        guard let self = self else { return }

        if let error = error {
          #if DEBUG
            print("Error loading VPN profiles: \(error)")
          #endif
          return
        }

        DispatchQueue.main.async {
          // Найти существующий туннель VesarusPro или создать новый
          if let existingManager = managers?.first(where: {
            $0.localizedDescription == "VesarusPro VPN"
          }) {
            self.providerManager = existingManager
          } else {
            self.providerManager = managers?.first ?? NETunnelProviderManager()
          }
          self.updateStatus()

          #if DEBUG
            print("VPN Provider Manager loaded. Status: \(self.currentStatus())")
            print("Total managers found: \(managers?.count ?? 0)")
          #endif
        }
      }
    }
  }

  func hasValidProfile(completion: @escaping (Bool) -> Void) {
    #if DEBUG
      print("[VPNManager.hasValidProfile] Checking for existing profile...")
    #endif

    // Always check from system preferences, not from cached manager
    NETunnelProviderManager.loadAllFromPreferences { [weak self] managers, error in
      guard let self = self else {
        completion(false)
        return
      }

      if let error = error {
        #if DEBUG
          print("[VPNManager.hasValidProfile] Error loading: \(error)")
        #endif
        completion(false)
        return
      }

      // Look for VesarusPro profile
      if let manager = managers?.first(where: { $0.localizedDescription == "VesarusPro VPN" }) {
        #if DEBUG
          print("[VPNManager.hasValidProfile] Found profile: isEnabled=\(manager.isEnabled)")
          print(
            "[VPNManager.hasValidProfile] Has protocol config: \(manager.protocolConfiguration != nil)"
          )
        #endif

        // Update our cached manager
        DispatchQueue.main.async {
          self.providerManager = manager
        }

        // Profile exists and is properly configured
        let isValid = manager.protocolConfiguration != nil
        completion(isValid)
      } else {
        #if DEBUG
          print("[VPNManager.hasValidProfile] No VesarusPro profile found")
          print("[VPNManager.hasValidProfile] Total managers: \(managers?.count ?? 0)")
        #endif
        completion(false)
      }
    }
  }

  func needsProfileUpdate(for newConfig: String, completion: @escaping (Bool) -> Void) {
    #if DEBUG
      print("[VPNManager.needsProfileUpdate] Checking if update needed...")
    #endif

    NETunnelProviderManager.loadAllFromPreferences { [weak self] managers, error in
      guard let self = self else {
        completion(true)
        return
      }

      if let error = error {
        #if DEBUG
          print("[VPNManager.needsProfileUpdate] Error loading: \(error)")
        #endif
        completion(true)
        return
      }

      guard let manager = managers?.first(where: { $0.localizedDescription == "VesarusPro VPN" }),
        let protocolConfig = manager.protocolConfiguration as? NETunnelProviderProtocol
      else {
        #if DEBUG
          print("[VPNManager.needsProfileUpdate] No profile found, needs creation")
        #endif
        completion(true)
        return
      }

      // Try to get existing config from Keychain
      if let passwordReference = protocolConfig.passwordReference,
        let existingConfig = Keychain.openReference(called: passwordReference)
      {

        // Also force update if network settings are wrong (e.g. old profile had includeAllNetworks=true)
        if protocolConfig.includeAllNetworks == true {
          #if DEBUG
            print(
              "[VPNManager.needsProfileUpdate] includeAllNetworks=true on existing profile — forcing update"
            )
          #endif
          completion(true)
          return
        }

        // Compare configs
        let needsUpdate = existingConfig != newConfig

        #if DEBUG
          if needsUpdate {
            print("[VPNManager.needsProfileUpdate] Config changed, update needed")
          } else {
            print("[VPNManager.needsProfileUpdate] Config unchanged, no update needed")
          }
        #endif

        completion(needsUpdate)
      } else {
        // Can't read existing config, assume update needed
        #if DEBUG
          print("[VPNManager.needsProfileUpdate] Can't read existing config, update needed")
        #endif
        completion(true)
      }
    }
  }

  // Request VPN permission explicitly (useful for first-time setup)
  func requestVPNPermission(completion: @escaping (Bool) -> Void) {
    #if DEBUG
      print("[VPNManager.requestVPNPermission] Requesting VPN permission...")
    #endif

    NETunnelProviderManager.loadAllFromPreferences { [weak self] managers, error in
      guard let self = self else { return }

      if let error = error {
        #if DEBUG
          print("[VPNManager.requestVPNPermission] Error loading managers: \\(error)")
        #endif
        completion(false)
        return
      }

      // If profile exists, permission already granted
      if let existingManager = managers?.first(where: {
        $0.localizedDescription == "VesarusPro VPN"
      }) {
        #if DEBUG
          print("[VPNManager.requestVPNPermission] Profile exists, permission already granted")
        #endif
        self.providerManager = existingManager
        completion(true)
        return
      }

      // Create minimal profile to trigger permission dialog
      let manager = NETunnelProviderManager()
      let protocolConfig = NETunnelProviderProtocol()

      guard let bundleId = Bundle.main.bundleIdentifier else {
        completion(false)
        return
      }

      protocolConfig.providerBundleIdentifier = "\\(bundleId).network-extension"
      protocolConfig.serverAddress = "Setup"

      manager.protocolConfiguration = protocolConfig
      manager.localizedDescription = "VesarusPro VPN"
      manager.isEnabled = true

      #if DEBUG
        print("[VPNManager.requestVPNPermission] Saving minimal profile to trigger permission...")
      #endif

      // This save will trigger the macOS permission dialog
      manager.saveToPreferences { error in
        if let error = error {
          #if DEBUG
            print("[VPNManager.requestVPNPermission] Error saving: \\(error)")
          #endif
          completion(false)
        } else {
          #if DEBUG
            print("[VPNManager.requestVPNPermission] Permission granted!")
          #endif

          DispatchQueue.main.async {
            self.providerManager = manager
          }
          completion(true)
        }
      }
    }
  }

  private func updateStatus() {
    guard let connection = providerManager?.connection else {
      status = .inactive
      isConnected = false
      return
    }

    status = mapNEVPNStatusToTunnelStatus(connection.status)
    isConnected = (connection.status == .connected || connection.status == .connecting)
  }

  func currentStatus() -> String {
    guard let connection = providerManager?.connection else {
      return "disconnected"
    }
    return onVpnStatusChangedString(notification: connection.status)
  }

  private func onVpnStatusChangedString(notification: NEVPNStatus) -> String {
    switch notification {
    case .connected:
      return "connected"
    case .connecting:
      return "connecting"
    case .disconnected:
      return "disconnected"
    case .disconnecting:
      return "disconnecting"
    case .invalid:
      return "invalid"
    case .reasserting:
      return "reasserting"
    @unknown default:
      return "disconnected"
    }
  }

  private func mapNEVPNStatusToTunnelStatus(_ status: NEVPNStatus) -> TunnelStatus {
    switch status {
    case .connected:
      return .active
    case .connecting:
      return .activating
    case .disconnected:
      return .inactive
    case .disconnecting:
      return .deactivating
    case .reasserting:
      return .reasserting
    case .invalid:
      return .inactive
    @unknown default:
      return .inactive
    }
  }

  private func startObservingTunnelStatus() {
    NotificationCenter.default.addObserver(
      self, selector: #selector(vpnStatusDidChange), name: .NEVPNStatusDidChange, object: nil)
  }

  @objc private func vpnStatusDidChange(_ notification: Notification) {
    guard let connection = notification.object as? NEVPNConnection,
      let manager = providerManager,
      manager.connection === connection
    else { return }

    DispatchQueue.main.async { [weak self] in
      guard let self = self else { return }
      self.updateStatus()

      #if DEBUG
        let statusString = self.currentStatus()
        print("VPN Status changed: \(statusString)")

        if let connectedDate = connection.connectedDate {
          print(" Connected since: \(connectedDate)")
        }
      #endif

      // Check for errors or disconnection
      if connection.status == .invalid && self.status != .inactive {
        #if DEBUG
          print(" Connection invalid during active state")
        #endif
        self.isAttemptingConnection = false
        self.errorMessage = "vpn_setup_needed".localizedDynamic
      } else if connection.status == .disconnected {
        if self.isAttemptingConnection {
          // Tunnel started but immediately failed — extension error or routing issue
          self.isAttemptingConnection = false
          #if DEBUG
            print(" VPN failed to start (connecting → disconnected immediately)")
          #endif
          self.errorMessage = "vpn_extension_not_approved".localizedDynamic
          // Open System Settings automatically only if extension was never approved before.
          // Once approved, UserDefaults["vpn_extension_approved"] is set to true in
          // vpnStatusDidChange(.connected), so we don't spam the user on every failure.
          let wasEverApproved = UserDefaults.standard.bool(forKey: "vpn_extension_approved")
          if !wasEverApproved {
            #if os(macOS)
              if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security") {
                NSWorkspace.shared.open(url)
              }
            #endif
          }
        } else {
          #if DEBUG
            print(" VPN disconnected")
          #endif
          self.errorMessage = nil  // Clear error on normal disconnect
        }
      }

      if connection.status == .connected {
        self.isAttemptingConnection = false
        // Mark extension as approved so we stop auto-opening System Settings
        UserDefaults.standard.set(true, forKey: "vpn_extension_approved")
        #if DEBUG
          print(" VPN is now active and routing traffic")
        #endif
        HeartbeatService.shared.startHeartbeat()
      } else if connection.status == .disconnected {
        HeartbeatService.shared.stopHeartbeat()
      }
    }
  }

  // MARK: - VPN Configuration

  // Method for creating/updating configuration (Flutter-like approach)
  func configureVPN(
    serverAddress: String?,
    wgQuickConfig: String,
    completion: @escaping (Bool) -> Void
  ) {
    #if DEBUG
      print("[VPNManager.configureVPN] Called with config length: \(wgQuickConfig.count)")
    #else
      NSLog("[VPNManager.configureVPN] Called with config length: \(wgQuickConfig.count)")
    #endif

    // Parse config first to validate
    #if DEBUG
      print("[VPNManager.configureVPN] Config length: \(wgQuickConfig.count)")
      print("[VPNManager.configureVPN] Config preview:\n\(wgQuickConfig.prefix(500))")
    #endif

    do {
      let _ = try TunnelConfiguration(fromWgQuickConfig: wgQuickConfig, called: "VesarusPro")
    } catch {
      #if DEBUG
        print("[VPNManager.configureVPN] ERROR: Failed to parse config: \(error)")
      #else
        NSLog(
          "[VPNManager.configureVPN] ERROR: Failed to parse config: \(error.localizedDescription)")
      #endif
      completion(false)
      return
    }

    #if DEBUG
      print("[VPNManager.configureVPN] Config parsed successfully")
    #else
      NSLog("[VPNManager.configureVPN] Config parsed successfully")
    #endif

    // Проверяем, существует ли профиль VesarusPro
    NETunnelProviderManager.loadAllFromPreferences { [weak self] existingManagers, error in
      guard let self = self else { return }

      if let error = error {
        #if DEBUG
          print("[VPNManager.configureVPN] Error loading profiles: \(error)")
        #endif
        // Если ошибка загрузки, создаем новый профиль
        self.createNewVPNProfile(
          serverAddress: serverAddress, wgQuickConfig: wgQuickConfig, completion: completion)
        return
      }

      // Ищем существующий профиль VesarusPro
      if let existingManager = existingManagers?.first(where: {
        $0.localizedDescription == "VesarusPro VPN"
      }) {
        #if DEBUG
          print(
            "[VPNManager.configureVPN] Found existing VesarusPro profile, checking if update needed..."
          )
        #endif

        // Проверяем, нужно ли обновлять конфигурацию
        self.needsProfileUpdate(for: wgQuickConfig) { needsUpdate in
          if needsUpdate {
            #if DEBUG
              print("[VPNManager.configureVPN] Config changed, updating existing profile...")
            #endif
            // Обновляем существующий профиль
            self.updateExistingProfile(
              existingManager, serverAddress: serverAddress, wgQuickConfig: wgQuickConfig,
              completion: completion)
          } else {
            #if DEBUG
              print("[VPNManager.configureVPN] Config unchanged, using existing profile")
            #endif
            // Конфигурация не изменилась, используем существующий профиль
            DispatchQueue.main.async {
              self.providerManager = existingManager
              completion(true)
            }
          }
        }
      } else {
        #if DEBUG
          print("[VPNManager.configureVPN] No VesarusPro profile found, creating new one")
          if let managers = existingManagers, !managers.isEmpty {
            print("[VPNManager.configureVPN] Found \(managers.count) other profiles:")
            for manager in managers {
              print("[VPNManager.configureVPN] - \(manager.localizedDescription ?? "unnamed")")
            }
          }
        #endif
        // Нет профиля VesarusPro, создаем новый
        self.createNewVPNProfile(
          serverAddress: serverAddress, wgQuickConfig: wgQuickConfig, completion: completion)
      }
    }
  }

  private func updateExistingProfile(
    _ manager: NETunnelProviderManager,
    serverAddress: String?,
    wgQuickConfig: String,
    completion: @escaping (Bool) -> Void
  ) {
    #if DEBUG
      print("[VPNManager.updateExistingProfile] Updating existing VPN profile")
      print("[VPNManager.updateExistingProfile] Manager isEnabled: \(manager.isEnabled)")
      print(
        "[VPNManager.updateExistingProfile] Connection status: \(manager.connection.status.rawValue)"
      )
    #endif

    guard let protocolConfig = manager.protocolConfiguration as? NETunnelProviderProtocol else {
      #if DEBUG
        print("[VPNManager.updateExistingProfile] No protocol config found, recreating profile")
      #endif
      // Если нет конфигурации, создаем новый профиль
      createNewVPNProfile(
        serverAddress: serverAddress, wgQuickConfig: wgQuickConfig, completion: completion)
      return
    }

    // Если VPN подключен, сначала отключаем
    let wasConnected =
      manager.connection.status == .connected || manager.connection.status == .connecting
    if wasConnected {
      #if DEBUG
        print("[VPNManager.updateExistingProfile] VPN is connected, disconnecting before update...")
      #endif
      manager.connection.stopVPNTunnel()
      // Даем время на отключение
      DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) {
        self.performProfileUpdate(
          manager: manager, protocolConfig: protocolConfig, serverAddress: serverAddress,
          wgQuickConfig: wgQuickConfig, wasConnected: wasConnected, completion: completion)
      }
    } else {
      performProfileUpdate(
        manager: manager, protocolConfig: protocolConfig, serverAddress: serverAddress,
        wgQuickConfig: wgQuickConfig, wasConnected: false, completion: completion)
    }
  }

  private func performProfileUpdate(
    manager: NETunnelProviderManager,
    protocolConfig: NETunnelProviderProtocol,
    serverAddress: String?,
    wgQuickConfig: String,
    wasConnected: Bool,
    completion: @escaping (Bool) -> Void
  ) {
    #if DEBUG
      print("[VPNManager.performProfileUpdate] Updating configuration...")
    #endif

    // Обновляем конфигурацию
    protocolConfig.serverAddress = serverAddress ?? "Unspecified"
    protocolConfig.providerConfiguration = [
      "WgQuickConfig": wgQuickConfig
    ]

    // Обновляем в Keychain
    let tunnelName = "VesarusPro"
    let previousReference = protocolConfig.passwordReference
    protocolConfig.passwordReference = Keychain.makeReference(
      containing: wgQuickConfig,
      called: tunnelName,
      previouslyReferencedBy: previousReference
    )

    // ВАЖНО: includeAllNetworks = false — при true NECP политика блокирует UDP
    // трафик WireGuard ещё до установки туннеля, что приводит к немедленному отключению.
    // AllowedIPs = 0.0.0.0/0 в конфиге обеспечивает маршрутизацию всего трафика через VPN.
    protocolConfig.includeAllNetworks = false
    protocolConfig.excludeLocalNetworks = true
    protocolConfig.enforceRoutes = true
    protocolConfig.disconnectOnSleep = false

    #if DEBUG
      print(
        "[VPNManager.performProfileUpdate] Network settings: includeAllNetworks=false, excludeLocalNetworks=true, enforceRoutes=true"
      )
    #endif

    manager.protocolConfiguration = protocolConfig
    manager.isEnabled = true

    #if DEBUG
      print(
        "[VPNManager.performProfileUpdate] Saving updated profile (isEnabled: \(manager.isEnabled))..."
      )
    #endif

    manager.saveToPreferences { [weak self] error in
      guard let self = self else { return }

      if let error = error {
        #if DEBUG
          print("[VPNManager.performProfileUpdate] Error saving: \(error)")
        #endif
        DispatchQueue.main.async {
          completion(false)
        }
        return
      }

      #if DEBUG
        print("[VPNManager.performProfileUpdate] Profile updated successfully")
      #endif

      // Перезагружаем профиль из preferences для получения актуального состояния
      manager.loadFromPreferences { loadError in
        DispatchQueue.main.async {
          if let loadError = loadError {
            #if DEBUG
              print("[VPNManager.performProfileUpdate] Error reloading: \(loadError)")
            #endif
          }

          // Обновляем наш кэшированный менеджер
          self.providerManager = manager
          self.updateStatus()

          #if DEBUG
            print(
              "[VPNManager.performProfileUpdate] Update complete (wasConnected: \(wasConnected))")
          #endif

          completion(true)
        }
      }
    }
  }

  private func createNewVPNProfile(
    serverAddress: String?,
    wgQuickConfig: String,
    completion: @escaping (Bool) -> Void
  ) {
    #if DEBUG
      print("[VPNManager.createNewVPNProfile] Creating new VPN profile")
    #endif

    let tunnelManager = NETunnelProviderManager()
    let protocolConfiguration = NETunnelProviderProtocol()

    guard let bundleId = Bundle.main.bundleIdentifier else {
      #if DEBUG
        NSLog("Error: Could not determine bundle identifier")
      #endif
      DispatchQueue.main.async { completion(false) }
      return
    }

    #if DEBUG
      NSLog("Using bundle id: \(bundleId).network-extension")
    #endif

    protocolConfiguration.providerBundleIdentifier = "\(bundleId).network-extension"
    protocolConfiguration.serverAddress = serverAddress ?? "Unspecified"
    protocolConfiguration.providerConfiguration = [
      "WgQuickConfig": wgQuickConfig
    ]

    // ALSO save to Keychain for macOS compatibility
    let tunnelName = "VesarusPro"
    protocolConfiguration.passwordReference = Keychain.makeReference(
      containing: wgQuickConfig,
      called: tunnelName,
      previouslyReferencedBy: nil  // Новый профиль, старого reference нет
    )

    // Configure network settings for macOS
    // ВАЖНО: includeAllNetworks = false — при true NECP блокирует UDP WireGuard до старта туннеля
    protocolConfiguration.includeAllNetworks = false
    protocolConfiguration.excludeLocalNetworks = true
    protocolConfiguration.enforceRoutes = true
    protocolConfiguration.disconnectOnSleep = false

    tunnelManager.protocolConfiguration = protocolConfiguration
    tunnelManager.localizedDescription = "VesarusPro VPN"
    tunnelManager.isEnabled = true

    #if DEBUG
      print(
        "[VPNManager.createNewVPNProfile] Saving new profile to preferences - this should trigger permission request"
      )
    #endif

    tunnelManager.saveToPreferences { [weak self] error in
      guard let self = self else { return }

      if let error = error {
        NSLog("Error (saveToPreferences): \(error)")
        DispatchQueue.main.async { completion(false) }
      } else {
        #if DEBUG
          print(
            "[VPNManager.createNewVPNProfile] Profile saved successfully, loading from preferences")
        #endif

        tunnelManager.loadFromPreferences { error in
          if let error = error {
            NSLog("Error (loadFromPreferences): \(error)")
            DispatchQueue.main.async { completion(false) }
          } else {
            // Update manager reference
            DispatchQueue.main.async {
              self.providerManager = tunnelManager
              self.updateStatus()

              NSLog("VPN Profile created successfully. Ready to connect.")
              NSLog("Status: \(self.currentStatus())")
              completion(true)
            }
          }
        }
      }
    }
  }

  // Method for creating/updating configuration (old approach for compatibility)
  func saveProfile(wgConfig: String, completion: @escaping (Error?) -> Void) {
    #if DEBUG
      print("[VPNManager.saveProfile] Called with config length: \(wgConfig.count)")
      print("[VPNManager.saveProfile] Delegating to configureVPN for smart profile management")
    #else
      NSLog("[VPNManager.saveProfile] Called with config length: \(wgConfig.count)")
    #endif

    // Parse config first to validate and extract server address
    guard
      let tunnelConfiguration = try? TunnelConfiguration(
        fromWgQuickConfig: wgConfig, called: "VesarusPro")
    else {
      let error = NSError(
        domain: "VPNManager", code: -1,
        userInfo: [NSLocalizedDescriptionKey: "Invalid WireGuard config"])
      #if DEBUG
        print("[VPNManager.saveProfile] ERROR: Failed to parse config")
      #else
        NSLog("[VPNManager.saveProfile] ERROR: Failed to parse config")
      #endif
      completion(error)
      return
    }

    #if DEBUG
      print("[VPNManager.saveProfile] Config parsed successfully")
    #endif

    // Extract server address from first peer endpoint
    let serverAddress: String
    if let endpoint = tunnelConfiguration.peers.first?.endpoint {
      serverAddress = endpoint.stringRepresentation
    } else {
      serverAddress = "Unspecified"
    }

    #if DEBUG
      print("[VPNManager.saveProfile] Server address: \(serverAddress)")
    #endif

    // Use the new configureVPN method which handles profile existence check
    configureVPN(serverAddress: serverAddress, wgQuickConfig: wgConfig) { success in
      if success {
        #if DEBUG
          print("[VPNManager.saveProfile] Profile configured successfully")
        #endif
        completion(nil)
      } else {
        #if DEBUG
          print("[VPNManager.saveProfile] Profile configuration failed")
        #endif
        let error = NSError(
          domain: "VPNManager", code: -3,
          userInfo: [NSLocalizedDescriptionKey: "Failed to configure VPN profile"])
        completion(error)
      }
    }
  }

  private func loadAllManagers(completion: @escaping ([NETunnelProviderManager]?, Error?) -> Void) {
    NETunnelProviderManager.loadAllFromPreferences(completionHandler: completion)
  }

  // MARK: - Cleanup Duplicates

  /// Удаляет дубликаты VPN туннелей для предотвращения конфликтов
  func cleanupDuplicateTunnels(completion: @escaping (Error?) -> Void) {
    NETunnelProviderManager.loadAllFromPreferences { managers, error in
      if let error = error {
        completion(error)
        return
      }

      guard let allManagers = managers, allManagers.count > 1 else {
        completion(nil)  // Нет дубликатов
        return
      }

      // Ищем туннели VesarusPro и удаляем лишние
      let vesarusProManagers = allManagers.filter {
        $0.localizedDescription?.contains("VesarusPro") == true
          || $0.protocolConfiguration?.serverAddress?.contains("VesarusPro") == true
      }

      if vesarusProManagers.count > 1 {
        NSLog("VesarusPro: Found \(vesarusProManagers.count) duplicate tunnels, cleaning up...")

        // Оставляем только первый, остальные удаляем
        let managersToRemove = Array(vesarusProManagers.dropFirst())

        let dispatchGroup = DispatchGroup()
        var lastError: Error?

        for manager in managersToRemove {
          dispatchGroup.enter()
          manager.removeFromPreferences { error in
            if let error = error {
              lastError = error
              NSLog("VesarusPro: Error removing duplicate tunnel: \(error)")
            } else {
              NSLog("VesarusPro: Removed duplicate tunnel successfully")
            }
            dispatchGroup.leave()
          }
        }

        dispatchGroup.notify(queue: .main) {
          completion(lastError)
        }
      } else {
        DispatchQueue.main.async { completion(nil) }
      }
    }
  }

  /// Публичный метод для ручной очистки дубликатов (можно вызвать из UI при необходимости)
  func manualCleanupDuplicates() {
    cleanupDuplicateTunnels { error in
      if let error = error {
        NSLog("VesarusPro: Manual cleanup failed: \(error)")
      } else {
        NSLog("VesarusPro: Manual cleanup completed successfully")
      }
    }
  }

  func forceRemoveAllProfiles(completion: @escaping (Bool) -> Void) {
    #if DEBUG
      print("VPNManager: Force removing ALL VesarusPro profiles")
    #endif

    NETunnelProviderManager.loadAllFromPreferences { managers, error in
      if let error = error {
        #if DEBUG
          print("VPNManager: Failed to load profiles: \(error)")
        #endif
        DispatchQueue.main.async { completion(false) }
        return
      }

      guard let allManagers = managers, !allManagers.isEmpty else {
        #if DEBUG
          print("VPNManager: No profiles found")
        #endif
        DispatchQueue.main.async { completion(true) }
        return
      }

      let vesarusProManagers = allManagers.filter {
        $0.localizedDescription?.contains("VesarusPro") == true
          || $0.protocolConfiguration?.serverAddress?.contains("VesarusPro") == true
          || $0.protocolConfiguration?.serverAddress == "Unspecified"
      }

      guard !vesarusProManagers.isEmpty else {
        #if DEBUG
          print("VPNManager: No VesarusPro profiles found")
        #endif
        DispatchQueue.main.async { completion(true) }
        return
      }

      #if DEBUG
        print("VPNManager: Found \(vesarusProManagers.count) VesarusPro profile(s) to remove")
      #endif

      let dispatchGroup = DispatchGroup()
      var removedCount = 0

      for manager in vesarusProManagers {
        dispatchGroup.enter()
        manager.removeFromPreferences { error in
          if error == nil {
            removedCount += 1
          }
          dispatchGroup.leave()
        }
      }

      dispatchGroup.notify(queue: .main) {
        #if DEBUG
          print("VPNManager: Removed \(removedCount) of \(vesarusProManagers.count) profiles")
        #endif
        completion(removedCount == vesarusProManagers.count)
      }
    }
  }

  // MARK: - Connection Control

  func connect() {
    #if DEBUG
      Swift.print("[VPNManager.connect] Called")
    #else
      // Логирование для TestFlight диагностики
      NSLog("[VPNManager.connect] Called")
    #endif

    // Проверяем, находимся ли мы в Agent Mode
    let appModeManager = AppModeManager.shared

    if appModeManager.currentMode == .agent {
      #if DEBUG
        Swift.print("[VPNManager.connect] Agent Mode detected")
      #endif

      // В Agent Mode проверяем, что конфигурация есть
      guard (appModeManager.amneziaConfig ?? appModeManager.vlessConfig) != nil else {
        #if DEBUG
          Swift.print("[VPNManager.connect] ERROR: No agent configuration found")
        #endif

        DispatchQueue.main.async {
          self.errorMessage = "Configuration not set up. Go to settings and add a configuration."
        }
        return
      }

      #if DEBUG
        Swift.print("[VPNManager.connect] Agent config exists, starting tunnel")
      #endif
      // Переходим к стандартному потоку подключения
    }

    // Standard Mode или Agent Mode с настроенной конфигурацией - обычное подключение
    guard let manager = self.providerManager else {
      #if DEBUG
        Swift.print("[VPNManager.connect] ERROR: No VPN Manager available to connect.")
      #endif

      DispatchQueue.main.async {
        self.errorMessage = "No VPN tunnel configured. Please select a region first."
      }
      return
    }

    // Check if manager is enabled
    if !manager.isEnabled {
      #if DEBUG
        Swift.print("[VPNManager.connect] WARNING: VPN manager is not enabled. Enabling now...")
      #endif
      manager.isEnabled = true
      manager.saveToPreferences { [weak self] error in
        if let error = error {
          #if DEBUG
            Swift.print("[VPNManager.connect] ERROR: Failed to enable manager: \(error)")
          #endif
          return
        }
        // Try connecting again after enabling
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) {
          self?.connect()
        }
      }
      return
    }

    // Check if key rotation is needed before connecting
    if KeyRotationService.shared.shouldRotateKeys() {
      #if DEBUG
        Swift.print(
          "[VPNManager.connect] Key rotation recommended but skipping to avoid interruption")
        Swift.print("[VPNManager.connect] Keys will be rotated manually or before next connection")
      #endif
    }

    guard let session = manager.connection as? NETunnelProviderSession else {
      #if DEBUG
        Swift.print("[VPNManager.connect] ERROR: Invalid connection session")
        Swift.print("[VPNManager.connect] connection type: \(type(of: manager.connection))")
      #endif
      return
    }

    let currentStatus = session.status

    #if DEBUG
      Swift.print("[VPNManager.connect] Starting VPN tunnel...")
      Swift.print("[VPNManager.connect] Manager isEnabled: \(manager.isEnabled)")
      Swift.print(
        "[VPNManager.connect] Manager description: \(manager.localizedDescription ?? "none")")
      Swift.print(
        "[VPNManager.connect] Session status: \(currentStatus.rawValue) (\(self.currentStatus()))")
      if let proto = manager.protocolConfiguration as? NETunnelProviderProtocol {
        Swift.print(
          "[VPNManager.connect] Protocol bundleId: \(proto.providerBundleIdentifier ?? "nil")")
        Swift.print("[VPNManager.connect] Protocol serverAddress: \(proto.serverAddress ?? "nil")")
        Swift.print(
          "[VPNManager.connect] Protocol hasPasswordRef: \(proto.passwordReference != nil)")
        Swift.print(
          "[VPNManager.connect] Protocol providerConfig keys: \(proto.providerConfiguration?.keys.map{$0} ?? [])"
        )
        if let wgConfig = proto.providerConfiguration?["WgQuickConfig"] as? String {
          Swift.print("[VPNManager.connect] WgQuickConfig length: \(wgConfig.count)")
        } else {
          Swift.print("[VPNManager.connect] No WgQuickConfig in providerConfiguration")
        }
      } else {
        Swift.print("[VPNManager.connect] No NETunnelProviderProtocol found!")
      }
    #endif

    // Prevent starting if already connecting/disconnecting
    if currentStatus == .connecting || currentStatus == .disconnecting {
      #if DEBUG
        Swift.print("[VPNManager.connect] Already in transition state, ignoring connect request")
      #else
        NSLog("[VPNManager.connect] Already in transition state: \(currentStatus)")
      #endif
      return
    }

    // Сначала очищаем дубликаты если они есть
    cleanupDuplicateTunnels { [weak self] _ in
      guard let self = self else { return }

      // Pass activation attempt ID to help track connection attempts
      let activationAttemptId = UUID().uuidString
      let options: [String: NSObject] = [
        "activationAttemptId": activationAttemptId as NSString
      ]

      do {
        self.isAttemptingConnection = true
        try session.startTunnel(options: options)

        #if DEBUG
          Swift.print("[VPNManager.connect] Tunnel start initiated with ID: \(activationAttemptId)")
        #else
          NSLog("[VPNManager.connect] Tunnel start initiated with ID: \(activationAttemptId)")
        #endif

        // Check if tunnel actually starts - if it disconnects immediately, likely a system extension issue
        DispatchQueue.main.asyncAfter(deadline: .now() + 5.0) {
          if session.status == .disconnected || session.status == .invalid {
            // Only show extension error if we were trying to connect (not during normal disconnect)
            if self.status == .activating || self.status == .active {
              #if DEBUG
                Swift.print(
                  "[VPNManager.connect] Tunnel failed to start - likely system extension not approved"
                )
              #else
                NSLog("[VPNManager.connect] Tunnel failed to start - extension not approved")
              #endif

              #if os(macOS)
                DispatchQueue.main.async {
                  self.errorMessage = "vpn_extension_not_approved".localizedDynamic
                  // System Settings is NOT opened automatically to avoid
                  // interrupting a successful connection (WireGuard can briefly
                  // show .disconnected before reaching .connected).
                }
              #endif
            }
          }
        }
      } catch let error as NSError {
        #if DEBUG
          Swift.print("[VPNManager.connect] Error starting tunnel: \(error)")
          Swift.print("[VPNManager.connect] Error domain: \(error.domain), code: \(error.code)")
        #else
          NSLog("[VPNManager.connect] Error starting tunnel: \(error)")
        #endif

        self.isAttemptingConnection = false

        DispatchQueue.main.async {
          // Check for specific error codes
          if error.domain == "NEVPNErrorDomain" {
            switch error.code {
            case 1:  // NEVPNErrorConfigurationInvalid
              self.errorMessage =
                "VPN configuration is invalid. Please try selecting a different server."
            case 2:  // NEVPNErrorConfigurationDisabled
              self.errorMessage = "VPN configuration is disabled. Please check System Settings."
            case 3:  // NEVPNErrorConnectionFailed
              self.errorMessage = "VPN connection failed. Please check your internet connection."
            case 4:  // NEVPNErrorConfigurationStale
              self.errorMessage = "VPN configuration is stale. Please reconnect."
            case 5:  // NEVPNErrorConfigurationReadWriteFailed
              self.errorMessage = "Failed to save VPN settings. Please check permissions."
            case 6:  // NEVPNErrorConfigurationUnknown
              #if os(macOS)
                self.errorMessage = "vpn_permission_required".localizedDynamic
              #else
                self.errorMessage = "VPN configuration error. Please try again."
              #endif
            default:
              self.errorMessage = "Failed to start tunnel: \(error.localizedDescription)"
            }
          } else {
            self.errorMessage = "Failed to start tunnel: \(error.localizedDescription)"
          }
        }
      }
    }
  }

  func disconnect() {
    #if DEBUG
      print("[VPNManager.disconnect] Called")
    #else
      NSLog("[VPNManager.disconnect] Called")
    #endif

    guard let manager = self.providerManager else {
      #if DEBUG
        print("[VPNManager.disconnect] No manager available")
      #endif
      return
    }

    guard let session = manager.connection as? NETunnelProviderSession else {
      #if DEBUG
        print("[VPNManager.disconnect] Invalid connection session")
      #endif
      return
    }

    switch session.status {
    case .connected, .connecting, .reasserting:
      #if DEBUG
        print("[VPNManager.disconnect] Stopping the tunnel")
      #endif
      session.stopTunnel()
      HeartbeatService.shared.stopHeartbeat()
    default:
      #if DEBUG
        print("[VPNManager.disconnect] Tunnel not in stoppable state: \(currentStatus())")
      #endif
    }
  }

  func stopVPN(completion: @escaping (Bool) -> Void) {
    queue.async {
      NETunnelProviderManager.loadAllFromPreferences { tunnelManagersInSettings, error in
        if let error = error {
          #if DEBUG
            NSLog("Error (loadAllFromPreferences): \(error)")
          #endif
          completion(false)
          return
        }

        if let tunnelManager = tunnelManagersInSettings?.first {
          guard let session = tunnelManager.connection as? NETunnelProviderSession else {
            #if DEBUG
              NSLog("tunnelManager.connection is invalid")
            #endif
            completion(false)
            return
          }
          switch session.status {
          case .connected, .connecting, .reasserting:
            #if DEBUG
              NSLog("Stopping the tunnel")
            #endif
            session.stopTunnel()
            HeartbeatService.shared.stopHeartbeat()
            completion(true)
          default:
            completion(false)
          }
        } else {
          completion(false)
        }
      }
    }
  }

  // MARK: - API Integration

  func fetchRegions() {
    // Try to load from cache first for immediate display
    if let cached = loadRegionsFromCache(), availableRegions.isEmpty {
      self.availableRegions = cached
    }

    APIClient.shared.authenticateDevice { [weak self] result in
      switch result {
      case .success(let token):
        self?.saveToken(token)
        APIClient.shared.getRegions(token: token) { regionResult in
          DispatchQueue.main.async {
            switch regionResult {
            case .success(let regions):
              self?.availableRegions = regions
              self?.saveRegionsToCache(regions)

              #if DEBUG
                print("Regions fetched: \(regions)")
              #endif
            case .failure(let error):
              self?.errorMessage = "Failed to fetch regions: \(error.localizedDescription)"

              #if DEBUG
                print("Error fetching regions: \(error)")
              #endif
              // Load from cache if fetch failed and we haven't already
              if self?.availableRegions.isEmpty ?? true {
                if let cached = self?.loadRegionsFromCache() {
                  self?.availableRegions = cached
                }
              }
            }
          }
        }
      case .failure(let error):
        DispatchQueue.main.async {
          self?.errorMessage = "Authentication failed: \(error.localizedDescription)"

          #if DEBUG
            print("Auth error: \(error)")
          #endif

          // Load from cache on auth failure
          if let cached = self?.loadRegionsFromCache() {
            self?.availableRegions = cached
          }
        }
      }
    }
  }

  func connect(to region: String) {
    // Save as last selected
    saveLastSelectedRegion(region)

    guard let token = getToken() else {
      // Re-auth
      APIClient.shared.authenticateDevice { [weak self] result in
        switch result {
        case .success(let token):
          self?.saveToken(token)
          self?.connect(to: region)
        case .failure(let error):
          DispatchQueue.main.async {
            self?.errorMessage = "Authentication failed: \(error.localizedDescription)"
          }
        }
      }
      return
    }

    APIClient.shared.getWireGuardConfig(token: token, regionCode: region) { [weak self] result in
      switch result {
      case .success(let configResponse):
        DispatchQueue.main.async {
          #if DEBUG
            print("Config fetched for \(region)")
          #endif

          // Config comes from configResponse.config
          let wgConfig = configResponse.config

          #if DEBUG
            print("[VPNManager] Raw config received (length: \(wgConfig.count))")

            // Check if AllowedIPs contains 0.0.0.0/0 for full tunnel
            if !wgConfig.contains("AllowedIPs") || !wgConfig.contains("0.0.0.0/0") {
              print("[VPNManager] WARNING: Config missing AllowedIPs = 0.0.0.0/0")
            }
          #endif

          // Save server config locally if needed, but for now just profile
          self?.saveProfile(wgConfig: wgConfig) { error in
            if let error = error {
              self?.errorMessage = "Failed to save profile: \(error.localizedDescription)"
            } else {
              self?.connect()
            }
          }
        }
      case .failure(let error):
        DispatchQueue.main.async {
          self?.errorMessage = "Failed to fetch config: \(error.localizedDescription)"
        }
      }
    }
  }

  func connectToBestRegion() {
    if let last = getLastSelectedRegion() {
      connect(to: last)
    } else if let defaultCode = RemoteConfigManager.shared.globalSettings?.defaultRegionCode {
      connect(to: defaultCode)
    } else if let first = availableRegions.first {
      connect(to: first.regionCode)
    } else {
      errorMessage = "No regions available to connect."
    }
  }

  // MARK: - Persistence

  private func saveRegionsToCache(_ regions: [Region]) {
    CacheManager.shared.saveRegions(regions)
  }

  private func loadRegionsFromCache() -> [Region]? {
    return CacheManager.shared.loadRegions()
  }

  private func saveLastSelectedRegion(_ code: String) {
    UserDefaults.standard.set(code, forKey: "last_selected_region")
  }

  func getLastSelectedRegion() -> String? {
    return UserDefaults.standard.string(forKey: "last_selected_region")
  }

  // MARK: - Agent Mode Connection

  /// Подключение с использованием Amnezia WireGuard конфигурации из Agent Mode
  func connectWithAmneziaConfig(
    _ configString: String, completion: @escaping (Bool, String?) -> Void
  ) {
    #if DEBUG
      print("[VPNManager.connectWithAmneziaConfig] Called")
    #endif

    configureVPN(serverAddress: "Amnezia Agent", wgQuickConfig: configString) {
      [weak self] success in
      guard let self = self else {
        completion(false, "VPNManager deallocated")
        return
      }

      if success {
        #if DEBUG
          print("[VPNManager.connectWithAmneziaConfig] Configuration saved, connecting...")
        #endif
        // Теперь можем подключиться через обычный метод connect
        self.connect()
        completion(true, nil)
      } else {
        #if DEBUG
          print("[VPNManager.connectWithAmneziaConfig] Failed to configure VPN")
        #endif
        completion(false, "Failed to configure VPN")
      }
    }
  }

  // Test server method removed for production security

  func saveToken(_ token: String) {
    UserDefaults.standard.set(token, forKey: "vpn_api_token")
  }

  func getToken() -> String? {
    return UserDefaults.standard.string(forKey: "vpn_api_token")
  }
}
