import AppKit
import SwiftUI

struct SettingsView: View {
  @AppStorage("isLiquidGlassMode") private var isLiquidGlassMode: Bool = true
  @StateObject private var languageManager = LanguageManager.shared
  @ObservedObject private var remoteConfigManager = RemoteConfigManager.shared
  @ObservedObject private var appModeManager = AppModeManager.shared
  @State private var showLanguageMenu: Bool = false
  @State private var showLanguageSelector = false
  @State private var isUpdatingServers = false
  @State private var showServersUpdatedAlert = false

  var onNavigate: (TabItem) -> Void

  var body: some View {
    ZStack {
      // Background Gradient
      AppBackground()

      VStack(spacing: 0) {
        // Header
        Text("settings".localizedDynamic)
          .font(.system(size: 20, weight: .semibold))
          .foregroundColor(.white)
          .padding(.top, 20)
          .padding(.bottom, 30)

        // Menu Items
        ZStack(alignment: .topTrailing) {
          VStack(spacing: 12) {
            // Terms of Use - opens URL from Firebase
            SettingsSimpleButton(title: "terms_of_use".localizedDynamic) {
              openTermsOfUseURL()
            }

            // Privacy Policy - opens URL from Firebase
            SettingsSimpleButton(title: "privacy_policy".localizedDynamic) {
              openPrivacyPolicyURL()
            }

            // Update Servers — только для Standard Mode
            if appModeManager.currentMode != .agent {
              SettingsSimpleButton(
                title: "update_servers".localizedDynamic, isLoading: isUpdatingServers
              ) {
                updateServers()
              }
            }

            // Language Selection with Dropdown
            SettingsLanguageDropdown(
              currentLanguage: languageManager.getCurrentLanguageName(),
              currentFlag: languageManager.getCurrentLanguageFlag(),
              isOpen: $showLanguageMenu
            ) { selectedLanguageCode in
              withAnimation {
                languageManager.setLanguage(selectedLanguageCode)
                showLanguageMenu = false
              }
            }

            // Liquid Glass Mode Toggle
            SettingsToggleButton(
              title: "liquid_glass_mode".localizedDynamic,
              isOn: $isLiquidGlassMode
            )
          }
          .padding(.horizontal, 20)

          // Dropdown overlay - appears above other elements (from right)
          if showLanguageMenu {
            VStack(spacing: 0) {
              LanguageDropdownOption(
                flag: "🇷🇺",
                name: "language_russian".localizedDynamic,
                code: "ru",
                isSelected: languageManager.getCurrentLanguageName()
                  == "language_russian".localizedDynamic
              ) {
                withAnimation {
                  languageManager.setLanguage("ru")
                  showLanguageMenu = false
                }
              }

              Divider()
                .background(Color.white.opacity(0.1))

              LanguageDropdownOption(
                flag: "🇬🇧",
                name: "language_english".localizedDynamic,
                code: "en",
                isSelected: languageManager.getCurrentLanguageName()
                  == "language_english".localizedDynamic
              ) {
                withAnimation {
                  languageManager.setLanguage("en")
                  showLanguageMenu = false
                }
              }
            }
            .frame(width: 160)
            .background(
              ZStack {
                RoundedRectangle(cornerRadius: 16)
                  .fill(Color.white.opacity(0.1))
                  .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 16))

                RoundedRectangle(cornerRadius: 16)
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
              .shadow(color: Color.black.opacity(0.4), radius: 12, x: 0, y: 6)
            )
            .offset(x: -20, y: 105)
            .zIndex(1000)
          }
        }

        Spacer()

        // Footer Info
        VStack(spacing: 4) {
          Text(
            "app_version".localizedDynamic(
              Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "1.0.0")
          )
          .font(.caption)
          .foregroundColor(.white.opacity(0.5))
          Text("app_copyright".localizedDynamic)
            .font(.caption)
            .foregroundColor(.white.opacity(0.5))
        }
        .padding(.bottom, 30)

        // Bottom Navigation Bar
        LiquidGlassTabBar(
          activeTab: .settings,
          onNavigate: onNavigate,
          visibleTabs: appModeManager.currentMode == .agent ? [.home, .settings] : nil
        )
      }
    }
    .sheet(isPresented: $showLanguageSelector) {
      LanguageSelectorView()
    }
    .alert("servers_updated_title".localizedDynamic, isPresented: $showServersUpdatedAlert) {
      Button("ok".localizedDynamic, role: .cancel) {}
    } message: {
      Text("servers_updated_message".localizedDynamic)
    }
  }

  // MARK: - Private Methods

  private func updateServers() {
    guard !isUpdatingServers else { return }
    isUpdatingServers = true
    APIClient.shared.updateServers { result in
      DispatchQueue.main.async {
        switch result {
        case .success:
          Task {
            await RegionServerManager.shared.refreshData()
            await MainActor.run {
              self.isUpdatingServers = false
              self.showServersUpdatedAlert = true
            }
          }
        case .failure:
          self.isUpdatingServers = false
        }
      }
    }
  }

  // MARK: - Private Methods

  private func openPrivacyPolicyURL() {
    guard let privacyURLString = remoteConfigManager.globalSettings?.privacyPolicyURL,
      !privacyURLString.isEmpty,
      let url = URL(string: privacyURLString)
    else {
      print("[SettingsView] Privacy Policy URL not available or invalid")
      return
    }

    print("[SettingsView] Opening Privacy Policy URL: \(privacyURLString)")
    NSWorkspace.shared.open(url)
  }

  private func openTermsOfUseURL() {
    guard let termsURLString = remoteConfigManager.globalSettings?.usageRulesURL,
      !termsURLString.isEmpty,
      let url = URL(string: termsURLString)
    else {
      print("[SettingsView] Terms of Use URL not available or invalid")
      return
    }

    print("[SettingsView] Opening Terms of Use URL: \(termsURLString)")
    NSWorkspace.shared.open(url)
  }
}

