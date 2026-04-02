import Foundation

// MARK: - UI Models

struct Region: Identifiable, Codable, Hashable {
  let id: String
  let name: String
  let code: String
  let flagEmoji: String
  let flagUrl: String?
  let serverCount: Int
  let isPremium: Bool
  let latency: Int?
  let available: Bool
  let trafficLimited: Bool

  enum CodingKeys: String, CodingKey {
    case code = "region_code"
    case flagUrl = "flag_url"
    case available
    case trafficLimited = "traffic_limited"
    case translations
  }

  struct Translations: Codable {
    let ru: String?
    let en: String
  }

  init(
    id: String = UUID().uuidString, name: String, code: String, flagEmoji: String,
    flagUrl: String? = nil, serverCount: Int = 1, isPremium: Bool = false, latency: Int? = nil,
    available: Bool = true, trafficLimited: Bool = false
  ) {
    self.id = id
    self.name = name
    self.code = code
    self.flagEmoji = flagEmoji
    self.flagUrl = flagUrl
    self.serverCount = serverCount
    self.isPremium = isPremium
    self.latency = latency
    self.available = available
    self.trafficLimited = trafficLimited
  }

  init(from decoder: Decoder) throws {
    let container = try decoder.container(keyedBy: CodingKeys.self)

    // Decode region_code and normalize to uppercase
    let regionCode = try container.decode(String.self, forKey: .code).uppercased()
    self.code = regionCode
    self.id = regionCode  // Use region_code as ID

    // Decode translations
    let translations = try container.decode(Translations.self, forKey: .translations)
    self.name = translations.en  // Use English name

    // Decode flag_url
    self.flagUrl = try container.decodeIfPresent(String.self, forKey: .flagUrl)

    // Decode available
    self.available = try container.decodeIfPresent(Bool.self, forKey: .available) ?? true

    // Decode traffic_limited
    self.trafficLimited = try container.decodeIfPresent(Bool.self, forKey: .trafficLimited) ?? false

    // Generate flag emoji from country code
    self.flagEmoji = Self.countryFlag(regionCode)

    // Set defaults for fields not in API response
    self.serverCount = 1
    self.isPremium = false
    self.latency = nil
  }

  func encode(to encoder: Encoder) throws {
    var container = encoder.container(keyedBy: CodingKeys.self)
    try container.encode(code, forKey: .code)
    try container.encode(flagUrl, forKey: .flagUrl)
    try container.encode(available, forKey: .available)
    try container.encode(trafficLimited, forKey: .trafficLimited)

    let translations = Translations(ru: nil, en: name)
    try container.encode(translations, forKey: .translations)
  }

  // Helper for backward compatibility
  var regionCode: String { code }

  /// Returns localized region name
  func localizedName() -> String {
    let currentLanguage = LanguageManager.shared.currentLanguage

    // Country localization dictionary
    let countryNames: [String: [String: String]] = [
      "RU": ["en": "Russia", "ru": "Россия"],
      "US": ["en": "United States", "ru": "США"],
      "NL": ["en": "Netherlands", "ru": "Нидерланды"],
      "ES": ["en": "Spain", "ru": "Испания"],
      "DE": ["en": "Germany", "ru": "Германия"],
      "PL": ["en": "Poland", "ru": "Польша"],
      "FR": ["en": "France", "ru": "Франция"],
      "GB": ["en": "United Kingdom", "ru": "Великобритания"],
      "CA": ["en": "Canada", "ru": "Канада"],
      "AU": ["en": "Australia", "ru": "Австралия"],
      "JP": ["en": "Japan", "ru": "Япония"],
      "SG": ["en": "Singapore", "ru": "Сингапур"],
      "HK": ["en": "Hong Kong", "ru": "Гонконг"],
      "IN": ["en": "India", "ru": "Индия"],
      "BR": ["en": "Brazil", "ru": "Бразилия"],
      "MX": ["en": "Mexico", "ru": "Мексика"],
    ]

    let countryCode = code.uppercased()
    if let translations = countryNames[countryCode],
      let localizedName = translations[currentLanguage]
    {
      return localizedName
    }

    // Fallback to English name or original
    return name
  }

