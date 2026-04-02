import AppKit
import NetworkExtension
import SwiftUI

/// Главный экран для Agent режима (показывает только VLESS/Amnezia подключение)
struct AgentModeMainView: View {
  @ObservedObject var vpnManager = VPNManager.shared
  @AppStorage("agentProtocol") private var agentProtocol: String = "vless"
  @AppStorage("hasCompletedAgentSetup") private var hasCompletedAgentSetup: Bool = false
  @AppStorage("isLiquidGlassMode") private var isLiquidGlassMode: Bool = true
  @ObservedObject private var remoteConfigManager = RemoteConfigManager.shared
  @State private var showSubscriptionExpiredPopup = false

  var onNavigate: (TabItem) -> Void
  var onShowSupport: () -> Void

  var body: some View {
    NavigationStack {
      ZStack {
        // Background using AppColors
        AppColors.mainGradient
          .ignoresSafeArea()

        VStack(spacing: 0) {
          // Top Bar
          HStack {
            // Back Button
            Button(action: {
              hasCompletedAgentSetup = false
            }) {
              Image(systemName: "chevron.left")
                .font(.custom("Montserrat-Medium", size: 14))
                .foregroundColor(.white)
                .frame(width: 20, height: 20)
                .padding(.horizontal, 16)
                .padding(.vertical, 10)
                .background(
                  Group {
                    if isLiquidGlassMode {
                      Capsule()
                        .fill(.ultraThinMaterial)
                        .overlay(
                          Capsule()
                            .fill(Color.white.opacity(0.1))
                        )
                        .overlay(
                          Capsule()
                            .stroke(
                              LinearGradient(
                                colors: [
                                  Color.white.opacity(0.5),
                                  Color.white.opacity(0.4),
                                ],
                                startPoint: .topLeading,
                                endPoint: .bottomTrailing
                              ),
                              lineWidth: 0.5
                            )
                        )
                    } else {
                      Capsule()
                        .fill(Color.white.opacity(0.1))
                    }
                  }
                )
            }
            .buttonStyle(.plain)

            Spacer()

            // Support Button
            Button(action: openSupportURL) {
              HStack(spacing: 6) {
                Image(systemName: "headphones")
                Text("support".localizedDynamic)
              }
              .font(.custom("Montserrat-Medium", size: 14))
              .foregroundColor(.white)
              .frame(height: 20)
              .padding(.horizontal, 16)
              .padding(.vertical, 10)
              .background(
                Group {
                  if isLiquidGlassMode {
                    Capsule()
                      .fill(.ultraThinMaterial)
                      .overlay(
                        Capsule()
                          .fill(Color.white.opacity(0.1))
                      )
                      .overlay(
                        Capsule()
                          .stroke(
                            LinearGradient(
                              colors: [
                                Color.white.opacity(0.5),
                                Color.white.opacity(0.4),
                              ],
                              startPoint: .topLeading,
                              endPoint: .bottomTrailing
                            ),
                            lineWidth: 0.5
                          )
                      )
                  } else {
                    Capsule()
                      .fill(Color.white.opacity(0.1))
                  }
                }
              )
            }
            .buttonStyle(.plain)
          }
          .padding(.horizontal, 20)
          .padding(.top, 20)
          .padding(.bottom, 10)

          Spacer()

          // IP Address
          AnimatedIPView(triggerReload: vpnManager.isConnected)
            .padding(.bottom, 40)

          Spacer()

          // VPN Toggle
          VPNToggleView(
            vpnManager: vpnManager,
            onSubscriptionExpired: {
              showSubscriptionExpiredPopup = true
            }
          )

          Spacer()

          // Agent Server Display (как на основном экране)
          AgentServerDisplayView(protocolType: agentProtocol)

          // Bottom Navigation Bar
          LiquidGlassTabBar(
            activeTab: .home,
            onNavigate: onNavigate,
            visibleTabs: [.home, .settings]  // Только Home и Settings для Agent режима
          )
        }

        if let errorMessage = vpnManager.errorMessage {
          ErrorAlertView(
            errorMessage: errorMessage,
            onDismiss: {
              vpnManager.errorMessage = nil
            }
          )
        }
      }
    }
    .frame(maxWidth: .infinity, maxHeight: .infinity)
    .sheet(isPresented: $showSubscriptionExpiredPopup) {
      SubscriptionExpiredPopup {
        if let urlString = remoteConfigManager.globalSettings?.supportURL,
          let url = URL(string: urlString)
        {
          NSWorkspace.shared.open(url)
        }
      }
    }
  }

  private func openSupportURL() {
    guard let supportURLString = remoteConfigManager.globalSettings?.supportURL,
      let url = URL(string: supportURLString)
    else {
      return
    }

    NSWorkspace.shared.open(url)
  }
}

// MARK: - Agent Server Display View
struct AgentServerDisplayView: View {
  let protocolType: String
  @AppStorage("isLiquidGlassMode") private var isLiquidGlassMode: Bool = true

  var body: some View {
    HStack {
      // Protocol Icon
      Image(protocolType == "vless" ? "vless" : "amnezia")
        .resizable()
        .scaledToFit()
        .frame(width: 28, height: 28)

      // Protocol Name
      Text(protocolType == "vless" ? "VLESS" : "Amnezia")
        .font(.system(size: 16, weight: .medium))
        .foregroundColor(.white)

      Spacer()
    }
    .padding(12)
    .liquidGlassCard(isEnabled: isLiquidGlassMode, cornerRadius: 24)
    .padding(.horizontal, 20)
    .padding(.bottom, 30)
  }
}

#Preview("Agent Mode Main") {
  AgentModeMainView(onNavigate: { _ in }, onShowSupport: {})
    .frame(width: 393, height: 852)
}
