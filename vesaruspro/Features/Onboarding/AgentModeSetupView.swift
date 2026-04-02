import AppKit
import SwiftUI
import UniformTypeIdentifiers

/// Экран настройки Agent режима (ввод VLESS или Amnezia WG конфигурации)
struct AgentModeSetupView: View {
  @AppStorage("agentProtocol") private var agentProtocol: String = "vless"
  @AppStorage("vlessConfig") private var vlessConfig: String = ""
  @AppStorage("amneziaConfig") private var amneziaConfig: String = ""
  @ObservedObject private var remoteConfigManager = RemoteConfigManager.shared

  @State private var vlessInput: String = ""
  @State private var selectedProtocol: AgentProtocolType = .vless
  @State private var showError: Bool = false
  @State private var errorMessage: String = ""
  @State private var showFilePicker: Bool = false
  @Binding var onComplete: Bool

  var body: some View {
    GeometryReader { geometry in
      ZStack {
        // Background
        AppBackground()

        AppColors.mainGradient
          .opacity(0.6)
          .ignoresSafeArea()

        ScrollView {
          VStack(spacing: 16) {
            // Header
            VStack(spacing: 10) {
              Text("choose_protocol".localized)
                .font(.system(size: 22, weight: .bold))
                .foregroundColor(.white)
                .padding(.top, 50)

              Text("protocol_description".localized)
                .font(.system(size: 13))
                .foregroundColor(.white.opacity(0.8))
                .multilineTextAlignment(.center)
                .padding(.horizontal, 30)
            }

            // VLESS Card
            VStack(alignment: .leading, spacing: 12) {
              HStack {
                // Icon
                Image("vless")
                  .resizable()
                  .scaledToFit()
                  .frame(width: 40, height: 40)

                VStack(alignment: .leading, spacing: 4) {
                  Text("VLESS")
                    .font(.system(size: 17, weight: .semibold))
                    .foregroundColor(.white)
                }

                Spacer()

                // Radio button
                Circle()
                  .stroke(
                    selectedProtocol == .vless
                      ? Color(red: 0.5, green: 0.3, blue: 0.9) : Color.white.opacity(0.3),
                    lineWidth: 2
                  )
                  .frame(width: 24, height: 24)
                  .overlay(
                    Circle()
                      .fill(Color(red: 0.5, green: 0.3, blue: 0.9))
                      .frame(width: 14, height: 14)
                      .opacity(selectedProtocol == .vless ? 1 : 0)
                  )
              }

              Text("vless_description".localized)
                .font(.system(size: 13))
                .foregroundColor(.white.opacity(0.7))

              // VLESS Input
              TextField("vless://", text: $vlessInput)
                .textFieldStyle(.plain)
                .padding(12)
                .background(
                  RoundedRectangle(cornerRadius: 10)
                    .fill(Color.white.opacity(0.05))
                )
                .foregroundColor(.white)
                .font(.system(size: 13))
                .disabled(selectedProtocol != .vless)

              Button(action: {
                saveVlessConfiguration()
              }) {
                Text("finish".localized)
                  .font(.system(size: 15, weight: .medium))
                  .foregroundColor(.white)
                  .frame(maxWidth: .infinity)
                  .frame(height: 44)
                  .background(
                    RoundedRectangle(cornerRadius: 10)
                      .fill(
                        !vlessInput.isEmpty && selectedProtocol == .vless
                          ? LinearGradient(
                            colors: [
                              Color(red: 0.5, green: 0.3, blue: 0.9),
                              Color(red: 0.4, green: 0.2, blue: 0.8),
                            ],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                          )
                          : LinearGradient(
                            colors: [
                              Color.white.opacity(0.1),
                              Color.white.opacity(0.1),
                            ],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                          )
                      )
                  )
              }
              .buttonStyle(.plain)
              .disabled(selectedProtocol != .vless || vlessInput.isEmpty)
            }
            .padding(16)
            .background(
              RoundedRectangle(cornerRadius: 16)
                .fill(Color.white.opacity(0.05))
                .overlay(
                  RoundedRectangle(cornerRadius: 16)
                    .stroke(
                      selectedProtocol == .vless
                        ? Color(red: 0.5, green: 0.3, blue: 0.9).opacity(0.8) : Color.clear,
                      lineWidth: 1.5)
                )
            )
            .padding(.horizontal, 20)
            .onTapGesture {
              selectedProtocol = .vless
            }

            // Amnezia Card
            VStack(alignment: .leading, spacing: 12) {
              HStack {
                // Icon
                Image("amnezia")
                  .resizable()
                  .scaledToFit()
                  .frame(width: 40, height: 40)

                VStack(alignment: .leading, spacing: 4) {
                  Text("Amnezia")
                    .font(.system(size: 17, weight: .semibold))
                    .foregroundColor(.white)
                }

                Spacer()

                // Radio button
                Circle()
                  .stroke(
                    selectedProtocol == .amnezia
                      ? Color(red: 0.5, green: 0.3, blue: 0.9) : Color.white.opacity(0.3),
                    lineWidth: 2
                  )
                  .frame(width: 24, height: 24)
                  .overlay(
                    Circle()
                      .fill(Color(red: 0.5, green: 0.3, blue: 0.9))
                      .frame(width: 14, height: 14)
                      .opacity(selectedProtocol == .amnezia ? 1 : 0)
                  )
              }

              Text("amnezia_description".localized)
                .font(.system(size: 13))
                .foregroundColor(.white.opacity(0.7))

              Button(action: {
                openAmneziaFilePicker()
              }) {
                Text("choose_configuration".localized)
                  .font(.system(size: 15, weight: .medium))
                  .foregroundColor(.white)
                  .frame(maxWidth: .infinity)
                  .frame(height: 44)
                  .background(
                    RoundedRectangle(cornerRadius: 10)
                      .fill(
                        selectedProtocol == .amnezia
                          ? LinearGradient(
                            colors: [
                              Color(red: 0.5, green: 0.3, blue: 0.9),
                              Color(red: 0.4, green: 0.2, blue: 0.8),
                            ],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                          )
                          : LinearGradient(
                            colors: [
                              Color.white.opacity(0.1),
                              Color.white.opacity(0.1),
                            ],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                          )
                      )
                  )
              }
              .buttonStyle(.plain)
              .disabled(selectedProtocol != .amnezia)
            }
            .padding(16)
            .background(
              RoundedRectangle(cornerRadius: 16)
                .fill(Color.white.opacity(0.05))
                .overlay(
                  RoundedRectangle(cornerRadius: 16)
                    .stroke(
                      selectedProtocol == .amnezia
                        ? Color(red: 0.5, green: 0.3, blue: 0.9).opacity(0.8) : Color.clear,
                      lineWidth: 1.5)
                )
            )
            .padding(.horizontal, 20)
            .onTapGesture {
              selectedProtocol = .amnezia
            }

            Spacer().frame(height: 8)

            // Support Section
            VStack(spacing: 12) {
              Text("setup_help_message".localized)
                .font(.system(size: 13))
                .foregroundColor(.white.opacity(0.7))
                .multilineTextAlignment(.center)
                .padding(.horizontal, 40)

              Button(action: openSupportURL) {
                HStack(spacing: 6) {
                  Image(systemName: "headphones")
                  Text("support".localized)
                }
                .font(.system(size: 15, weight: .medium))
                .foregroundColor(.white)
                .frame(maxWidth: .infinity)
                .frame(height: 44)
                .background(
                  RoundedRectangle(cornerRadius: 10)
                    .fill(
                      LinearGradient(
                        colors: [
                          Color(red: 0.5, green: 0.3, blue: 0.9),
                          Color(red: 0.4, green: 0.2, blue: 0.8),
                        ],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                      )
                    )
                )
              }
              .buttonStyle(.plain)
              .padding(.horizontal, 20)
            }
            .padding(.bottom, 30)
          }
        }
      }
    }
    .alert("Error", isPresented: $showError) {
      Button("OK", role: .cancel) {}
    } message: {
      Text(errorMessage)
    }
    .ignoresSafeArea()
  }