  /// Returns flag emoji by country code (if countryFlag doesn't work)
  private func getFlagFromCode(_ code: String) -> String {
    let flagMap: [String: String] = [
      "RU": "🇷🇺", "US": "🇺🇸", "NL": "🇳🇱", "ES": "🇪🇸",
      "DE": "🇩🇪", "PL": "🇵🇱", "FR": "🇫🇷", "GB": "🇬🇧",
      "CA": "🇨🇦", "AU": "🇦🇺", "JP": "🇯🇵", "SG": "🇸🇬",
      "HK": "🇭🇰", "IN": "🇮🇳", "BR": "🇧🇷", "MX": "🇲🇽",
    ]
    return flagMap[code.uppercased()] ?? ""
  }

  // Generate flag emoji from country code (ISO 3166-1 alpha-2)
  private static func countryFlag(_ countryCode: String) -> String {
    let code = countryCode.uppercased()
    guard code.count == 2 else {
      return ""
    }

    // Fallback map for common countries
    let flagMap: [String: String] = [
      "RU": "🇷🇺", "US": "🇺🇸", "NL": "🇳🇱", "ES": "🇪🇸",
      "DE": "🇩🇪", "PL": "🇵🇱", "FR": "🇫🇷", "GB": "🇬🇧",
      "CA": "🇨🇦", "AU": "🇦🇺", "JP": "🇯🇵", "SG": "🇸🇬",
      "HK": "🇭🇰", "IN": "🇮🇳", "BR": "🇧🇷", "MX": "🇲🇽",
    ]

    // Try from map first (most reliable)
    if let flag = flagMap[code] {
      return flag
    }

    // Try to generate from Unicode
    var flag = ""
    for scalar in code.unicodeScalars {
      let asciiValue = scalar.value
      let regionalOffset = asciiValue - 65 + 0x1F1E6
      guard let flagScalar = UnicodeScalar(regionalOffset) else { continue }
      flag.unicodeScalars.append(flagScalar)
    }

    if !flag.isEmpty {
      return flag
    }

    return ""
  }
}

struct Server: Identifiable, Codable, Hashable {
  let id: String
  let name: String
  let regionId: String
  let endpoint: String
  let wgQuickConfig: String
  let load: Int
  let isPremium: Bool
  let publicKey: String

  init(
    id: String = UUID().uuidString, name: String, regionId: String, endpoint: String,
    wgQuickConfig: String = "", load: Int = 0, isPremium: Bool = false, publicKey: String = ""
  ) {
    self.id = id
    self.name = name
    self.regionId = regionId
    self.endpoint = endpoint
    self.wgQuickConfig = wgQuickConfig
    self.load = load
    self.isPremium = isPremium
    self.publicKey = publicKey
  }
}

// MARK: - Device Registration Models

struct DeviceRegisterRequest: Codable, Sendable {
  let deviceId: String
  let deviceName: String?
  let platform: String
  let appVersion: String

  enum CodingKeys: String, CodingKey, Sendable {
    case deviceId = "device_id"
    case deviceName = "device_name"
    case platform
    case appVersion = "app_version"
  }
}

struct DeviceRegisterResponse: Codable, Sendable {
  let deviceUserId: String
  let deviceId: String
  let subscriptionId: String?
  let accessToken: String
  let refreshToken: String
  let subscriptionActive: Bool?
  let subscriptionExpirationDate: String?

  enum CodingKeys: String, CodingKey, Sendable {
    case deviceUserId = "device_user_id"
    case deviceId = "device_id"
    case subscriptionId = "subscription_id"
    case accessToken = "access_token"
    case refreshToken = "refresh_token"
    case subscriptionActive = "subscription_active"
    case subscriptionExpirationDate = "subscription_expiration_date"
  }
}

// MARK: - Device Authentication Models

struct DeviceAuthRequest: Codable, Sendable {
  let deviceId: String

  enum CodingKeys: String, CodingKey, Sendable {
    case deviceId = "device_id"
  }
}

struct DeviceAuthResponse: Codable, Sendable {
  let success: Bool
  let accessToken: String
  let refreshToken: String
  let subscriptionId: String?
  let message: String?

  enum CodingKeys: String, CodingKey, Sendable {
    case success
    case accessToken = "access_token"
    case refreshToken = "refresh_token"
    case subscriptionId = "subscription_id"
    case message
  }
}

// MARK: - Global Settings Models

struct GlobalSettingsResponse: Codable, Sendable {
  let maintenanceMode: Bool
  let minAppVersion: String
  let defaultRegion: String
  let appleReviewMode: Bool

