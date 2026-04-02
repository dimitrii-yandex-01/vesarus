import SwiftUI

enum TabItem: Int, CaseIterable {
  case home = 0
  case subscription = 1
  case settings = 2

  var icon: String {
    switch self {
    case .home: return "home"
    case .subscription: return "subscriptions"
    case .settings: return "settings"
    }
  }

  var fillIcon: String {
    switch self {
    case .home: return "home_fill"
    case .subscription: return "subscriptions_fill"
    case .settings: return "settings_fill"
    }
  }

  var label: String {
    switch self {
    case .home: return "Home"
    case .subscription: return "Subscription"
    case .settings: return "Settings"
    }
  }
}

struct LiquidGlassTabBar: View {
  let activeTab: TabItem
  let onNavigate: (TabItem) -> Void
  var visibleTabs: [TabItem]? = nil  // Позволяет ограничить видимые вкладки

  @Namespace private var animation
  @AppStorage("isLiquidGlassMode") private var isLiquidGlassMode: Bool = true

  private var tabs: [TabItem] {
    visibleTabs ?? TabItem.allCases
  }

  var body: some View {
    HStack(spacing: 0) {
      ForEach(tabs, id: \.self) { tab in
        Button(action: {
          withAnimation(.bouncy(duration: 0.35, extraBounce: 0.1)) {
            onNavigate(tab)
          }
        }) {
          ZStack {
            // Icon - Custom asset icons
            Image(tab == activeTab ? tab.fillIcon : tab.icon)
              .resizable()
              .renderingMode(.template)
              .aspectRatio(contentMode: .fit)
              .frame(width: 20, height: 20)
              .foregroundColor(tab == activeTab ? .white : .white.opacity(0.6))
              .scaleEffect(tab == activeTab ? 1.1 : 1.0)
              .shadow(
                color: tab == activeTab && isLiquidGlassMode ? .white.opacity(0.5) : .clear,
                radius: 8, x: 0, y: 0)

            // Active Indicator (Background Glow)
            if activeTab == tab {
              if isLiquidGlassMode {
                RoundedRectangle(cornerRadius: 16)
                  .fill(Color.white.opacity(0.15))
                  .matchedGeometryEffect(id: "activeTab", in: animation)
                  .frame(width: 52, height: 40)
                  .overlay(
                    RoundedRectangle(cornerRadius: 16)
                      .stroke(
                        LinearGradient(
                          colors: [.white.opacity(0.7), .white.opacity(0.2)],
                          startPoint: .topLeading,
                          endPoint: .bottomTrailing
                        ),
                        lineWidth: 1
                      )
                      .matchedGeometryEffect(id: "activeStroke", in: animation)
                  )
              } else {
                RoundedRectangle(cornerRadius: 16)
                  .fill(Color.white.opacity(0.15))
                  .matchedGeometryEffect(id: "activeTab", in: animation)
                  .frame(width: 52, height: 40)
              }
            }
          }
          .frame(maxWidth: .infinity)
          .frame(height: 48)
          .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
      }
    }
    .padding(.horizontal, 6)
    .frame(width: CGFloat(70 * tabs.count + 10), height: 56)
    .background(
      Group {
        if isLiquidGlassMode {
          ZStack {
            // Glass Material Background
            Capsule()
              .fill(Color.white.opacity(0.1))
              .background(.ultraThinMaterial, in: Capsule())

            // Border with gradient for 3D effect
            Capsule()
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
          // Soft drop shadow
          .shadow(color: Color.black.opacity(0.3), radius: 15, x: 0, y: 10)
        } else {
          // Standard flat background
          Capsule()
            .fill(Color.white.opacity(0.1))
        }
      }
    )
    .padding(.bottom, 20)
  }
}
