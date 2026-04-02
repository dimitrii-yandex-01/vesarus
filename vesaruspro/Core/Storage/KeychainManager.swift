import Foundation
import Security

final class KeychainManager: @unchecked Sendable {
  static let shared = KeychainManager()

  private init() {}

  enum KeychainError: Error {
    case itemNotFound
    case duplicateItem
    case unexpectedStatus(OSStatus)
    case invalidData
  }

  // MARK: - Save

  func save(_ data: Data, for key: String) throws {
    let query: [String: Any] = [
      kSecClass as String: kSecClassGenericPassword,
      kSecAttrAccount as String: key,
      kSecValueData as String: data,
      kSecAttrAccessible as String: kSecAttrAccessibleAfterFirstUnlock,
    ]

    let status = SecItemAdd(query as CFDictionary, nil)

    guard status != errSecDuplicateItem else {
      // If item already exists, update it
      try update(data, for: key)
      return
    }

    guard status == errSecSuccess else {
      throw KeychainError.unexpectedStatus(status)
    }
  }

  func save(_ string: String, for key: String) throws {
    guard let data = string.data(using: .utf8) else {
      throw KeychainError.invalidData
    }
    try save(data, for: key)
  }

  // MARK: - Retrieve

  func retrieve(for key: String) throws -> Data {
    let query: [String: Any] = [
      kSecClass as String: kSecClassGenericPassword,
      kSecAttrAccount as String: key,
      kSecReturnData as String: true,
      kSecMatchLimit as String: kSecMatchLimitOne,
    ]

    var result: AnyObject?
    let status = SecItemCopyMatching(query as CFDictionary, &result)

    guard status == errSecSuccess else {
      if status == errSecItemNotFound {
        throw KeychainError.itemNotFound
      }
      throw KeychainError.unexpectedStatus(status)
    }

    guard let data = result as? Data else {
      throw KeychainError.invalidData
    }

    return data
  }

  func retrieveString(for key: String) throws -> String {
    let data = try retrieve(for: key)
    guard let string = String(data: data, encoding: .utf8) else {
      throw KeychainError.invalidData
    }
    return string
  }

  // MARK: - Update

  func update(_ data: Data, for key: String) throws {
    let query: [String: Any] = [
      kSecClass as String: kSecClassGenericPassword,
      kSecAttrAccount as String: key,
    ]

    let attributes: [String: Any] = [
      kSecValueData as String: data
    ]

    let status = SecItemUpdate(query as CFDictionary, attributes as CFDictionary)

    guard status == errSecSuccess else {
      if status == errSecItemNotFound {
        throw KeychainError.itemNotFound
      }
      throw KeychainError.unexpectedStatus(status)
    }
  }

  // MARK: - Delete

  func delete(for key: String) throws {
    let query: [String: Any] = [
      kSecClass as String: kSecClassGenericPassword,
      kSecAttrAccount as String: key,
    ]

    let status = SecItemDelete(query as CFDictionary)

    guard status == errSecSuccess || status == errSecItemNotFound else {
      throw KeychainError.unexpectedStatus(status)
    }
  }
}