  enum CodingKeys: String, CodingKey, Sendable {
    case maintenanceMode = "maintenance_mode"
    case minAppVersion = "min_app_version"
    case defaultRegion = "default_region"
    case appleReviewMode = "apple_review_mode"
  }
}

// To support existing code (RemoteConfigManager), we can keep GlobalSettings but mapped
struct GlobalSettings: Codable {
  let isMaintenance: Bool
  let minAppVersion: String
  let defaultRegionCode: String
  let reviewMode: Bool
  let privacyPolicyURL: String?
  let supportURL: String?
  let backendURL: String?
  let backendUrls: String?  // Backup backend URLs separated by ;
  let usageRulesURL: String?  // Terms/Usage Rules
  let accountURL: String?  // Account URL
  let siteURL: String?  // Main site URL

  init(
    from response: GlobalSettingsResponse, backendURL: String? = nil, privacy: String? = nil,
    support: String? = nil
  ) {
    self.isMaintenance = response.maintenanceMode
    self.minAppVersion = response.minAppVersion
    self.defaultRegionCode = response.defaultRegion
    self.reviewMode = response.appleReviewMode
    self.backendURL = backendURL
    self.privacyPolicyURL = privacy
    self.supportURL = support
    self.backendUrls = nil
    self.usageRulesURL = nil
    self.accountURL = nil
    self.siteURL = nil
  }

  // Legacy initializer for RemoteConfig
  init(
    isMaintenance: Bool, minAppVersion: String, defaultRegionCode: String, reviewMode: Bool,
    privacyPolicyURL: String?, supportURL: String?, backendURL: String?, backendUrls: String? = nil,
    usageRulesURL: String? = nil, accountURL: String? = nil, siteURL: String? = nil
  ) {
    self.isMaintenance = isMaintenance
    self.minAppVersion = minAppVersion
    self.defaultRegionCode = defaultRegionCode
    self.reviewMode = reviewMode
    self.privacyPolicyURL = privacyPolicyURL
    self.supportURL = supportURL
    self.backendURL = backendURL
    self.backendUrls = backendUrls
    self.usageRulesURL = usageRulesURL
    self.accountURL = accountURL
    self.siteURL = siteURL
  }
}

// MARK: - Device Info Models

struct DeviceInfoResponse: Codable, Sendable {
  let deviceId: String
  let deviceName: String?
  let platform: String
  let isActive: Bool
  let lastSeen: String?
  let createdAt: String
  let subscriptionActive: Bool?
  let subscriptionExpirationDate: String?

  enum CodingKeys: String, CodingKey, Sendable {
    case deviceId = "device_id"
    case deviceName = "device_name"
    case platform
    case isActive = "is_active"
    case lastSeen = "last_seen"
    case createdAt = "created_at"
    case subscriptionActive = "subscription_active"
    case subscriptionExpirationDate = "subscription_expiration_date"
  }
}

// MARK: - WireGuard Config Models

struct WireGuardConfigResponse: Codable, Sendable {
  let config: String
  let serverEndpoint: String?  // Optional - not always in response
  let serverPublicKey: String?  // Optional
  let clientPrivateKey: String?  // Optional
  let clientAddress: String?  // Optional
  let dns: [String]?

  enum CodingKeys: String, CodingKey, Sendable {
    case config
    case serverEndpoint = "server_endpoint"
    case serverPublicKey = "server_public_key"
    case clientPrivateKey = "client_private_key"
    case clientAddress = "client_address"
    case dns
  }
}

// MARK: - Key Rotation Models

struct KeyRotationResponse: Codable, Sendable {
  let success: Bool
  let newConfig: String
  let clientPrivateKey: String
  let clientAddress: String

  enum CodingKeys: String, CodingKey, Sendable {
    case success
    case newConfig = "new_config"
    case clientPrivateKey = "client_private_key"
    case clientAddress = "client_address"
  }
}

// MARK: - Region Models

struct RegionResponse: Codable, Sendable {
  let regionCode: String
  let available: Bool
  let flagUrl: String?
  let translations: [String: String]
  let trafficLimited: Bool

  enum CodingKeys: String, CodingKey, Sendable {
    case regionCode = "region_code"
    case available
    case flagUrl = "flag_url"
    case translations
    case trafficLimited = "traffic_limited"
  }
}

// MARK: - Server Models

/// Response from /api/v1/app/client/{region} endpoint
struct ServerConfigResponse: Codable, Sendable {
  let id: String
  let active: Bool
  let config: String
  let region: String
  let `protocol`: String
}