  private func saveVlessConfiguration() {
    let trimmedConfig = vlessInput.trimmingCharacters(in: .whitespacesAndNewlines)

    guard !trimmedConfig.isEmpty else {
      showError = true
      errorMessage = "config_empty_error".localized
      return
    }

    if validateVlessConfig(trimmedConfig) {
      // Сохраняем через AppModeManager
      let manager = AppModeManager.shared
      manager.vlessConfig = trimmedConfig
      manager.agentProtocol = .vless
      manager.currentMode = .agent

      // Также сохраняем в UserDefaults для совместимости
      vlessConfig = trimmedConfig
      agentProtocol = "vless"
      UserDefaults.standard.set("agent", forKey: "appMode")

      // Проверяем тип конфигурации
      let lowerConfig = trimmedConfig.lowercased()
      if lowerConfig.contains("[interface]") {
        #if DEBUG
          print("[AgentModeSetup] WireGuard format config detected, configuring VPN")
        #endif

        // Это WireGuard конфигурация - создаем VPN профиль
        VPNManager.shared.saveProfile(wgConfig: trimmedConfig) { error in
          DispatchQueue.main.async {
            if error == nil {
              #if DEBUG
                print("[AgentModeSetup] WireGuard VPN profile saved successfully")
              #endif

              // Даем время на обработку системой (важно для запроса разрешений)
              DispatchQueue.main.asyncAfter(deadline: .now() + 1.0) {
                self.onComplete = true
              }
            } else {
              #if DEBUG
                print(
                  "[AgentModeSetup] ERROR: VPN profile save failed: \(error?.localizedDescription ?? "unknown")"
                )
              #endif
              self.showError = true
              self.errorMessage = "invalid_wireguard_format".localized
            }
          }
        }
      } else if trimmedConfig.hasPrefix("vless://") {
        #if DEBUG
          print("[AgentModeSetup] VLESS URL detected")
        #endif

        // Парсим VLESS URL для валидации
        guard let vlessConfig = VLESSParser.parseVLESSURL(trimmedConfig) else {
          #if DEBUG
            print("[AgentModeSetup] ERROR: Failed to parse VLESS URL")
          #endif
          showError = true
          errorMessage = "invalid_vless_url".localized
          return
        }

        #if DEBUG
          print("[AgentModeSetup] VLESS config parsed:")
          print("[AgentModeSetup] Server: \(vlessConfig.serverAddress):\(vlessConfig.port)")
          print("[AgentModeSetup] Security: \(vlessConfig.security)")
          print("[AgentModeSetup] Type: \(vlessConfig.type)")
        #endif

        // VLESS URL сохранен, но для подключения нужна WireGuard конфигурация
        // Показываем информационное сообщение
        showError = true
        errorMessage = """
          VLESS URL обнаружен: \(vlessConfig.serverAddress):\(vlessConfig.port)

          Для подключения требуется WireGuard конфигурация:

          1⃣ Свяжитесь с вашим VPN провайдером
          2⃣ Запросите WireGuard конфигурацию (начинается с [Interface])
          3⃣ Вставьте WireGuard конфигурацию в это поле

          Или используйте Amnezia WireGuard файл (.conf)

          VLESS и WireGuard - разные протоколы, прямая конвертация невозможна.
          """

        // Всё равно помечаем как завершенное через 3 секунды
        DispatchQueue.main.asyncAfter(deadline: .now() + 3.0) {
          self.onComplete = true
        }
      } else {
        // Неизвестный формат конфигурации
        showError = true
        errorMessage = "invalid_config_format".localized
      }
    } else {
      showError = true
      errorMessage = "invalid_config_format".localized
    }
  }

