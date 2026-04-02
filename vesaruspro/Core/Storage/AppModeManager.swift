import Combine
import Foundation

/// Режим работы приложения
enum AppMode: String, Codable {
  case standard  // Обычный режим с серверами
  case agent  // VPN Agent режим с VLESS/Amnezia WG
}

/// Тип протокола для Agent режима
enum AgentProtocolType: String, Codable {
  case vless  // VLESS протокол
  case amnezia  // Amnezia WG
}

/// Manager для управления режимом работы приложения
class AppModeManager: ObservableObject {
  static let shared = AppModeManager()

  @Published var currentMode: AppMode {
    didSet {
      saveMode()
    }
  }

  @Published var agentProtocol: AgentProtocolType? {
    didSet {
      saveAgentProtocol()
    }
  }

  @Published var vlessConfig: String? {
    didSet {
      saveVlessConfig()
    }
  }

  @Published var amneziaConfig: String? {
    didSet {
      saveAmneziaConfig()
    }
  }

  @Published var vlessXrayConfig: String? {
    didSet {
      saveVlessXrayConfig()
    }
  }

  private let userDefaults = UserDefaults.standard
  private let modeKey = "appMode"
  private let agentProtocolKey = "agentProtocol"
  private let vlessConfigKey = "vlessConfig"
  private let amneziaConfigKey = "amneziaConfig"
  private let vlessXrayConfigKey = "vlessXrayConfig"
  private let keychainModeKey = "com.veilnet.vezaruspro.appMode"

  private init() {
    // Initialize stored properties first
    self.currentMode = .agent
    self.agentProtocol = nil
    self.vlessConfig = nil
    self.amneziaConfig = nil

    // Load saved mode from Keychain first (survives reinstall)
    let keychainMode = loadModeFromKeychain()
    if let keychainMode = keychainMode,
      let mode = AppMode(rawValue: keychainMode)
    {
      self.currentMode = mode
      // Sync UserDefaults with Keychain value
      userDefaults.set(keychainMode, forKey: modeKey)
    } else if let savedMode = userDefaults.string(forKey: modeKey),
      let mode = AppMode(rawValue: savedMode)
    {
      self.currentMode = mode
      // Save to Keychain for future
      saveModeToKeychain(savedMode)
    } else {
      // Default to agent mode on first launch (until veilnet://vezaruspro is called)
      self.currentMode = .agent
      saveModeToKeychain("agent")
    }

    // Load agent protocol
    if let savedProtocol = userDefaults.string(forKey: agentProtocolKey),
      let protocolType = AgentProtocolType(rawValue: savedProtocol)
    {
      self.agentProtocol = protocolType
    }

    // Load configs
    self.vlessConfig = userDefaults.string(forKey: vlessConfigKey)
    self.amneziaConfig = userDefaults.string(forKey: amneziaConfigKey)
    self.vlessXrayConfig = userDefaults.string(forKey: vlessXrayConfigKey)
  }

  // MARK: - Mode Management

  /// Переключить на Agent режим
  func switchToAgentMode() {
    currentMode = .agent
  }

  /// Переключить на Standard режим
  func switchToStandardMode() {
    currentMode = .standard
  }

  /// Проверить, настроен ли Agent режим
  var isAgentConfigured: Bool {
    guard currentMode == .agent else { return false }

    switch agentProtocol {
    case .vless:
      return vlessConfig != nil
    case .amnezia:
      return amneziaConfig != nil
    case nil:
      return false
    }
  }

  /// Сохранить VLESS конфигурацию
  func saveVlessConfiguration(_ config: String) {
    agentProtocol = .vless
    vlessConfig = config
  }

  /// Сохранить Amnezia WG конфигурацию
  func saveAmneziaConfiguration(_ config: String) {
    agentProtocol = .amnezia
    amneziaConfig = config
  }

  /// Очистить конфигурацию агента
  func clearAgentConfiguration() {
    agentProtocol = nil
    vlessConfig = nil
    amneziaConfig = nil
    vlessXrayConfig = nil
  }

  /// Получить текущую конфигурацию
  func getCurrentConfig() -> String? {
    guard currentMode == .agent else { return nil }

    switch agentProtocol {
    case .vless:
      return vlessConfig
    case .amnezia:
      return amneziaConfig
    case nil:
      return nil
    }
  }

  // MARK: - Persistence

  private func saveMode() {
    userDefaults.set(currentMode.rawValue, forKey: modeKey)
    saveModeToKeychain(currentMode.rawValue)
  }

  private func saveModeToKeychain(_ mode: String) {
    let query: [String: Any] = [
      kSecClass as String: kSecClassGenericPassword,
      kSecAttrAccount as String: keychainModeKey,
      kSecAttrService as String: Bundle.main.bundleIdentifier ?? "com.veilnet.vezaruspro",
      kSecAttrAccessGroup as String: FileManager.appGroupId,
    ]

    // Delete existing
    SecItemDelete(query as CFDictionary)

    // Add new
    var addQuery = query
    addQuery[kSecValueData as String] = mode.data(using: .utf8)
    addQuery[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlock

    let status = SecItemAdd(addQuery as CFDictionary, nil)
    if status == errSecSuccess {
      #if DEBUG
        print(" Keychain: Saved app mode '\(mode)'")
      #endif
    } else {
      #if DEBUG
        print(" Keychain: Failed to save app mode. Status: \(status)")
      #endif
    }
  }

  private func loadModeFromKeychain() -> String? {
    let query: [String: Any] = [
      kSecClass as String: kSecClassGenericPassword,
      kSecAttrAccount as String: keychainModeKey,
      kSecAttrService as String: Bundle.main.bundleIdentifier ?? "com.veilnet.vezaruspro",
      kSecAttrAccessGroup as String: FileManager.appGroupId,
      kSecReturnData as String: true,
      kSecMatchLimit as String: kSecMatchLimitOne,
    ]

    var result: AnyObject?
    let status = SecItemCopyMatching(query as CFDictionary, &result)

    if status == errSecSuccess,
      let data = result as? Data,
      let mode = String(data: data, encoding: .utf8)
    {
      return mode
    }
    return nil
  }

  private func saveAgentProtocol() {
    if let agentProtocol = agentProtocol {
      userDefaults.set(agentProtocol.rawValue, forKey: agentProtocolKey)
    } else {
      userDefaults.removeObject(forKey: agentProtocolKey)
    }
  }

  private func saveVlessConfig() {
    if let vlessConfig = vlessConfig {
      userDefaults.set(vlessConfig, forKey: vlessConfigKey)
    } else {
      userDefaults.removeObject(forKey: vlessConfigKey)
    }
  }

  private func saveAmneziaConfig() {
    if let amneziaConfig = amneziaConfig {
      userDefaults.set(amneziaConfig, forKey: amneziaConfigKey)
    } else {
      userDefaults.removeObject(forKey: amneziaConfigKey)
    }
  }

  private func saveVlessXrayConfig() {
    if let vlessXrayConfig = vlessXrayConfig {
      userDefaults.set(vlessXrayConfig, forKey: vlessXrayConfigKey)
    } else {
      userDefaults.removeObject(forKey: vlessXrayConfigKey)
    }
  }

  /// Reset to default (agent mode for first launch)
  func resetToDefault() {
    currentMode = .agent
    clearAgentConfiguration()
  }
}
