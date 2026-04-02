import Foundation

/// String localization extension with static and dynamic language switching support
extension String {

  private static let bundleCacheQueue = DispatchQueue(
    label: "com.vesaruspro.bundleCache", attributes: .concurrent)
  private static var cachedBundles: [String: Bundle] = [:]

  private static func getBundle(for languageCode: String) -> Bundle? {
    return bundleCacheQueue.sync {
      if let cachedBundle = cachedBundles[languageCode] {
        return cachedBundle
      }

      guard let path = Bundle.main.path(forResource: languageCode, ofType: "lproj") else {
        return nil
      }

      guard let bundle = Bundle(path: path) else {
        return nil
      }

      bundleCacheQueue.async(flags: .barrier) {
        cachedBundles[languageCode] = bundle
      }

      return bundle
    }
  }

  var localized: String {
    return NSLocalizedString(self, comment: "")
  }

  func localized(_ arguments: CVarArg...) -> String {
    guard !arguments.isEmpty else { return localized }
    let localizedString = NSLocalizedString(self, comment: "")
    return String(format: localizedString, arguments: arguments)
  }

  var localizedDynamic: String {
    let languageCode = LanguageManager.shared.currentLanguage

    guard let bundle = Self.getBundle(for: languageCode) else {
      return localized
    }

    let localizedString = NSLocalizedString(self, bundle: bundle, comment: "")

    return localizedString
  }

  func localizedDynamic(_ arguments: CVarArg...) -> String {
    guard !arguments.isEmpty else { return localizedDynamic }

    let languageCode = LanguageManager.shared.currentLanguage

    guard let bundle = Self.getBundle(for: languageCode) else {
      return localized(arguments)
    }

    let localizedString = NSLocalizedString(self, bundle: bundle, comment: "")
    return String(format: localizedString, arguments: arguments)
  }
}