  private func validateVlessConfig(_ config: String) -> Bool {
    let lowerConfig = config.lowercased()
    // Принимаем WireGuard конфигурацию или VLESS URL
    let isWireGuard = lowerConfig.contains("[interface]") && lowerConfig.contains("[peer]")
    let isVLESS = lowerConfig.hasPrefix("vless://")
    return isWireGuard || isVLESS
  }

  private func openAmneziaFilePicker() {
    let panel = NSOpenPanel()
    panel.title = "Выберите конфигурацию Amnezia WG"
    panel.message = "Выберите файл конфигурации (.conf)"
    panel.canChooseFiles = true
    panel.canChooseDirectories = false
    panel.allowsMultipleSelection = false
    panel.allowedContentTypes = [.init(filenameExtension: "conf")].compactMap { $0 }

    panel.begin { response in
      if response == .OK, let url = panel.url {
        readAmneziaConfig(from: url)
      }
    }
  }

  private func readAmneziaConfig(from url: URL) {
    do {
      let configContent = try String(contentsOf: url, encoding: .utf8)

      if validateAmneziaConfig(configContent) {
        // Сохраняем через AppModeManager
        let manager = AppModeManager.shared
        manager.amneziaConfig = configContent
        manager.agentProtocol = .amnezia
        manager.currentMode = .agent

        // Также сохраняем в UserDefaults для совместимости
        amneziaConfig = configContent
        agentProtocol = "amnezia"
        UserDefaults.standard.set("agent", forKey: "appMode")

        #if DEBUG
          print("[AgentModeSetup] Configuring VPN with Amnezia config")
        #endif

        // Используем тот же метод saveProfile, что и стандартный режим
        VPNManager.shared.saveProfile(wgConfig: configContent) { error in
          DispatchQueue.main.async {
            if error == nil {
              #if DEBUG
                print("[AgentModeSetup] Amnezia VPN profile saved successfully")
              #endif

              // Даем время на обработку системой (важно для запроса разрешений)
              DispatchQueue.main.asyncAfter(deadline: .now() + 1.0) {
                self.onComplete = true
              }
            } else {
              #if DEBUG
                print(
                  "[AgentModeSetup] ERROR: Amnezia VPN profile save failed: \(error?.localizedDescription ?? "unknown")"
                )
              #endif
              self.showError = true
              self.errorMessage = "vpn_setup_failed".localized
            }
          }
        }
      } else {
        showError = true
        errorMessage = "invalid_amnezia_format".localized
      }
    } catch {
      showError = true
      errorMessage = "file_read_error".localized + error.localizedDescription
    }
  }

  private func validateAmneziaConfig(_ config: String) -> Bool {
    let lowercased = config.lowercased()
    return lowercased.contains("[interface]") && lowercased.contains("[peer]")
  }

  private func skipToStandardMode() {
    let manager = AppModeManager.shared
    manager.currentMode = .standard
    UserDefaults.standard.set("standard", forKey: "appMode")

    onComplete = true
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

#Preview("AgentModeSetupView") {
  AgentModeSetupView(onComplete: .constant(false))
    .frame(width: 393, height: 852)
}