// Helper Components

// Simple button for Terms/Privacy
struct SettingsSimpleButton: View {
  let title: String
  var isLoading: Bool = false
  let action: () -> Void
  @AppStorage("isLiquidGlassMode") private var isLiquidGlassMode: Bool = true

  var body: some View {
    Button(action: action) {
      HStack {
        Text(title)
          .font(.system(size: 16))
          .foregroundColor(.white)
          .frame(maxWidth: .infinity, alignment: .leading)

        if isLoading {
          ProgressView()
            .progressViewStyle(.circular)
            .scaleEffect(0.7)
            .tint(.white)
        }
      }
      .padding(16)
      .background(
        Group {
          if isLiquidGlassMode {
            ZStack {
              RoundedRectangle(cornerRadius: 16)
                .fill(Color.white.opacity(0.1))
                .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 16))

              RoundedRectangle(cornerRadius: 16)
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
            .shadow(color: Color.black.opacity(0.2), radius: 8, x: 0, y: 4)
          } else {
            RoundedRectangle(cornerRadius: 16)
              .fill(Color.white.opacity(0.08))
          }
        }
      )
    }
    .buttonStyle(.plain)
  }
}

// Language selection button with flag and name
struct SettingsLanguageButton: View {
  let title: String
  let language: String
  let flag: String
  let action: () -> Void

  var body: some View {
    Button(action: action) {
      HStack {
        Text(title)
          .font(.system(size: 16))
          .foregroundColor(.white)

        Spacer()

        HStack(spacing: 8) {
          Text(language)
            .font(.system(size: 15))
            .foregroundColor(.white.opacity(0.7))

          Text(flag)
            .font(.system(size: 20))

          Image(systemName: "chevron.down")
            .font(.system(size: 12))
            .foregroundColor(.white.opacity(0.5))
        }
      }
      .padding(16)
      .background(
        ZStack {
          RoundedRectangle(cornerRadius: 16)
            .fill(Color.white.opacity(0.1))
            .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 16))

          RoundedRectangle(cornerRadius: 16)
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
        .shadow(color: Color.black.opacity(0.2), radius: 8, x: 0, y: 4)
      )
    }
    .buttonStyle(.plain)
  }
}

// Toggle between Liquid Glass and Standard modes
struct SettingsToggleButton: View {
  let title: String
  @Binding var isOn: Bool

