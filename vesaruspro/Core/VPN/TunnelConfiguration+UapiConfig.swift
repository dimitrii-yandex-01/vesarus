import Foundation
import WireGuardKit

extension TunnelConfiguration {
  convenience init(fromUapiConfig uapiConfig: String, basedOn base: TunnelConfiguration? = nil)
    throws
  {
    var interfaceConfiguration: InterfaceConfiguration?
    var peerConfigurations = [PeerConfiguration]()

    var lines = uapiConfig.split(separator: "\n")
    lines.append("")

    var parserState = UapiParserState.inInterfaceSection
    var attributes = [String: String]()

    for line in lines {
      var key = ""
      var value = ""

      if !line.isEmpty {
        guard let equalsIndex = line.firstIndex(of: "=") else {
          throw UapiConfigParseError.invalidLine(line)
        }
        key = String(line[..<equalsIndex])
        value = String(line[line.index(equalsIndex, offsetBy: 1)...])
      }

      if line.isEmpty || key == "public_key" {
        // Previous section has ended; process the attributes collected so far
        if parserState == .inInterfaceSection {
          let interface = try TunnelConfiguration.collate(interfaceAttributes: attributes)
          guard interfaceConfiguration == nil else { throw UapiConfigParseError.multipleInterfaces }
          interfaceConfiguration = interface
          parserState = .inPeerSection
        } else if parserState == .inPeerSection {
          let peer = try TunnelConfiguration.collate(peerAttributes: attributes)
          peerConfigurations.append(peer)
        }
        attributes.removeAll()
        if line.isEmpty {
          break
        }
      }

      if let presentValue = attributes[key] {
        if key == "allowed_ip" {
          attributes[key] = presentValue + "," + value
        } else {
          throw UapiConfigParseError.multipleEntriesForKey(key)
        }
      } else {
        attributes[key] = value
      }

      let interfaceSectionKeys: Set<String> = ["private_key", "listen_port", "fwmark"]
      let peerSectionKeys: Set<String> = [
        "public_key", "preshared_key", "allowed_ip", "endpoint", "persistent_keepalive_interval",
        "last_handshake_time_sec", "last_handshake_time_nsec", "rx_bytes", "tx_bytes",
        "protocol_version",
      ]

      // We ignore unknown keys or keys that we don't support in the configuration object (like stats)
      // But validation logic from original code checked against these sets.
      // We can keep the sets for validation if we want, or relax it.
      // For now, I'll keep validation but handle the keys I can't store by ignoring them during object creation.

      if parserState == .inInterfaceSection {
        guard interfaceSectionKeys.contains(key) else {
          throw UapiConfigParseError.interfaceHasUnrecognizedKey(key)
        }
      }
      if parserState == .inPeerSection {
        guard peerSectionKeys.contains(key) else {
          throw UapiConfigParseError.peerHasUnrecognizedKey(key)
        }
      }
    }

    let peerPublicKeysArray = peerConfigurations.map { $0.publicKey }
    let peerPublicKeysSet = Set<PublicKey>(peerPublicKeysArray)
    if peerPublicKeysArray.count != peerPublicKeysSet.count {
      throw UapiConfigParseError.multiplePeersWithSamePublicKey
    }

    interfaceConfiguration?.addresses = base?.interface.addresses ?? []
    interfaceConfiguration?.dns = base?.interface.dns ?? []
    interfaceConfiguration?.dnsSearch = base?.interface.dnsSearch ?? []
    interfaceConfiguration?.mtu = base?.interface.mtu

    if let interfaceConfiguration = interfaceConfiguration {
      self.init(name: base?.name, interface: interfaceConfiguration, peers: peerConfigurations)
    } else {
      throw UapiConfigParseError.noInterface
    }
  }

  private static func collate(interfaceAttributes attributes: [String: String]) throws
    -> InterfaceConfiguration
  {
    guard let privateKeyString = attributes["private_key"] else {
      throw UapiConfigParseError.interfaceHasNoPrivateKey
    }
    guard let privateKey = PrivateKey(base64Key: privateKeyString) else {
      throw UapiConfigParseError.interfaceHasInvalidPrivateKey(privateKeyString)
    }
    var interface = InterfaceConfiguration(privateKey: privateKey)
    if let listenPortString = attributes["listen_port"] {
      guard let listenPort = UInt16(listenPortString) else {
        throw UapiConfigParseError.interfaceHasInvalidListenPort(listenPortString)
      }
      interface.listenPort = listenPort
    }
    // fwmark is not supported in standard InterfaceConfiguration
    return interface
  }