struct ServerResponse: Codable, Sendable {
  let id: String?
  let endpoint: String
  let port: Int
  let publicKey: String
  let `protocol`: String?
  let region: String?
  let active: Bool?
  let config: String?
  let regionCode: String?
  let load: Int?

  init(
    id: String? = nil, endpoint: String, port: Int, publicKey: String, protocol: String? = nil,
    region: String? = nil, active: Bool? = nil, config: String? = nil, regionCode: String? = nil,
    load: Int? = nil
  ) {
    self.id = id
    self.endpoint = endpoint
    self.port = port
    self.publicKey = publicKey
    self.protocol = `protocol`
    self.region = region
    self.active = active
    self.config = config
    self.regionCode = regionCode
    self.load = load
  }

  enum CodingKeys: String, CodingKey, Sendable {
    case id
    case endpoint
    case port
    case publicKey = "public_key"
    case `protocol`
    case region
    case active
    case config
    case regionCode = "region_code"
    case load
  }
}

// MARK: - Heartbeat Models

struct HeartbeatRequest: Codable, Sendable {
  let status: String
  let bytesReceived: Int64?
  let bytesSent: Int64?

  enum CodingKeys: String, CodingKey, Sendable {
    case status
    case bytesReceived = "bytes_received"
    case bytesSent = "bytes_sent"
  }
}

struct HeartbeatResponse: Codable, Sendable {
  let success: Bool
  let subscriptionActive: Bool
  let message: String?

  enum CodingKeys: String, CodingKey, Sendable {
    case success
    case subscriptionActive = "subscription_active"
    case message
  }
}

// MARK: - Token Refresh Models

struct TokenRefreshRequest: Codable, Sendable {
  let refreshToken: String

  enum CodingKeys: String, CodingKey, Sendable {
    case refreshToken = "refresh_token"
  }
}

struct TokenRefreshResponse: Codable, Sendable {
  let accessToken: String
  let refreshToken: String

  enum CodingKeys: String, CodingKey, Sendable {
    case accessToken = "access_token"
    case refreshToken = "refresh_token"
  }
}

// MARK: - Legacy Models Support (Deprecated)
// Keeping these temporarily if needed by other files until full refactor

struct SubscriptionInfo: Codable {
  let id: String
  let name: String
  let activeUntil: String
  let devicesCount: Int
  let maxDevices: Int?
  let canAddDevices: Bool
  let role: String
  let isActiveFromServer: Bool

  enum CodingKeys: String, CodingKey {
    case id
    case name
    case activeUntil = "active_until"
    case devicesCount = "devices_count"
    case maxDevices = "max_devices"
    case canAddDevices = "can_add_devices"
    case role
    case isActiveFromServer = "is_active"
  }

  var isActive: Bool {
    // Приоритетно использовать значение от сервера
    return isActiveFromServer
  }

  var formattedExpirationDate: String {
    // Create custom formatter to handle microseconds
    let inputFormatter = DateFormatter()
    inputFormatter.dateFormat = "yyyy-MM-dd'T'HH:mm:ss.SSSSSS'Z'"
    inputFormatter.timeZone = TimeZone(abbreviation: "UTC")

    let outputFormatter = DateFormatter()
    outputFormatter.dateStyle = .medium
    outputFormatter.timeStyle = .none

    // Try to parse active_until with microseconds
    if let expirationDate = inputFormatter.date(from: activeUntil) {
      return outputFormatter.string(from: expirationDate)
    }

    // Fallback: standard ISO8601
    if let expirationDate = ISO8601DateFormatter().date(from: activeUntil) {
      return outputFormatter.string(from: expirationDate)
    }

    // If failed, use devices_count as timestamp
    let expirationDate = Date(timeIntervalSince1970: TimeInterval(devicesCount))
    return outputFormatter.string(from: expirationDate)
  }
}

struct ServerConfig: Codable {
  let id: String
  let active: Bool
  let config: String
}

// MARK: - Options Models

/// Value type that can be either string or localized text object
enum OptionValue: Codable, Equatable {
  case string(String)
  case localizedText(LocalizedText)

  struct LocalizedText: Codable, Equatable {
    let en: String
    let ru: String
  }

