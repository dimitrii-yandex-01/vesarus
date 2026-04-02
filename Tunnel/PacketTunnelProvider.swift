import Foundation
import NetworkExtension
import WireGuardKit
import WireGuardKitC
import WireGuardKitGo
import os

class PacketTunnelProvider: NEPacketTunnelProvider {

  private static let logger = Logger(
    subsystem: "com.veilnet.vezaruspro.network-extension", category: "PacketTunnel")

  private lazy var adapter: WireGuardAdapter = {
    return WireGuardAdapter(with: self) { logLevel, message in
      Self.logger.log(level: .default, "\(message, privacy: .public)")
    }
  }()

  override func startTunnel(
    options: [String: NSObject]?, completionHandler: @escaping (Error?) -> Void
  ) {
    let activationAttemptId = options?["activationAttemptId"] as? String
    let errorNotifier = ErrorNotifier(activationAttemptId: activationAttemptId)

    Self.logger.log(level: .default, " PacketTunnelProvider.startTunnel() CALLED ")
    Self.logger.log(
      level: .default,
      " Starting tunnel from the \(activationAttemptId == nil ? "OS directly" : "app", privacy: .public)"
    )
    NSLog(" PacketTunnelProvider.startTunnel() CALLED - Check Console.app for logs ")
    NSLog("VesarusPro: Tunnel start attempt from \(activationAttemptId == nil ? "system" : "app")")

    guard let tunnelProviderProtocol = self.protocolConfiguration as? NETunnelProviderProtocol
    else {
      Self.logger.error(" ERROR: Protocol configuration is not NETunnelProviderProtocol")
      NSLog("VesarusPro: ERROR - Invalid protocol configuration")
      errorNotifier.notify(PacketTunnelProviderError.savedProtocolConfigurationIsInvalid)
      completionHandler(PacketTunnelProviderError.savedProtocolConfigurationIsInvalid)
      return
    }

    Self.logger.log(
      level: .default,
      " Provider Bundle ID: \(tunnelProviderProtocol.providerBundleIdentifier ?? "none", privacy: .public)"
    )
    Self.logger.log(
      level: .default,
      " Server Address: \(tunnelProviderProtocol.serverAddress ?? "none", privacy: .public)")

    guard let tunnelConfiguration = tunnelProviderProtocol.asTunnelConfiguration() else {
      Self.logger.error(" ERROR: Could not parse tunnel configuration")
      NSLog("VesarusPro: ERROR - Failed to parse tunnel configuration")
      errorNotifier.notify(PacketTunnelProviderError.savedProtocolConfigurationIsInvalid)
      completionHandler(PacketTunnelProviderError.savedProtocolConfigurationIsInvalid)
      return
    }

    Self.logger.log(level: .default, " Tunnel configuration loaded successfully")
    NSLog("VesarusPro: Tunnel configuration loaded successfully")
    Self.logger.log(
      level: .default,
      " Interface: \(tunnelConfiguration.interface.addresses.count) addresses, \(tunnelConfiguration.interface.dns.count) DNS servers"
    )
    Self.logger.log(level: .default, " Peers: \(tunnelConfiguration.peers.count)")

    if let firstPeer = tunnelConfiguration.peers.first {
      Self.logger.log(
        level: .default,
        " Peer endpoint: \(firstPeer.endpoint?.stringRepresentation ?? "none", privacy: .public)")
      Self.logger.log(
        level: .default,
        " AllowedIPs: \(firstPeer.allowedIPs.map { $0.stringRepresentation }.joined(separator: ", "), privacy: .public)"
      )
    }

    // Start the tunnel
    Self.logger.log(level: .default, " Calling adapter.start()...")
    adapter.start(tunnelConfiguration: tunnelConfiguration) { adapterError in
      guard let adapterError = adapterError else {
        let interfaceName = self.adapter.interfaceName ?? "unknown"

        Self.logger.log(level: .default, " Tunnel interface is \(interfaceName, privacy: .public)")

        completionHandler(nil)
        return
      }

      switch adapterError {
      case .cannotLocateTunnelFileDescriptor:
        Self.logger.error(" Starting tunnel failed: could not determine file descriptor")
        errorNotifier.notify(PacketTunnelProviderError.couldNotDetermineFileDescriptor)
        completionHandler(PacketTunnelProviderError.couldNotDetermineFileDescriptor)

      case .dnsResolution(let dnsErrors):
        let hostnamesWithDnsResolutionFailure = dnsErrors.map { $0.address }
          .joined(separator: ", ")
        Self.logger.error(
          " DNS resolution failed for the following hostnames: \(hostnamesWithDnsResolutionFailure, privacy: .public)"
        )
        errorNotifier.notify(PacketTunnelProviderError.dnsResolutionFailure)
        completionHandler(PacketTunnelProviderError.dnsResolutionFailure)

      case .setNetworkSettings(let error):
        Self.logger.error(
          " Starting tunnel failed with setTunnelNetworkSettings returning \(error.localizedDescription, privacy: .public)"
        )
        errorNotifier.notify(PacketTunnelProviderError.couldNotSetNetworkSettings)
        completionHandler(PacketTunnelProviderError.couldNotSetNetworkSettings)

      case .startWireGuardBackend(let errorCode):
        Self.logger.error(" Starting tunnel failed with wgTurnOn returning \(errorCode)")
        errorNotifier.notify(PacketTunnelProviderError.couldNotStartBackend)
        completionHandler(PacketTunnelProviderError.couldNotStartBackend)

      case .invalidState:
        // Must never happen
        fatalError()
      }
    }
  }

  override func stopTunnel(
    with reason: NEProviderStopReason, completionHandler: @escaping () -> Void
  ) {
    NSLog("VesarusPro: Stopping tunnel with reason: \(reason.rawValue)")

    adapter.stop { error in
      ErrorNotifier.removeLastErrorFile()

      if let error = error {
        NSLog("VesarusPro: Failed to stop WireGuard adapter: \(error.localizedDescription)")
      } else {
        NSLog("VesarusPro: Tunnel stopped successfully")
      }

      completionHandler()

      #if os(macOS)
        // ОСТОРОЖНО: exit(0) может вызывать проблемы в TestFlight
        // Используем более мягкий подход для завершения
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) {
          // Только если это действительно необходимо для macOS
          if reason != .userInitiated {
            exit(0)
          }
        }
      #endif
    }
  }

  override func handleAppMessage(_ messageData: Data, completionHandler: ((Data?) -> Void)? = nil) {
    guard let completionHandler = completionHandler else { return }

    if messageData.count == 1 && messageData[0] == 0 {
      adapter.getRuntimeConfiguration { settings in
        var data: Data?
        if let settings = settings {
          data = settings.data(using: .utf8)!
        }
        completionHandler(data)
      }
    } else {
      completionHandler(nil)
    }
  }
}

extension WireGuardLogLevel {
  var osLogLevel: OSLogType {
    switch self {
    case .verbose:
      return .debug
    case .error:
      return .error
    }
  }
}
