import Combine
import Foundation
import SwiftUI

/// Manager for application language control
class LanguageManager: ObservableObject {
  static let shared = LanguageManager()

  @Published var currentLanguage: String {
    didSet {
      UserDefaults.standard.set(currentLanguage, forKey: "app_language")
      // Notify about language change
      NotificationCenter.default.post(name: .languageDidChange, object: nil)
    }
  }

  /// Available languages
  let availableLanguages: [(code: String, name: String, flag: String)] = [
    ("en", "English", "🇬🇧"),
    ("ru", "Русский", "🇷🇺"),
  ]

  private init() {
    // Load saved language or use system default
    if let savedLanguage = UserDefaults.standard.string(forKey: "app_language") {
      self.currentLanguage = savedLanguage
    } else {
      // Detect system language
      let systemLanguage = Locale.current.language.languageCode?.identifier ?? "en"
      self.currentLanguage = systemLanguage.starts(with: "ru") ? "ru" : "en"
    }
  }

  /// Sets application language
  func setLanguage(_ code: String) {
    currentLanguage = code
  }

  /// Returns current language name
  func getCurrentLanguageName() -> String {
    return availableLanguages.first(where: { $0.code == currentLanguage })?.name ?? "English"
  }

  /// Returns current language flag
  func getCurrentLanguageFlag() -> String {
    return availableLanguages.first(where: { $0.code == currentLanguage })?.flag ?? "🇬🇧"
  }
}

// Extension for notifications
extension Notification.Name {
  static let languageDidChange = Notification.Name("languageDidChange")
}