  private static func collate(peerAttributes attributes: [String: String]) throws
    -> PeerConfiguration
  {
    guard let publicKeyString = attributes["public_key"] else {
      throw UapiConfigParseError.peerHasNoPublicKey
    }
    guard let publicKey = PublicKey(base64Key: publicKeyString) else {
      throw UapiConfigParseError.peerHasInvalidPublicKey(publicKeyString)
    }
    var peer = PeerConfiguration(publicKey: publicKey)
    if let presharedKeyString = attributes["preshared_key"] {
      guard let presharedKey = PreSharedKey(base64Key: presharedKeyString) else {
        throw UapiConfigParseError.peerHasInvalidPresharedKey(presharedKeyString)
      }
      peer.preSharedKey = presharedKey
    }
    if let allowedIPsString = attributes["allowed_ip"] {
      var allowedIPs = [IPAddressRange]()
      for allowedIPString in allowedIPsString.split(separator: ",") {
        guard let allowedIP = IPAddressRange(from: String(allowedIPString)) else {
          throw UapiConfigParseError.peerHasInvalidAllowedIP(String(allowedIPString))
        }
        allowedIPs.append(allowedIP)
      }
      peer.allowedIPs = allowedIPs
    }
    if let endpointString = attributes["endpoint"] {
      guard let endpoint = Endpoint(from: endpointString) else {
        throw UapiConfigParseError.peerHasInvalidEndpoint(endpointString)
      }
      peer.endpoint = endpoint
    }
    if let persistentKeepaliveString = attributes["persistent_keepalive_interval"] {
      guard let persistentKeepalive = UInt16(persistentKeepaliveString) else {
        throw UapiConfigParseError.peerHasInvalidPersistentKeepalive(persistentKeepaliveString)
      }
      peer.persistentKeepAlive = persistentKeepalive
    }

    // rx_bytes, tx_bytes, last_handshake_time are stats, not configuration.
    // We parse them to validate input but don't store them in PeerConfiguration.

    if let rxBytesString = attributes["rx_bytes"] {
      guard UInt64(rxBytesString) != nil else {
        throw UapiConfigParseError.peerHasInvalidTransferBytes(rxBytesString)
      }
    }
    if let txBytesString = attributes["tx_bytes"] {
      guard UInt64(txBytesString) != nil else {
        throw UapiConfigParseError.peerHasInvalidTransferBytes(txBytesString)
      }
    }
    if let lastHandshakeTimeSecString = attributes["last_handshake_time_sec"],
      let lastHandshakeTimeNsecString = attributes["last_handshake_time_nsec"]
    {
      guard UInt64(lastHandshakeTimeSecString) != nil,
        UInt64(lastHandshakeTimeNsecString) != nil
      else {
        throw UapiConfigParseError.peerHasInvalidLastHandshakeTime(
          lastHandshakeTimeSecString, lastHandshakeTimeNsecString)
      }
    }

    return peer
  }

  private enum UapiParserState {
    case inInterfaceSection
    case inPeerSection
  }
}

enum UapiConfigParseError: Error {
  case invalidLine(Substring)
  case noInterface
  case multipleInterfaces
  case multipleEntriesForKey(String)
  case interfaceHasUnrecognizedKey(String)
  case peerHasUnrecognizedKey(String)
  case multiplePeersWithSamePublicKey
  case interfaceHasNoPrivateKey
  case interfaceHasInvalidPrivateKey(String)
  case interfaceHasInvalidListenPort(String)
  case interfaceHasInvalidFwmark(String)
  case peerHasNoPublicKey
  case peerHasInvalidPublicKey(String)
  case peerHasInvalidPresharedKey(String)
  case peerHasInvalidAllowedIP(String)
  case peerHasInvalidEndpoint(String)
  case peerHasInvalidPersistentKeepalive(String)
  case peerHasInvalidTransferBytes(String)
  case peerHasInvalidLastHandshakeTime(String, String)
}