  init(from decoder: Decoder) throws {
    let container = try decoder.singleValueContainer()

    // Try to decode as string first
    if let stringValue = try? container.decode(String.self) {
      self = .string(stringValue)
      return
    }

    // Try to decode as localized text object
    if let localizedValue = try? container.decode(LocalizedText.self) {
      self = .localizedText(localizedValue)
      return
    }

    // Try to decode as bool (before int — JSON bool is a subtype of number)
    if let boolValue = try? container.decode(Bool.self) {
      self = .string(boolValue ? "true" : "false")
      return
    }

    // Try to decode as integer
    if let intValue = try? container.decode(Int.self) {
      self = .string(String(intValue))
      return
    }

    // Try to decode as double
    if let doubleValue = try? container.decode(Double.self) {
      self = .string(String(doubleValue))
      return
    }

    throw DecodingError.dataCorrupted(
      DecodingError.Context(
        codingPath: decoder.codingPath,
        debugDescription: "Value must be either string, localized text object, or number"
      )
    )
  }

  func encode(to encoder: Encoder) throws {
    var container = encoder.singleValueContainer()
    switch self {
    case .string(let value):
      try container.encode(value)
    case .localizedText(let value):
      try container.encode(value)
    }
  }

  /// Returns string value, using current language for localized text
  var stringValue: String {
    switch self {
    case .string(let value):
      return value
    case .localizedText(let localizedText):
      let currentLanguage = LanguageManager.shared.currentLanguage
      return currentLanguage == "ru" ? localizedText.ru : localizedText.en
    }
  }

  /// Returns boolean value if the string can be converted to Bool
  var boolValue: Bool {
    return stringValue.lowercased() == "true"
  }
}

/// Individual option from the options API
struct AppOption: Codable, Identifiable, Sendable, Equatable {
  let name: String
  let value: OptionValue

  var id: String { name }
}

/// Response from /api/v1/options endpoint
typealias OptionsResponse = [AppOption]

// MARK: - OTP Models

/// Response from /api/v1/app/otp endpoint
struct OTPResponse: Codable {
  let authCode: String
  let expiresAt: String

  enum CodingKeys: String, CodingKey {
    case authCode = "auth_code"
    case expiresAt = "expires_at"
  }
}

// MARK: - Support Ticket Models

/// Support ticket
struct SupportTicket: Codable, Identifiable, Sendable {
  let id: String
  let subject: String
  let status: TicketStatus
  let createdAt: String
  let updatedAt: String
  let messagesCount: Int?
  let lastMessage: TicketMessage?

  // Computed property for backward compatibility
  var message: String {
    return lastMessage?.content ?? ""
  }

  enum CodingKeys: String, CodingKey {
    case id
    case subject
    case status
    case createdAt = "created_at"
    case updatedAt = "updated_at"
    case messagesCount = "messages_count"
    case lastMessage = "last_message"
  }

  var unreadCount: Int? {
    // Можно вычислить из количества сообщений если нужно
    return nil
  }

  var lastMessageAt: String? {
    return lastMessage?.createdAt
  }

  /// Проверяет, есть ли новое сообщение от поддержки
  var hasNewSupportMessage: Bool {
    guard let lastMessage = lastMessage else { return false }
    // Показываем индикатор только если:
    // 1. Последнее сообщение от поддержки
    // 2. Тикет не закрыт (в закрытых тикетах не показываем новые сообщения)
    // 3. Сообщение не было прочитано
    guard lastMessage.isFromSupport && status != .closed else { return false }

    // Проверяем через UnreadMessagesManager, было ли сообщение прочитано
    let manager = UnreadMessagesManager.shared
    let lastReadDate = manager.getLastReadTimestamp(for: id)
    let messageDate = lastMessage.timestamp

    return messageDate > lastReadDate
  }

  enum TicketStatus: String, Codable, Sendable {
    case open
    case inProgress = "in_progress"
    case pending
    case closed

    var displayName: String {
      switch self {
      case .open:
        return "Открыт"
      case .inProgress:
        return "В обработке"
      case .pending:
        return "Ожидание"
      case .closed:
        return "Закрыт"
      }
    }

    var displayNameEN: String {
      switch self {
      case .open:
        return "Open"
      case .inProgress:
        return "In Progress"
      case .pending:
        return "Pending"
      case .closed:
        return "Closed"
      }
    }

    var localizedName: String {
      let currentLanguage = LanguageManager.shared.currentLanguage
      return currentLanguage == "ru" ? displayName : displayNameEN
    }
  }

  var formattedCreatedDate: String {
    let formatter = ISO8601DateFormatter()
    formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]

