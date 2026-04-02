import Foundation
import NetworkExtension
import WireGuardKit

protocol TunnelsManagerActivationDelegate: AnyObject {
  func tunnelActivationAttemptFailed(tunnel: TunnelContainer, error: TunnelActivationError)
  func tunnelActivationAttemptSucceeded(tunnel: TunnelContainer)
  func tunnelActivationFailed(tunnel: TunnelContainer, error: TunnelActivationError)
  func tunnelActivationSucceeded(tunnel: TunnelContainer)
}

enum TunnelActivationError: Error {
  case tunnelIsNotInactive
  case failedBecauseOfTooManyErrors(lastSystemError: Error)
  case failedWhileSaving(systemError: Error)
  case failedWhileStarting(systemError: Error)
  case failedWhileLoading(systemError: Error)
  case activationFailed(wasOnDemandEnabled: Bool)
}

class TunnelContainer: NSObject {
  // MARK: - Constants
  private static let maxActivationAttempts: UInt = 8
  private static let activationTimerInterval: TimeInterval = 5.0

  @objc dynamic var name: String
  @objc dynamic var status: TunnelStatus

  @objc dynamic var isActivateOnDemandEnabled: Bool
  @objc dynamic var hasOnDemandRules: Bool

  private let queue = DispatchQueue(
    label: "com.vesaruspro.tunnel.\(UUID().uuidString)", qos: .userInitiated)

  var isAttemptingActivation = false {
    didSet {
      DispatchQueue.main.async { [weak self] in
        guard let self = self else { return }
        if self.isAttemptingActivation {
          self.activationTimer?.invalidate()
          let activationTimer = Timer(timeInterval: Self.activationTimerInterval, repeats: true) {
            [weak self] _ in
            guard let self = self else { return }

            #if DEBUG
              print(
                "Status update notification timeout for tunnel '\(self.name)'. Tunnel status is now '\(self.tunnelProvider.connection.status)'."
              )
            #endif

            switch self.tunnelProvider.connection.status {
            case .connected, .disconnected, .invalid:
              self.activationTimer?.invalidate()
              self.activationTimer = nil
            default:
              break
            }
            self.refreshStatus()
          }
          self.activationTimer = activationTimer
          RunLoop.main.add(activationTimer, forMode: .common)
        }
      }
    }
  }
  var activationAttemptId: String?
  var activationTimer: Timer?
  var deactivationTimer: Timer?
  var onDeactivated: (() -> Void)?

  var tunnelProvider: NETunnelProviderManager {
    didSet {
      isActivateOnDemandEnabled = tunnelProvider.isOnDemandEnabled && tunnelProvider.isEnabled
      hasOnDemandRules = !(tunnelProvider.onDemandRules ?? []).isEmpty
    }
  }

  var tunnelConfiguration: TunnelConfiguration? {
    return tunnelProvider.tunnelConfiguration
  }

  var onDemandOption: ActivateOnDemandOption {
    return ActivateOnDemandOption(from: tunnelProvider)
  }

  #if os(macOS)
    var isTunnelAvailableToUser: Bool {
      return (tunnelProvider.protocolConfiguration as? NETunnelProviderProtocol)?
        .providerConfiguration?["UID"] as? uid_t == getuid()
    }
  #endif

  init(tunnel: NETunnelProviderManager) {
    name = tunnel.localizedDescription ?? "Unnamed"
    let status = TunnelStatus(from: tunnel.connection.status)
    self.status = status
    isActivateOnDemandEnabled = tunnel.isOnDemandEnabled && tunnel.isEnabled
    hasOnDemandRules = !(tunnel.onDemandRules ?? []).isEmpty
    tunnelProvider = tunnel
    super.init()
  }

  deinit {
    activationTimer?.invalidate()
    deactivationTimer?.invalidate()
  }

  func getRuntimeTunnelConfiguration(completionHandler: @escaping ((TunnelConfiguration?) -> Void))
  {
    guard status != .inactive, let session = tunnelProvider.connection as? NETunnelProviderSession
    else {
      completionHandler(tunnelConfiguration)
      return
    }
    guard
      nil
        != (try? session.sendProviderMessage(
          Data([UInt8(0)]),
          responseHandler: {
            guard self.status != .inactive, let data = $0, let base = self.tunnelConfiguration,
              let settings = String(data: data, encoding: .utf8)
            else {
              completionHandler(self.tunnelConfiguration)
              return
            }
            completionHandler(
              (try? TunnelConfiguration(fromUapiConfig: settings, basedOn: base)) ?? base)
          }))
    else {
      completionHandler(tunnelConfiguration)
      return
    }
  }

  func refreshStatus() {
    if (status == .restarting)
      || (status == .waiting && tunnelProvider.connection.status == .disconnected)
    {
      return
    }
    status = TunnelStatus(from: tunnelProvider.connection.status)
  }

