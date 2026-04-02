import NetworkExtension
import SwiftUI

struct VPNToggleView: View {
  @ObservedObject var vpnManager: VPNManager
  @StateObject var regionManager = RegionServerManager.shared
  @State private var isConnecting: Bool = false
  @State private var showErrorAlert: Bool = false
  @AppStorage("isLiquidGlassMode") private var isLiquidGlassMode: Bool = true

  let onSubscriptionExpired: () -> Void

  var body: some View {
    VStack(spacing: 20) {
      Text(
        vpnManager.isConnected ? "connected".localizedDynamic : "tap_to_connect".localizedDynamic
      )
      .font(.montserrat(size: 16))
      .foregroundColor(.white.opacity(0.7))

      Button(action: handleToggle) {
        VPNToggleSwitch(
          isConnected: vpnManager.isConnected,
          isLiquidGlassMode: isLiquidGlassMode
        )
      }
      .buttonStyle(.plain)
      .disabled(isConnecting)
    }
    .alert(isPresented: $showErrorAlert) {
      let msg = vpnManager.errorMessage ?? "Unknown error"
      let isExtensionError = msg.contains("vpn_extension_not_approved") || msg.contains("extension")
      let displayMsg =
        isExtensionError
        ? NSLocalizedString("vpn_extension_not_approved", comment: "")
        : msg
      if isExtensionError {
        return Alert(
          title: Text("VPN Connection"),
          message: Text(displayMsg),
          primaryButton: .default(Text("open_settings".localizedDynamic)) {
            if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security") {
              NSWorkspace.shared.open(url)
            }
            vpnManager.errorMessage = nil
          },
          secondaryButton: .cancel(Text("OK")) {
            vpnManager.errorMessage = nil
          }
        )
      } else {
        return Alert(
          title: Text("VPN Connection"),
          message: Text(displayMsg),
          dismissButton: .default(Text("OK")) {
            vpnManager.errorMessage = nil
          }
        )
      }
    }
    .onChange(of: vpnManager.errorMessage) { oldValue, newValue in
      if newValue != nil {
        showErrorAlert = true
      }
    }
  }

  private func handleToggle() {
    #if DEBUG
      print("[VPNToggleView] Button pressed!")
      print(
        "[VPNToggleView] Current VPN status: \(vpnManager.isConnected ? "connected" : "disconnected")"
      )
      print("[VPNToggleView] VPN Manager status: \(vpnManager.status)")
      print("[VPNToggleView] Provider Manager available: \(vpnManager.providerManager != nil)")
      if let manager = vpnManager.providerManager {
        print("[VPNToggleView] Manager isEnabled: \(manager.isEnabled)")
        print("[VPNToggleView] Manager description: \(manager.localizedDescription ?? "none")")
        print("[VPNToggleView] Connection status: \(manager.connection.status.rawValue)")
      }

      // Проверяем режим приложения
      let appMode = UserDefaults.standard.string(forKey: "appMode") ?? "standard"
      print("[VPNToggleView] App mode: \(appMode)")
    #endif

    let connectionHandler = VPNConnectionHandler(
      vpnManager: vpnManager,
      regionManager: regionManager,
      onSubscriptionExpired: onSubscriptionExpired
    )

    Task {
      #if DEBUG
        print("[VPNToggleView] Starting connection task...")
      #endif
      isConnecting = true
      await connectionHandler.toggleConnection()
      await MainActor.run {
        isConnecting = false
        #if DEBUG
          print("[VPNToggleView] Connection task completed")
        #endif
      }
    }
  }
}

struct VPNToggleSwitch: View {
  let isConnected: Bool
  let isLiquidGlassMode: Bool

  var body: some View {
    ZStack(alignment: isConnected ? .trailing : .leading) {
      // Track
      ZStack {
        Group {
          if isLiquidGlassMode {
            RoundedRectangle(cornerRadius: 35)
              .fill(Color.white.opacity(0.1))
              .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 35))
          } else {
            RoundedRectangle(cornerRadius: 35)
              .fill(Color.white.opacity(0.1))
          }
        }

        RoundedRectangle(cornerRadius: 35)
          .fill(Color.white)
          .opacity(isConnected ? 1 : 0)

        if isLiquidGlassMode {
          RoundedRectangle(cornerRadius: 35)
            .strokeBorder(
              LinearGradient(
                stops: [
                  .init(color: .white.opacity(0.5), location: 0),
                  .init(color: .white.opacity(0.2), location: 0.4),
                  .init(color: .white.opacity(0.1), location: 0.6),
                  .init(color: .white.opacity(0.4), location: 1),
                ],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
              ),
              lineWidth: 1
            )
        }
      }
      .frame(width: 110, height: 60)
      .toggleAnimation(isConnected: isConnected)

      // Thumb
      Circle()
        .fill(isConnected ? AppColors.primary : Color.white)
        .frame(width: 52, height: 52)
        .shadow(color: Color.black.opacity(0.2), radius: 4, x: 0, y: 2)
        .padding(4)
        .toggleAnimation(isConnected: isConnected)
    }
  }
}

#Preview("VPN Toggle") {
  VPNToggleView(
    vpnManager: VPNManager.shared,
    onSubscriptionExpired: {}
  )
  .frame(width: 393, height: 200)
  .background(AppColors.mainGradient)
}
