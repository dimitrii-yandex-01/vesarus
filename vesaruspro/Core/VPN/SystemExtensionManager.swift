import Combine
import Foundation
import OSLog
import SystemExtensions

/// Manages activation/deactivation of the VPN Network Extension system extension.
/// On macOS, Network Extensions run as System Extensions and must be explicitly
/// activated via OSSystemExtensionManager — this is what shows the password dialog.
@MainActor
class SystemExtensionManager: NSObject, ObservableObject {
  static let shared = SystemExtensionManager()

  @Published var state: State = .unknown
  @Published var errorMessage: String?

  private let logger = Logger(subsystem: "com.veilnet.vezaruspro", category: "SystemExtension")

  enum State {
    case unknown
    case activating
    case activated
    case failed(String)
  }

  private override init() {
    super.init()
  }

  /// Call this once at app launch (or before the first VPN connect attempt).
  /// If the extension is already active, the delegate simply reports success with no UI shown.
  func activateIfNeeded() {
    guard let bundleID = Bundle.main.bundleIdentifier else { return }
    let extensionID = "\(bundleID).network-extension"

    #if DEBUG
      logger.debug("Requesting system extension activation: \(extensionID)")
    #endif

    state = .activating

    let request = OSSystemExtensionRequest.activationRequest(
      forExtensionWithIdentifier: extensionID,
      queue: .main
    )
    request.delegate = self
    OSSystemExtensionManager.shared.submitRequest(request)
  }

  /// Deactivate the extension (used when uninstalling / resetting).
  func deactivate() {
    guard let bundleID = Bundle.main.bundleIdentifier else { return }
    let extensionID = "\(bundleID).network-extension"

    let request = OSSystemExtensionRequest.deactivationRequest(
      forExtensionWithIdentifier: extensionID,
      queue: .main
    )
    request.delegate = self
    OSSystemExtensionManager.shared.submitRequest(request)
  }
}

// MARK: - OSSystemExtensionRequestDelegate

extension SystemExtensionManager: OSSystemExtensionRequestDelegate {

  nonisolated func request(
    _ request: OSSystemExtensionRequest,
    actionForReplacingExtension existing: OSSystemExtensionProperties,
    withExtension ext: OSSystemExtensionProperties
  ) -> OSSystemExtensionRequest.ReplacementAction {
    // Always replace with the newest version
    return .replace
  }

  nonisolated func requestNeedsUserApproval(_ request: OSSystemExtensionRequest) {
    Task { @MainActor in
      self.logger.info(
        "System extension needs user approval — Privacy & Security will show Allow button")
      self.state = .activating
    }
  }

  nonisolated func request(
    _ request: OSSystemExtensionRequest,
    didFinishWithResult result: OSSystemExtensionRequest.Result
  ) {
    Task { @MainActor in
      switch result {
      case .completed:
        self.logger.info(" System extension activated successfully")
        self.state = .activated
        UserDefaults.standard.set(true, forKey: "vpn_extension_approved")
      case .willCompleteAfterReboot:
        self.logger.info(" System extension will activate after reboot")
        self.state = .activated
      @unknown default:
        self.logger.warning("Unknown result: \(result.rawValue)")
        self.state = .activated
      }
    }
  }

  nonisolated func request(
    _ request: OSSystemExtensionRequest,
    didFailWithError error: Error
  ) {
    Task { @MainActor in
      let msg = error.localizedDescription
      self.logger.error(" System extension failed: \(msg)")
      self.state = .failed(msg)
      self.errorMessage = msg
    }
  }
}
