import Combine
import NetworkExtension
import SwiftUI

class VPNConnectionHandler: ObservableObject {
  private let vpnManager: VPNManager
  private let regionManager: RegionServerManager
  private let onSubscriptionExpired: () -> Void

  init(
    vpnManager: VPNManager,
    regionManager: RegionServerManager,
    onSubscriptionExpired: @escaping () -> Void
  ) {
    self.vpnManager = vpnManager
    self.regionManager = regionManager
    self.onSubscriptionExpired = onSubscriptionExpired
  }

  @MainActor
  func toggleConnection() async {
    #if DEBUG
      print("[VPNConnectionHandler] toggleConnection called")
      print(
        "[VPNConnectionHandler] Current VPN status: \(vpnManager.isConnected ? "connected" : "disconnected")"
      )
    #endif

    // Check if connection is already in progress
    let currentStatus = vpnManager.providerManager?.connection.status ?? .invalid
    #if DEBUG
      print("[VPNConnectionHandler] Provider status: \(currentStatus.rawValue)")
    #endif

    if currentStatus == .connecting || currentStatus == .disconnecting {
      #if DEBUG
        print("[VPNConnectionHandler] Connection already in progress, aborting")
      #endif
      return
    }

    if vpnManager.isConnected {
      #if DEBUG
        print("[VPNConnectionHandler] Disconnecting...")
      #endif
      await disconnectVPN()
    } else {
      #if DEBUG
        print("[VPNConnectionHandler] Connecting...")
      #endif
      await connectVPN()
    }
  }

  private func disconnectVPN() async {
    await MainActor.run {
      vpnManager.disconnect()
    }

    // Wait for disconnection to complete
    try? await Task.sleep(nanoseconds: 1_000_000_000)  // 1 second
  }

  /// Проверяет подписку через API, при ошибке — использует кешированные данные
  private func checkSubscriptionFresh() async -> Bool {
    return await withCheckedContinuation { continuation in
      guard let token = UserDefaults.standard.string(forKey: "vpn_api_token"), !token.isEmpty else {
        // Нет токена — используем кеш
        let cached = UserDefaults.standard.bool(forKey: "subscription_active")
        #if DEBUG
          print("[VPNConnectionHandler] No token, using cached subscription_active = \(cached)")
        #endif
        continuation.resume(returning: cached)
        return
      }

      APIClient.shared.checkSubscription(token: token) { result in
        switch result {
        case .success(let subInfo):
          // Обновляем кеш
          UserDefaults.standard.set(subInfo.isActive, forKey: "subscription_active")
          UserDefaults.standard.set(
            subInfo.formattedExpirationDate, forKey: "subscription_expiry_date")
          UserDefaults.standard.set(subInfo.activeUntil, forKey: "subscription_active_until")
          #if DEBUG
            print(
              "[VPNConnectionHandler] Fresh subscription check: isActive = \(subInfo.isActive), activeUntil = \(subInfo.activeUntil)"
            )
          #endif
          continuation.resume(returning: subInfo.isActive)
        case .failure(let error):
          // При ошибке сети — доверяем кешу
          let cached = UserDefaults.standard.bool(forKey: "subscription_active")
          #if DEBUG
            print(
              "[VPNConnectionHandler] Subscription API error: \(error). Using cached = \(cached)")
          #endif
          continuation.resume(returning: cached)
        }
      }
    }
  }