  var body: some View {
    Button(action: {
      withAnimation(.easeInOut(duration: 0.3)) {
        isOn.toggle()
      }
    }) {
      VStack(spacing: 12) {
        HStack {
          VStack(alignment: .leading, spacing: 4) {
            Text(title)
              .font(.system(size: 16, weight: .semibold))
              .foregroundColor(.white)
          }

          Spacer()

          ZStack {
            // Background
            Capsule()
              .fill(isOn ? AppColors.primary.opacity(0.2) : Color.white.opacity(0.1))

            // Toggle circle
            Circle()
              .fill(AppColors.primary)
              .padding(3)
              .offset(x: isOn ? 12 : -12)
          }
          .frame(width: 50, height: 30)
        }
        .padding(16)
        .background(
          Group {
            if isOn {
              ZStack {
                RoundedRectangle(cornerRadius: 16)
                  .fill(Color.white.opacity(0.1))
                  .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 16))

                RoundedRectangle(cornerRadius: 16)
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
              .shadow(color: Color.black.opacity(0.2), radius: 8, x: 0, y: 4)
            } else {
              RoundedRectangle(cornerRadius: 16)
                .fill(Color.white.opacity(0.08))
            }
          }
        )

      }
    }
    .buttonStyle(.plain)
  }
}

struct SettingsMenuButton: View {
  let title: String
  var subtitle: String? = nil
  var icon: String? = nil
  let action: () -> Void

  var body: some View {
    LiquidButton(action: action) {
      HStack {
        if let icon = icon {
          Text(icon)
            .font(.system(size: 24))
        }

        Text(title)
          .font(.system(size: 16))
          .foregroundColor(.white)

        Spacer()

        if let subtitle = subtitle {
          Text(subtitle)
            .font(.system(size: 14))
            .foregroundColor(.white.opacity(0.6))
        }

        Image(systemName: "chevron.right")
          .font(.system(size: 14))
          .foregroundColor(.white.opacity(0.4))
      }
      .padding(16)
    }
  }
}

struct SettingsMenuRow<Content: View>: View {
  let content: () -> Content
  let action: () -> Void

  init(@ViewBuilder content: @escaping () -> Content, action: @escaping () -> Void = {}) {
    self.content = content
    self.action = action
  }

  var body: some View {
    LiquidButton(action: action) {
      content()
        .padding(16)
    }
  }
}

// MARK: - Language Dropdown Component

struct SettingsLanguageDropdown: View {
  let currentLanguage: String
  let currentFlag: String
  @Binding var isOpen: Bool
  let onLanguageSelected: (String) -> Void
  @AppStorage("isLiquidGlassMode") private var isLiquidGlassMode: Bool = true

  var body: some View {
    Button(action: {
      withAnimation {
        isOpen.toggle()
      }
    }) {
      HStack {
        Text("language".localizedDynamic)
          .font(.system(size: 16))
          .foregroundColor(.white)
          .frame(maxWidth: .infinity, alignment: .leading)

        HStack(spacing: 8) {
          Text(currentLanguage)
            .font(.system(size: 15))
            .foregroundColor(.white.opacity(0.7))

          Text(currentFlag)
            .font(.system(size: 20))

          Image(systemName: "chevron.down")
            .font(.system(size: 12))
            .foregroundColor(.white.opacity(0.5))
            .rotationEffect(.degrees(isOpen ? 180 : 0))
        }
      }
      .padding(16)
      .background(
        Group {
          if isLiquidGlassMode {
            ZStack {
              RoundedRectangle(cornerRadius: 16)
                .fill(Color.white.opacity(0.1))
                .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 16))

              RoundedRectangle(cornerRadius: 16)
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
            .shadow(color: Color.black.opacity(0.2), radius: 8, x: 0, y: 4)
          } else {
            RoundedRectangle(cornerRadius: 16)
              .fill(Color.white.opacity(0.08))
          }
        }
      )
    }
    .buttonStyle(.plain)
  }
}

struct LanguageDropdownOption: View {
  let flag: String
  let name: String
  let code: String
  let isSelected: Bool
  let action: () -> Void

  var body: some View {
    Button(action: action) {
      HStack {
        Text(flag)
          .font(.system(size: 18))

        Text(name)
          .font(.system(size: 15))
          .foregroundColor(.white)

        Spacer()

        if isSelected {
          Image(systemName: "checkmark")
            .font(.system(size: 14, weight: .semibold))
            .foregroundColor(.green)
        }
      }
      .padding(.vertical, 12)
      .padding(.horizontal, 16)
      .background(isSelected ? Color.white.opacity(0.08) : Color.clear)
    }
    .buttonStyle(.plain)
  }
}

#Preview("Settings") {
  SettingsView(onNavigate: { _ in })
    .frame(width: 800, height: 600)
}
