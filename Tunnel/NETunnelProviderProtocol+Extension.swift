// SPDX-License-Identifier: MIT
// Copyright © 2018-2023 WireGuard LLC. All Rights Reserved.

import NetworkExtension
import WireGuardKit

enum PacketTunnelProviderError: String, Error {
  case savedProtocolConfigurationIsInvalid
  case dnsResolutionFailure
  case couldNotStartBackend
  case couldNotDetermineFileDescriptor
  case couldNotSetNetworkSettings
}

extension NETunnelProviderProtocol {
  convenience init?(
    tunnelConfiguration: TunnelConfiguration, previouslyFrom old: NEVPNProtocol? = nil
  ) {
    self.init()

    guard let name = tunnelConfiguration.name else { return nil }
    guard let appId = Bundle.main.bundleIdentifier else { return nil }
    // Assumes the extension bundle ID is appId + suffix
    providerBundleIdentifier = "\(appId).network-extension"

    // Save to Keychain
    passwordReference = Keychain.makeReference(
      containing: tunnelConfiguration.asWgQuickConfig(), called: name,
      previouslyReferencedBy: old?.passwordReference)
    if passwordReference == nil {
      return nil
    }
    #if os(macOS)
      providerConfiguration = ["UID": getuid()]
    #endif

    let endpoints = tunnelConfiguration.peers.compactMap { $0.endpoint }
    if endpoints.count == 1 {
      serverAddress = endpoints[0].stringRepresentation
    } else if endpoints.isEmpty {
      serverAddress = "Unspecified"
    } else {
      serverAddress = "Multiple endpoints"
    }
  }

  func asTunnelConfiguration(called name: String? = nil) -> TunnelConfiguration? {
    // CRITICAL: Check providerConfiguration FIRST (Flutter approach)
    // This preserves ALL AmneziaWG parameters (Jc, Jmin, Jmax, S1, S2, H1-H4)
    if let wgQuickConfig = providerConfiguration?["WgQuickConfig"] as? String {
      NSLog(
        "[NETunnelProviderProtocol]  Loading config from providerConfiguration (length: \(wgQuickConfig.count))"
      )
      NSLog("[NETunnelProviderProtocol]  Config preview: \(String(wgQuickConfig.prefix(200)))...")
      if var config = try? TunnelConfiguration(fromWgQuickConfig: wgQuickConfig, called: name) {
        NSLog("[NETunnelProviderProtocol]  Config parsed successfully")
        // Add localhost to excludeIPs for all peers to allow local connections
        config = addLocalhostToExcludeIPs(config)
        return config
      } else {
        NSLog("[NETunnelProviderProtocol]  Failed to parse config from providerConfiguration")
      }
    } else {
      NSLog("[NETunnelProviderProtocol]  No WgQuickConfig in providerConfiguration")
    }

    // Fallback to Keychain (legacy method, may not preserve all AmneziaWG params)
    if let passwordReference = passwordReference,
      let config = Keychain.openReference(called: passwordReference)
    {
      NSLog("[NETunnelProviderProtocol]  Loading config from Keychain (length: \(config.count))")
      if var tunnelConfig = try? TunnelConfiguration(fromWgQuickConfig: config, called: name) {
        // Add localhost to excludeIPs for all peers to allow local connections
        tunnelConfig = addLocalhostToExcludeIPs(tunnelConfig)
        return tunnelConfig
      }
    }

    NSLog("[NETunnelProviderProtocol]  No configuration found")
    return nil
  }

  private func addLocalhostToExcludeIPs(_ config: TunnelConfiguration) -> TunnelConfiguration {
    var modifiedConfig = config

    // Create localhost range (127.0.0.0/8)
    guard let localhostRange = IPAddressRange(from: "127.0.0.0/8") else {
      return config
    }

    // Add localhost to excludeIPs for all peers
    for i in 0..<modifiedConfig.peers.count {
      if !modifiedConfig.peers[i].excludeIPs.contains(localhostRange) {
        modifiedConfig.peers[i].excludeIPs.append(localhostRange)
      }
    }

    return modifiedConfig
  }

  func destroyConfigurationReference() {
    guard let ref = passwordReference else { return }
    Keychain.deleteReference(called: ref)
  }

  func verifyConfigurationReference() -> Bool {
    guard let ref = passwordReference else { return false }
    return Keychain.verifyReference(called: ref)
  }

  // Migration logic omitted for simplicity unless needed
}