  private func connectVPN() async {
    // Получаем режим приложения один раз
    let appMode = UserDefaults.standard.string(forKey: "appMode") ?? "standard"

    #if DEBUG
      print("[VPNConnectionHandler] connectVPN started")
      print("[VPNConnectionHandler] App mode: \(appMode)")
    #endif

    // Agent Mode не требует проверки подписки
    if appMode == "agent" {
      #if DEBUG
        print("[VPNConnectionHandler] Agent Mode - bypassing subscription check")
      #endif
    } else {
      // Проверяем подписку через API (свежие данные)
      let isActive = await checkSubscriptionFresh()

      if !isActive {
        #if DEBUG
          print("[VPNConnectionHandler] Subscription not active, showing expired popup")
        #endif
        await MainActor.run {
          onSubscriptionExpired()
        }
        return
      }

      #if DEBUG
        print("[VPNConnectionHandler] Subscription is active, proceeding with connection")
      #endif
    }

    if appMode == "agent" {
      // Agent Mode: профиль уже создан через saveProfile, просто подключаемся
      #if DEBUG
        print("[VPNConnectionHandler] Agent Mode: Connecting directly...")
      #endif

      await MainActor.run {
        self.vpnManager.connect()
      }

      #if DEBUG
        print("[VPNConnectionHandler] Agent Mode: Connection initiated")
      #endif

      return
    }

    // Standard Mode: используем RegionManager для получения сервера
    // Ensure we have a selected server
    var server: Server? = nil
    await MainActor.run {
      server = regionManager.selectedServer
    }

    if server == nil {
      // No server selected, try to select from currently selected region
      #if DEBUG
        print("[VPNConnectionHandler] No server selected, attempting to select from region...")
      #endif

      var region: Region? = nil
      await MainActor.run {
        region = regionManager.selectedRegion
      }

      if let region = region {
        #if DEBUG
          print("[VPNConnectionHandler] Selecting region: \(region.name)")
        #endif

        // Try to fetch server for this region
        do {
          await regionManager.selectRegion(region)
          await MainActor.run {
            server = regionManager.selectedServer
          }

          if server == nil {
            #if DEBUG
              print("[VPNConnectionHandler] Failed to get server for region \(region.name)")
            #endif
          }
        } catch {
          #if DEBUG
            print("[VPNConnectionHandler] Error selecting region: \(error.localizedDescription)")
          #endif
        }
      }
    }

    guard let server = server else {
      #if DEBUG
        print("[VPNConnectionHandler] ERROR: No server available after selection attempt")
        let availableRegions = await MainActor.run {
          regionManager.regions.map { $0.code }.joined(separator: ", ")
        }
        let selectedRegionName = await MainActor.run {
          regionManager.selectedRegion?.name ?? "none"
        }
        print("[VPNConnectionHandler] Available regions: \(availableRegions)")
        print("[VPNConnectionHandler] Selected region: \(selectedRegionName)")
      #endif

      await MainActor.run {
        vpnManager.errorMessage =
          "No server configuration available. Please select a region from settings."
      }
      return
    }

    #if DEBUG
      print("[VPNConnectionHandler] Starting connection to: \(server.name)")
      print("[VPNConnectionHandler] Server endpoint: \(server.endpoint)")
      print("[VPNConnectionHandler] Server publicKey: \(server.publicKey)")
      print("[VPNConnectionHandler] Server wgQuickConfig length: \(server.wgQuickConfig.count)")
      print("[VPNConnectionHandler] Server wgQuickConfig empty: \(server.wgQuickConfig.isEmpty)")
      if !server.wgQuickConfig.isEmpty {
        print("[VPNConnectionHandler] wgQuickConfig preview:\n\(server.wgQuickConfig.prefix(400))")
      } else {
        print("[VPNConnectionHandler] wgQuickConfig IS EMPTY — cannot connect!")
      }
    #endif

    // Check if valid VPN profile already exists
    let hasProfile = await withCheckedContinuation { continuation in
      vpnManager.hasValidProfile { hasProfile in
        continuation.resume(returning: hasProfile)
      }
    }

    // Check if profile needs update (server changed)
    let needsUpdate = await withCheckedContinuation { continuation in
      vpnManager.needsProfileUpdate(for: server.wgQuickConfig) { needsUpdate in
        continuation.resume(returning: needsUpdate)
      }
    }

    #if DEBUG
      print("[VPNConnectionHandler] hasProfile: \(hasProfile), needsUpdate: \(needsUpdate)")
    #endif

    if hasProfile && !needsUpdate {
      // Profile exists and is up to date, just connect
      #if DEBUG
        print("[VPNConnectionHandler] Profile is valid and up to date, calling connect()...")
      #endif

      await MainActor.run {
        self.vpnManager.connect()
      }

      // Short wait for connection
      try? await Task.sleep(nanoseconds: 1_000_000_000)  // 1 second

      #if DEBUG
        let statusAfter = await MainActor.run {
          self.vpnManager.providerManager?.connection.status.rawValue ?? -1
        }
        print(
          "[VPNConnectionHandler] Status after connect() call: \(statusAfter) (0=invalid,1=disconnected,2=connecting,3=connected,4=reasserting,5=disconnecting)"
        )
        let errMsg = await MainActor.run { self.vpnManager.errorMessage }
        if let err = errMsg { print("[VPNConnectionHandler] VPNManager.errorMessage: \(err)") }
      #endif
    } else {
      // No valid profile or config changed, need to save/update
      // This will trigger the macOS permission dialog on first time
      #if DEBUG
        if !hasProfile {
          print("[VPNConnectionHandler] No profile found, creating new one...")
        } else {
          print("[VPNConnectionHandler] Server config changed, updating profile...")
        }
      #endif

      let profileSaved = await withCheckedContinuation { continuation in
        vpnManager.saveProfile(wgConfig: server.wgQuickConfig) { error in
          if let error = error {
            #if DEBUG
              print("[VPNConnectionHandler] saveProfile error: \(error.localizedDescription)")
            #endif
          }
          continuation.resume(returning: error == nil)
        }
      }

      #if DEBUG
        print("[VPNConnectionHandler] Profile saved: \(profileSaved)")
      #endif

      // Wait for the profile to be fully saved and system to be ready
      // On macOS, this allows the system to register the VPN configuration
      // and show the permission dialog (only on first time)
      try? await Task.sleep(nanoseconds: 1_500_000_000)  // 1.5 seconds

      // Now try to connect if profile was saved successfully
      if profileSaved {
        #if DEBUG
          print("[VPNConnectionHandler] Profile saved, calling connect()...")
          let managerState = await MainActor.run {
            "isEnabled=\(self.vpnManager.providerManager?.isEnabled == true), status=\(self.vpnManager.providerManager?.connection.status.rawValue ?? -1)"
          }
          print("[VPNConnectionHandler] Manager state before connect: \(managerState)")
        #endif

        await MainActor.run {
          self.vpnManager.connect()
        }

        // Wait for connection attempt to complete
        try? await Task.sleep(nanoseconds: 3_000_000_000)  // 3 seconds

        #if DEBUG
          let statusAfterSave = await MainActor.run {
            self.vpnManager.providerManager?.connection.status.rawValue ?? -1
          }
          print(
            "[VPNConnectionHandler] Status after connect() call: \(statusAfterSave) (0=invalid,1=disconnected,2=connecting,3=connected,4=reasserting,5=disconnecting)"
          )
          let errMsg2 = await MainActor.run { self.vpnManager.errorMessage }
          if let err = errMsg2 { print("[VPNConnectionHandler] VPNManager.errorMessage: \(err)") }
        #endif

        // Проверка интернет-соединения после подключения
        #if DEBUG
          print("[VPNConnectionHandler] Checking internet connection after VPN connect...")
        #endif
        await checkInternetAfterConnection()
      } else {
        #if DEBUG
          print("[VPNConnectionHandler] Failed to save profile, cannot connect")
        #endif
      }
    }
  }