    if let date = formatter.date(from: createdAt) {
      let displayFormatter = DateFormatter()
      displayFormatter.dateStyle = .medium
      displayFormatter.timeStyle = .short
      return displayFormatter.string(from: date)
    }

    // Fallback for simpler format
    let simpleDateFormatter = DateFormatter()
    simpleDateFormatter.dateFormat = "yyyy-MM-dd HH:mm:ss"
    if let date = simpleDateFormatter.date(from: createdAt) {
      let displayFormatter = DateFormatter()
      displayFormatter.dateStyle = .medium
      displayFormatter.timeStyle = .short
      return displayFormatter.string(from: date)
    }

    return createdAt
  }
}

/// Support ticket message
struct TicketMessage: Codable, Identifiable, Sendable, Equatable, Hashable {
  let id: String
  let senderType: String
  let senderId: String
  let messageType: String
  let content: String
  let metadata: String?
  let replyToMessageId: String?
  let mediaUrl: String?
  let createdAt: String

  enum CodingKeys: String, CodingKey {
    case id
    case senderType = "sender_type"
    case senderId = "sender_id"
    case messageType = "message_type"
    case content
    case metadata
    case replyToMessageId = "reply_to_message_id"
    case mediaUrl = "media_url"
    case createdAt = "created_at"
  }

  // Computed properties for backward compatibility
  var message: String { content }
  var isFromSupport: Bool { senderType == "support" || senderType == "agent" }

  var timestamp: Date {
    let formatter = ISO8601DateFormatter()
    formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
    return formatter.date(from: createdAt) ?? Date.distantPast
  }

  var attachments: [MessageAttachment]? {
    guard let mediaUrl = mediaUrl, !mediaUrl.isEmpty else { return nil }
    // Extract filename from URL
    let filename = URL(string: mediaUrl)?.lastPathComponent ?? "attachment"
    // Определяем тип файла по messageType или расширению
    let contentType: String
    if messageType == "image" || messageType == "media" {
      contentType = "image/jpeg"  // По умолчанию
    } else {
      contentType = "application/octet-stream"
    }
    return [
      MessageAttachment(
        id: id, filename: filename, contentType: contentType, size: nil, url: mediaUrl)
    ]
  }

  var formattedDate: String {
    let formatter = ISO8601DateFormatter()
    formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]

    if let date = formatter.date(from: createdAt) {
      let displayFormatter = DateFormatter()
      displayFormatter.timeStyle = .short
      displayFormatter.dateStyle = .none

      let calendar = Calendar.current
      if calendar.isDateInToday(date) {
        return displayFormatter.string(from: date)
      } else if calendar.isDateInYesterday(date) {
        return "Вчера"
      } else {
        displayFormatter.dateStyle = .short
        return displayFormatter.string(from: date)
      }
    }

    return createdAt
  }
}

/// Message attachment
struct MessageAttachment: Codable, Identifiable, Sendable {
  let id: String
  let filename: String
  let contentType: String?
  let size: Int?
  let url: String?

  enum CodingKeys: String, CodingKey {
    case id
    case filename
    case contentType = "content_type"
    case size
    case url
  }

  init(id: String, filename: String, contentType: String?, size: Int?, url: String? = nil) {
    self.id = id
    self.filename = filename
    self.contentType = contentType
    self.size = size
    self.url = url
  }

  var isImage: Bool {
    guard let contentType = contentType else {
      // Проверяем по расширению файла
      let ext = (filename as NSString).pathExtension.lowercased()
      return ["jpg", "jpeg", "png", "gif", "webp"].contains(ext)
    }
    return contentType.hasPrefix("image/")
  }
}

/// Request to create a ticket
struct CreateTicketRequest: Codable {
  let subject: String
  let message: String
  let messageType: String
  let metadata: [String: String]

  init(subject: String, message: String) {
    self.subject = subject
    self.message = message
    self.messageType = "text"
    self.metadata = [:]
  }

  enum CodingKeys: String, CodingKey {
    case subject
    case message
    case messageType = "message_type"
    case metadata
  }
}

/// Response after creating a ticket (returns full ticket object)
typealias CreateTicketResponse = SupportTicket

/// Request to send a message
struct SendMessageRequest: Codable {
  let content: String
  let messageType: String

  enum CodingKeys: String, CodingKey {
    case content
    case messageType = "message_type"
  }

  init(content: String, messageType: String = "text") {
    self.content = content
    self.messageType = messageType
  }
}

