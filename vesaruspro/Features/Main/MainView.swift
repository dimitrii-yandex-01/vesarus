import AppKit
import NetworkExtension
import SwiftUI

struct MainView: View {
  @ObservedObject var vpnManager = VPNManager.shared
  @StateObject var regionManager = RegionServerManager.shared
  @StateObject private var trafficLimitManager = TrafficLimitManager.shared
  @StateObject private var serverHandler = ServerSelectionHandler(
    regionManager: RegionServerManager.shared,
    vpnManager: VPNManager.shared
  )
  @AppStorage("isLiquidGlassMode") private var isLiquidGlassMode: Bool = true
  @State private var showNoInternetAlert = false
  @State private var showSubscriptionExpiredPopup = false
  @ObservedObject private var remoteConfigManager = RemoteConfigManager.shared

  var onNavigate: (TabItem) -> Void
  var onShowSupport: () -> Void
  var onShowMessages: () -> Void

  var body: some View {
    ZStack {
      // Background using AppColors
      AppColors.mainGradient
        .ignoresSafeArea()

      VStack(spacing: 0) {
        TopBarView(
          onShowSupport: onShowSupport,
          onShowMessages: onShowMessages
        )

        Spacer()

        // IP Address with Animation
        AnimatedIPView(triggerReload: vpnManager.isConnected)
          .padding(.bottom, 40)

        Spacer()

        VPNToggleView(
          vpnManager: vpnManager,
          onSubscriptionExpired: {
            showSubscriptionExpiredPopup = true
          }
        )

        Spacer()

        ServerSelectionView(onChangeServer: {
          serverHandler.showServerSelection()
        })

        // Bottom Navigation Bar
        LiquidGlassTabBar(
          activeTab: .home,
          onNavigate: onNavigate
        )
      }
      .blur(radius: serverHandler.showServerList ? 10 : 0)

      if let errorMessage = vpnManager.errorMessage {
        ErrorAlertView(
          errorMessage: errorMessage,
          onDismiss: {
            vpnManager.errorMessage = nil
          }
        )
      }

      if serverHandler.showServerList {
        Color.black.opacity(0.4)
          .ignoresSafeArea()
          .onTapGesture {
            serverHandler.hideServerSelection()
          }
          .transition(.opacity)

        VStack {
          Spacer()
          ServerListView(
            isPresented: $serverHandler.showServerList,
            onServerSelected: { region in
              serverHandler.selectServer(region)
            }
          )
          .transition(.move(edge: .bottom))
        }
        .zIndex(2)
      }

    }
    .frame(maxWidth: .infinity, maxHeight: .infinity)
    .onAppear {
      serverHandler.setupRegionsIfNeeded()
    }
    .onReceive(
      NotificationCenter.default.publisher(for: NSNotification.Name("ShowNoInternetAlert"))
    ) { _ in
      showNoInternetAlert = true
    }
    .sheet(isPresented: $showSubscriptionExpiredPopup) {
      SubscriptionExpiredPopup {
        if let urlString = remoteConfigManager.globalSettings?.supportURL,
          let url = URL(string: urlString)
        {
          NSWorkspace.shared.open(url)
        }
      }
    }
    .alert("no_internet_title".localized, isPresented: $showNoInternetAlert) {
      Button("change_server".localized) {
        serverHandler.showServerSelection()
      }
      Button("contact_support".localized) {
        onShowSupport()
      }
      Button("ok".localized, role: .cancel) {}
    } message: {
      Text("no_internet_message".localized)
    }
  }
}

#Preview("MainView") {
  MainView(onNavigate: { _ in }, onShowSupport: {}, onShowMessages: {})
    .frame(width: 393, height: 852)
}
