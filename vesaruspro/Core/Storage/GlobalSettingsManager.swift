import Combine
import Foundation

class GlobalSettingsManager: ObservableObject {
  static let shared = GlobalSettingsManager()

  @Published var maintenanceMode: Bool = false
  @Published var minAppVersion: String = "1.0.0"
  @Published var defaultRegion: String = "nl"
  @Published var appleReviewMode: Bool = false
  @Published var supportUrl: String?
  @Published var privacyPolicyUrl: String?

  private init() {}

  func update(with settings: GlobalSettingsResponse) {
    self.maintenanceMode = settings.maintenanceMode
    self.minAppVersion = settings.minAppVersion
    self.defaultRegion = settings.defaultRegion
    self.appleReviewMode = settings.appleReviewMode
  }

  func updateUrls(support: String?, privacy: String?) {
    if let support = support {
      self.supportUrl = support
    }
    if let privacy = privacy {
      self.privacyPolicyUrl = privacy
    }
  }
}