/// Response after sending a message
struct SendMessageResponse: Codable, Sendable {
  let id: String
  let senderType: String
  let senderId: String
  let messageType: String
  let content: String
  let createdAt: String

  enum CodingKeys: String, CodingKey {
    case id
    case senderType = "sender_type"
    case senderId = "sender_id"
    case messageType = "message_type"
    case content
    case createdAt = "created_at"
  }
}

/// Response for ticket list
typealias TicketsListResponse = [SupportTicket]

/// Response for ticket messages (API returns array directly)
typealias TicketMessagesResponse = [TicketMessage]

/// Response after closing a ticket (returns updated ticket)
typealias CloseTicketResponse = SupportTicket

// MARK: - Traffic Stats Models

struct TrafficStats: Codable {
  let regionCode: String
  let host: String
  let rxBytes: Int64
  let txBytes: Int64
  let totalBytes: Int64
  let limit: Int64

  enum CodingKeys: String, CodingKey {
    case regionCode = "region_code"
    case host
    case rxBytes = "rx_bytes"
    case txBytes = "tx_bytes"
    case totalBytes = "total_bytes"
    case limit
  }

  /// Returns usage percentage (0.0 - 1.0)
  var usagePercentage: Double {
    guard limit > 0 else { return 0.0 }
    return Double(totalBytes) / Double(limit)
  }

  /// Returns remaining bytes
  var remainingBytes: Int64 {
    return max(0, limit - totalBytes)
  }

  /// Checks if limit is exceeded
  var isLimitExceeded: Bool {
    return totalBytes >= limit
  }
}

// MARK: - Invitation & Device Sharing Models

/// A device that is linked to the subscription
struct SubscriptionDevice: Codable, Identifiable {
  let id: String  // record UUID ("id")
  let deviceId: String  // hardware UUID ("device_id")
  let deviceName: String  // "name"
  let platform: String  // "platform"

  enum CodingKeys: String, CodingKey {
    case id
    case deviceId = "device_id"
    case deviceName = "name"
    case platform
  }

  // Not returned by server — computed defaults
  var isActive: Bool { true }
  var subscriptionActiveUntil: String? { nil }

  var platformIcon: String {
    switch platform.lowercased() {
    case "ios", "iphone": return "iphone"
    case "macos", "mac": return "laptopcomputer"
    case "android": return "phone"
    case "tvos", "appletv", "tv": return "tv"
    case "ipad", "ipados": return "ipad"
    default: return "desktopcomputer"
    }
  }

  var formattedExpiryDate: String {
    guard let dateStr = subscriptionActiveUntil, !dateStr.isEmpty else { return "" }
    let iso = ISO8601DateFormatter()
    iso.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
    if let date = iso.date(from: dateStr) {
      let fmt = DateFormatter()
      fmt.dateFormat = "dd.MM.yyyy"
      return fmt.string(from: date)
    }
    iso.formatOptions = [.withInternetDateTime]
    if let date = iso.date(from: dateStr) {
      let fmt = DateFormatter()
      fmt.dateFormat = "dd.MM.yyyy"
      return fmt.string(from: date)
    }
    if dateStr.count >= 10 {
      let parts = dateStr.prefix(10).split(separator: "-")
      if parts.count == 3 { return "\(parts[2]).\(parts[1]).\(parts[0])" }
    }
    return dateStr
  }
}

/// Response when generating an invitation code
struct InvitationCodeResponse: Codable {
  let code: String
  let expiresAt: String?

  enum CodingKeys: String, CodingKey {
    case code
    case expiresAt = "expires_at"
  }

  /// Flexible init — tries multiple possible field names the server might use
  init?(from data: Data) {
    guard let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
      return nil
    }
    // Try every plausible key the backend might return
    let codeValue =
      json["code"] as? String
      ?? json["invitation_code"] as? String
      ?? json["invitationCode"] as? String
      ?? json["invite_code"] as? String
      ?? json["token"] as? String
    guard let c = codeValue, !c.isEmpty else { return nil }
    self.code = c
    self.expiresAt =
      json["expires_at"] as? String
      ?? json["expiresAt"] as? String
  }

  init(code: String, expiresAt: String? = nil) {
    self.code = code
    self.expiresAt = expiresAt
  }
}

/// Generic response for invitation actions (accept / leave)
struct InvitationActionResponse: Codable {
  let success: Bool?
  let message: String?
  let detail: String?
}