  func startActivation(
    recursionCount: UInt = 0, lastError: Error? = nil,
    activationDelegate: TunnelsManagerActivationDelegate?
  ) {
    if recursionCount >= Self.maxActivationAttempts {
      #if DEBUG
        print(
          "startActivation: Failed after \(Self.maxActivationAttempts) attempts. Giving up with \(String(describing: lastError))"
        )
      #endif

      let error =
        lastError
        ?? TunnelActivationError.failedBecauseOfTooManyErrors(
          lastSystemError: NEVPNError(NEVPNError.configurationUnknown))
      activationDelegate?.tunnelActivationAttemptFailed(
        tunnel: self, error: .failedBecauseOfTooManyErrors(lastSystemError: error))
      return
    }

    #if DEBUG
      print("startActivation: Entering (tunnel: \(name))")
    #endif

    status = .activating  // Ensure that no other tunnel can attempt activation until this tunnel is done trying

    guard tunnelProvider.isEnabled else {
      // In case the tunnel had gotten disabled, re-enable and save it,
      // then call this function again.
      #if DEBUG
        print("startActivation: Tunnel is disabled. Re-enabling and saving")
      #endif

      tunnelProvider.isEnabled = true
      tunnelProvider.saveToPreferences { [weak self] error in
        guard let self = self else { return }
        if let error = error {
          #if DEBUG
            print("Error saving tunnel after re-enabling: \(error)")
          #endif
          activationDelegate?.tunnelActivationAttemptFailed(
            tunnel: self, error: .failedWhileSaving(systemError: error))
          return
        }
        #if DEBUG
          print("startActivation: Tunnel saved after re-enabling, invoking startActivation")
        #endif

        self.startActivation(
          recursionCount: recursionCount + 1,
          lastError: NEVPNError(NEVPNError.configurationUnknown),
          activationDelegate: activationDelegate)
      }
      return
    }

    // Start the tunnel
    do {
      #if DEBUG
        print("startActivation: Starting tunnel")
      #endif

      isAttemptingActivation = true
      let activationAttemptId = UUID().uuidString
      self.activationAttemptId = activationAttemptId
      try (tunnelProvider.connection as? NETunnelProviderSession)?.startTunnel(options: [
        "activationAttemptId": activationAttemptId
      ])

      #if DEBUG
        print("startActivation: Success")
      #endif

      activationDelegate?.tunnelActivationAttemptSucceeded(tunnel: self)
    } catch let error {
      isAttemptingActivation = false
      guard let systemError = error as? NEVPNError else {
        #if DEBUG
          print("Failed to activate tunnel: Error: \(error)")
        #endif
        status = .inactive
        activationDelegate?.tunnelActivationAttemptFailed(
          tunnel: self, error: .failedWhileStarting(systemError: error))
        return
      }
      guard
        systemError.code == NEVPNError.configurationInvalid
          || systemError.code == NEVPNError.configurationStale
      else {
        #if DEBUG
          print("Failed to activate tunnel: VPN Error: \(error)")
        #endif
        status = .inactive
        activationDelegate?.tunnelActivationAttemptFailed(
          tunnel: self, error: .failedWhileStarting(systemError: systemError))
        return
      }

      #if DEBUG
        print("startActivation: Will reload tunnel and then try to start it.")
      #endif

      tunnelProvider.loadFromPreferences { [weak self] error in
        guard let self = self else { return }
        if let error = error {
          #if DEBUG
            print("startActivation: Error reloading tunnel: \(error)")
          #endif
          self.status = .inactive
          activationDelegate?.tunnelActivationAttemptFailed(
            tunnel: self, error: .failedWhileLoading(systemError: error))
          return
        }
        #if DEBUG
          print("startActivation: Tunnel reloaded, invoking startActivation")
        #endif

        self.startActivation(
          recursionCount: recursionCount + 1, lastError: systemError,
          activationDelegate: activationDelegate)
      }
    }
  }

  func startDeactivation() {
    #if DEBUG
      print("startDeactivation: Tunnel: \(name)")
    #endif

    (tunnelProvider.connection as? NETunnelProviderSession)?.stopTunnel()
  }
}

extension NETunnelProviderManager {
  private static var cachedConfigKey: UInt8 = 0

  var tunnelConfiguration: TunnelConfiguration? {
    if let cached = objc_getAssociatedObject(self, &NETunnelProviderManager.cachedConfigKey)
      as? TunnelConfiguration
    {
      return cached
    }
    let config = (protocolConfiguration as? NETunnelProviderProtocol)?.asTunnelConfiguration(
      called: localizedDescription)
    if config != nil {
      objc_setAssociatedObject(
        self, &NETunnelProviderManager.cachedConfigKey, config,
        objc_AssociationPolicy.OBJC_ASSOCIATION_RETAIN_NONATOMIC)
    }
    return config
  }

  func setTunnelConfiguration(_ tunnelConfiguration: TunnelConfiguration) {
    protocolConfiguration = NETunnelProviderProtocol(
      tunnelConfiguration: tunnelConfiguration, previouslyFrom: protocolConfiguration)
    localizedDescription = tunnelConfiguration.name
    objc_setAssociatedObject(
      self, &NETunnelProviderManager.cachedConfigKey, tunnelConfiguration,
      objc_AssociationPolicy.OBJC_ASSOCIATION_RETAIN_NONATOMIC)
  }

  func isEquivalentTo(_ tunnel: TunnelContainer) -> Bool {
    return localizedDescription == tunnel.name && tunnelConfiguration == tunnel.tunnelConfiguration
  }
}
