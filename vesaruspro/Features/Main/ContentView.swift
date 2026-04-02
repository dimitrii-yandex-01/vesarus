import NetworkExtension
import SwiftUI

struct ContentView: View {
  @State private var activeTab: TabItem = .home
  @State private var showingSupportTickets: Bool = false
  @State private var showingMessages: Bool = false
  @State private var showOnboarding: Bool = false
  @ObservedObject private var appModeManager = AppModeManager.shared
  @AppStorage("hasSeenStandardModeOnboarding") private var hasSeenStandardModeOnboarding: Bool =
    false

  var body: some View {
    ZStack {
      // Проверяем режим работы приложения
      if appModeManager.currentMode == .agent {
        // Agent Mode - показываем только VLESS/Amnezia сервер
        AgentModeContentView(
          activeTab: $activeTab,
          showingSupportTickets: $showingSupportTickets
        )
      } else {
        // Standard Mode - стандартный режим с выбором серверов
        if showOnboarding {
          OnboardingView(showOnboarding: $showOnboarding)
            .transition(.opacity)
        } else {
          StandardModeContentView(
            activeTab: $activeTab,
            showingSupportTickets: $showingSupportTickets,
            showingMessages: $showingMessages
          )
        }
      }
    }
    .onAppear {
      refreshTicketsOnAppear()
      checkStandardModeOnboarding()
    }
    .onChange(of: appModeManager.currentMode) { oldValue, newValue in
      if oldValue == .agent && newValue == .standard {
        checkStandardModeOnboarding()
      }
    }
    .onChange(of: showOnboarding) { oldValue, newValue in
      if oldValue && !newValue {
        hasSeenStandardModeOnboarding = true
      }
    }
  }

  private func refreshTicketsOnAppear() {
    DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) {
      NotificationCenter.default.post(name: NSNotification.Name("RefreshTickets"), object: nil)
    }
  }

  private func checkStandardModeOnboarding() {
    if appModeManager.currentMode == .standard && !hasSeenStandardModeOnboarding {
      DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) {
        withAnimation {
          showOnboarding = true
        }
      }
    }
  }
}

// MARK: - Standard Mode Content
struct StandardModeContentView: View {
  @Binding var activeTab: TabItem
  @Binding var showingSupportTickets: Bool
  @Binding var showingMessages: Bool

  var body: some View {
    Group {
      if showingMessages {
        MessagesView(onBack: hideMessages)
      } else if showingSupportTickets {
        SupportTicketsListView(onBack: hideSupport)
      } else {
        switch activeTab {
        case .home:
          MainView(
            onNavigate: handleNavigation, onShowSupport: showSupport, onShowMessages: showMessages)
        case .subscription:
          SubscriptionView(onNavigate: handleNavigation)
        case .settings:
          SettingsView(onNavigate: handleNavigation)
        default:
          MainView(
            onNavigate: handleNavigation, onShowSupport: showSupport, onShowMessages: showMessages)
        }
      }
    }
  }

  private func handleNavigation(to tab: TabItem) {
    showingSupportTickets = false
    showingMessages = false
    withAnimation(.easeInOut(duration: 0.3)) {
      activeTab = tab
    }
  }

  private func showSupport() {
    withAnimation(.easeInOut(duration: 0.3)) {
      showingSupportTickets = true
    }
  }

  private func hideSupport() {
    withAnimation(.easeInOut(duration: 0.3)) {
      showingSupportTickets = false
    }
  }

  private func showMessages() {
    withAnimation(.easeInOut(duration: 0.3)) {
      showingMessages = true
    }
  }

  private func hideMessages() {
    withAnimation(.easeInOut(duration: 0.3)) {
      showingMessages = false
    }
  }
}

// MARK: - Agent Mode Content
struct AgentModeContentView: View {
  @Binding var activeTab: TabItem
  @Binding var showingSupportTickets: Bool
  @ObservedObject private var appModeManager = AppModeManager.shared
  @AppStorage("hasCompletedAgentSetup") private var hasCompletedAgentSetup: Bool = false

  var body: some View {
    ZStack {
      Group {
        if showingSupportTickets {
          SupportTicketsListView(onBack: hideSupport)
        } else {
          switch activeTab {
          case .home:
            AgentModeMainView(onNavigate: handleNavigation, onShowSupport: showSupport)
          case .settings:
            SettingsView(onNavigate: handleNavigation)
          default:
            AgentModeMainView(onNavigate: handleNavigation, onShowSupport: showSupport)
          }
        }
      }

      // Show AgentModeSetupView when hasCompletedAgentSetup is false
      if !hasCompletedAgentSetup {
        AgentModeSetupView(onComplete: $hasCompletedAgentSetup)
      }
    }
  }

  private func handleNavigation(to tab: TabItem) {
    showingSupportTickets = false
    withAnimation(.easeInOut(duration: 0.3)) {
      activeTab = tab
    }
  }

  private func showSupport() {
    withAnimation(.easeInOut(duration: 0.3)) {
      showingSupportTickets = true
    }
  }

  private func hideSupport() {
    withAnimation(.easeInOut(duration: 0.3)) {
      showingSupportTickets = false
    }
  }
}

#Preview("ContentView") {
  ContentView()
    .frame(width: 393, height: 852)
}