  private func checkInternetAfterConnection() async {
    // Даем время на установку соединения
    try? await Task.sleep(nanoseconds: 2_000_000_000)  // 2 seconds

    let hasInternet = await testInternetConnection()

    #if DEBUG
      print("[VPNConnectionHandler] Internet check result: \(hasInternet ? "OK" : "FAILED")")
    #endif

    if !hasInternet {
      await MainActor.run {
        NotificationCenter.default.post(
          name: NSNotification.Name("ShowNoInternetAlert"),
          object: nil
        )
      }
    }
  }

  private func testInternetConnection() async -> Bool {
    let testURLs = [
      "https://www.google.com",
      "https://www.cloudflare.com",
      "https://1.1.1.1",
    ]

    for urlString in testURLs {
      guard let url = URL(string: urlString) else { continue }

      var request = URLRequest(url: url)
      request.timeoutInterval = 5.0
      request.cachePolicy = .reloadIgnoringLocalAndRemoteCacheData

      do {
        let (_, response) = try await URLSession.shared.data(for: request)
        if let httpResponse = response as? HTTPURLResponse,
          (200...299).contains(httpResponse.statusCode)
        {
          #if DEBUG
            print("[VPNConnectionHandler] Successfully connected to \(urlString)")
          #endif
          return true
        }
      } catch {
        #if DEBUG
          print(
            "[VPNConnectionHandler] Failed to connect to \(urlString): \(error.localizedDescription)"
          )
        #endif
        continue
      }
    }

    return false
  }

  func reconnectToServer(_ regionCode: String) async {
    #if DEBUG
      print("[VPNConnectionHandler.reconnectToServer] Starting reconnection")
      print("[VPNConnectionHandler.reconnectToServer] Region code: \(regionCode)")
      print(
        "[VPNConnectionHandler.reconnectToServer] Current connection status: \(vpnManager.isConnected ? "connected" : "disconnected")"
      )
    #endif

    if vpnManager.isConnected {
      #if DEBUG
        print("[VPNConnectionHandler.reconnectToServer] Disconnecting from current server...")
      #endif

      // First disconnect
      await MainActor.run {
        vpnManager.disconnect()
      }

      #if DEBUG
        print("[VPNConnectionHandler.reconnectToServer] Waiting 2 seconds for disconnection...")
      #endif

      // Wait for disconnection
      try? await Task.sleep(nanoseconds: 2_000_000_000)  // 2 seconds

      #if DEBUG
        print("[VPNConnectionHandler.reconnectToServer] Reconnecting with new server...")
      #endif

      // Reconnect with new server
      await connectVPN()

      #if DEBUG
        print("[VPNConnectionHandler.reconnectToServer] Reconnection completed")
      #endif
    } else {
      #if DEBUG
        print("[VPNConnectionHandler.reconnectToServer] VPN not connected, no reconnection needed")
      #endif
    }
  }
}
