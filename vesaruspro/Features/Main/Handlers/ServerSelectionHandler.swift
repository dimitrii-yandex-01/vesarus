import Combine
import SwiftUI

class ServerSelectionHandler: ObservableObject {
  private let regionManager: RegionServerManager
  private let vpnManager: VPNManager

  @Published var showServerList: Bool = false
  @Published var showWaveAnimation: Bool = false

  init(regionManager: RegionServerManager, vpnManager: VPNManager) {
    self.regionManager = regionManager
    self.vpnManager = vpnManager
  }

  func showServerSelection() {
    withAnimation(.spring()) {
      showServerList = true
    }
  }

  func hideServerSelection() {
    withAnimation(.spring()) {
      showServerList = false
    }
  }

  func selectServer(_ region: Region) {
    #if DEBUG
      print("[ServerSelectionHandler.selectServer] User selected server")
      print("[ServerSelectionHandler.selectServer] Region: \(region.code) (\(region.name))")
      print(
        "[ServerSelectionHandler.selectServer] Current VPN status: \(vpnManager.isConnected ? "connected" : "disconnected")"
      )
      print("[ServerSelectionHandler.selectServer] Traffic limited: \(region.trafficLimited)")
    #endif

    Task {
      // First, select the region
      await regionManager.selectRegion(region)

      #if DEBUG
        print("[ServerSelectionHandler.selectServer] Region selection completed")
      #endif

      // Then check and setup traffic limit monitoring
      await MainActor.run {
        if region.trafficLimited {
          #if DEBUG
            print(
              "[ServerSelectionHandler.selectServer] Enabling traffic limit monitoring for region: \(region.code)"
            )
          #endif
          TrafficLimitManager.shared.setTrafficLimited(true, for: region.code)

          // Force immediate traffic check
          #if DEBUG
            print("[ServerSelectionHandler.selectServer] Forcing immediate traffic check...")
          #endif
          TrafficLimitManager.shared.refreshTrafficStats()
        } else {
          #if DEBUG
            print("[ServerSelectionHandler.selectServer] No traffic limit for this server")
          #endif
          TrafficLimitManager.shared.setTrafficLimited(false, for: region.code)
        }
      }

      #if DEBUG
        print("[ServerSelectionHandler.selectServer] Traffic limit check completed")
      #endif

      await MainActor.run {
        withAnimation(.easeInOut(duration: 0.4)) {
          showServerList = false
          showWaveAnimation = true
        }
      }

      // Reconnect if VPN is active
      if vpnManager.isConnected {
        #if DEBUG
          print("[ServerSelectionHandler.selectServer] VPN is connected, initiating reconnect...")
        #endif
        let connectionHandler = VPNConnectionHandler(
          vpnManager: vpnManager,
          regionManager: regionManager,
          onSubscriptionExpired: {}
        )
        await connectionHandler.reconnectToServer(region.code)
        #if DEBUG
          print("[ServerSelectionHandler.selectServer] Reconnect completed")
        #endif
      } else {
        #if DEBUG
          print("[ServerSelectionHandler.selectServer] VPN not connected, no reconnect needed")
        #endif
      }

      // Hide wave animation after delay
      try? await Task.sleep(nanoseconds: 1_500_000_000)  // 1.5 seconds

      await MainActor.run {
        withAnimation(.easeInOut(duration: 0.4)) {
          showWaveAnimation = false
        }
      }
    }
  }

  func setupRegionsIfNeeded() {
    if regionManager.regions.isEmpty {
      Task {
        await regionManager.refreshData()
      }
    }
  }
}
