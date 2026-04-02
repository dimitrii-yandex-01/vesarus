import SwiftUI

struct TopBarView: View {
  @ObservedObject var unreadManager = UnreadMessagesManager.shared
  @ObservedObject var messagesManager = MessagesManager.shared
  @ObservedObject var remoteConfigManager = RemoteConfigManager.shared
  @AppStorage("isLiquidGlassMode") private var isLiquidGlassMode: Bool = true

  @State private var isLoadingTickets = false
  @State private var checkTimer: Timer?

  var onShowSupport: (() -> Void)?
  var onShowMessages: (() -> Void)?

  var body: some View {
    HStack(spacing: 12) {
      Spacer()

      MessagesButton(
        unreadCount: messagesManager.unreadCount,
        isLiquidGlassMode: isLiquidGlassMode,
        action: { onShowMessages?() }
      )

      SupportButton(
        unreadCount: unreadManager.unreadCount,
        isLiquidGlassMode: isLiquidGlassMode,
        action: showSupportTickets
      )
    }
    .padding(.top, 20)
    .padding(.horizontal, 20)
    .onAppear {
      startPeriodicCheck()
    }
    .onDisappear {
      stopPeriodicCheck()
    }
  }

  private func startPeriodicCheck() {
    checkForNewMessages()
    checkTimer = Timer.scheduledTimer(withTimeInterval: 30.0, repeats: true) { _ in
      checkForNewMessages()
    }
  }

  private func stopPeriodicCheck() {
    checkTimer?.invalidate()
    checkTimer = nil
  }

  private func checkForNewMessages() {
    SupportTicketService.shared.getTickets { result in
      if case .success(let tickets) = result {
        DispatchQueue.main.async {
          unreadManager.updateUnreadCount(from: tickets)
        }
      }
    }
  }

  private func showSupportTickets() {
    onShowSupport?()
  }

  private func openSupportURL() {
    guard let supportURLString = remoteConfigManager.globalSettings?.supportURL,
      !supportURLString.isEmpty,
      let url = URL(string: supportURLString)
    else {
      return
    }
    NSWorkspace.shared.open(url)
  }
}

#Preview("TopBar") {
  TopBarView(onShowSupport: {})
    .frame(width: 393, height: 100)
    .background(AppColors.mainGradient)
}

struct MessagesButton: View {
  let unreadCount: Int
  let isLiquidGlassMode: Bool
  let action: () -> Void

  var body: some View {
    Button(action: action) {
      ZStack(alignment: .topTrailing) {
        HStack(spacing: 6) {
          Image(systemName: "bell.fill")
        }
        .font(.montserrat(size: 14, weight: .medium))
        .foregroundColor(.white)
        .frame(height: 20)  // Fixed height for consistency
        .padding(.horizontal, 16)
        .padding(.vertical, 10)
        .liquidGlass(isEnabled: isLiquidGlassMode)

        if unreadCount > 0 {
          ZStack {
            Circle()
              .fill(Color.red)

            Text("\(unreadCount)")
              .font(.montserrat(size: 11, weight: .bold))
              .foregroundColor(.white)
          }
          .frame(width: 24, height: 24)
          .offset(x: 8, y: -8)
        }
      }
    }
    .buttonStyle(.plain)
  }
}

struct SubscriptionExpiredButton: View {
  let isLiquidGlassMode: Bool
  let action: () -> Void

  var body: some View {
    Button(action: action) {
      HStack(spacing: 6) {
        Image(systemName: "exclamationmark.shield.fill")
      }
      .font(.montserrat(size: 14, weight: .medium))
      .foregroundColor(.orange)
      .padding(.horizontal, 16)
      .padding(.vertical, 10)
      .liquidGlass(isEnabled: isLiquidGlassMode)
    }
    .buttonStyle(.plain)
  }
}

struct SupportButton: View {
  let unreadCount: Int
  let isLiquidGlassMode: Bool
  let action: () -> Void

  var body: some View {
    Button(action: action) {
      ZStack(alignment: .topTrailing) {
        HStack(spacing: 6) {
          Image(systemName: "headphones")
          Text("support".localizedDynamic)
        }
        .font(.montserrat(size: 14, weight: .medium))
        .foregroundColor(.white)
        .frame(height: 20)
        .padding(.horizontal, 16)
        .padding(.vertical, 10)
        .liquidGlass(isEnabled: isLiquidGlassMode)

        if unreadCount > 0 {
          ZStack {
            Circle()
              .fill(Color.red)

            Text("\(unreadCount)")
              .font(.montserrat(size: 11, weight: .bold))
              .foregroundColor(.white)
          }
          .frame(width: 24, height: 24)
          .offset(x: 8, y: -8)
        }
      }
    }
    .buttonStyle(.plain)
  }
}
