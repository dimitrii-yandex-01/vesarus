import Foundation
import Network
import SystemConfiguration

#if canImport(Darwin)
  import Darwin
#endif

class NetworkUtility {

  /// Gets local IP address of the device
  static func getLocalIPAddress() -> String? {
    var address: String?

    // Get list of all interfaces
    var ifaddr: UnsafeMutablePointer<ifaddrs>?
    guard getifaddrs(&ifaddr) == 0 else { return nil }
    guard let firstAddr = ifaddr else { return nil }

    defer { freeifaddrs(ifaddr) }

    // Iterate through all interfaces
    for ifptr in sequence(first: firstAddr, next: { $0.pointee.ifa_next }) {
      let interface = ifptr.pointee

      guard interface.ifa_addr != nil else { continue }

      let addrFamily = interface.ifa_addr.pointee.sa_family
      if addrFamily == UInt8(AF_INET) {

        // Get interface name
        let name = String(cString: interface.ifa_name)

        let addrLen = socklen_t(interface.ifa_addr.pointee.sa_len)
        guard addrLen > 0 else { continue }

        var hostname = [CChar](repeating: 0, count: Int(NI_MAXHOST))
        let result = getnameinfo(
          interface.ifa_addr, addrLen,
          &hostname, socklen_t(hostname.count),
          nil, socklen_t(0), NI_NUMERICHOST)

        guard result == 0 else { continue }

        if name == "en0" || name == "en1" || name.hasPrefix("en") {
          address = String(cString: hostname)

          if name == "en0" {
            break
          }
        }
      }
    }

    return address
  }

  /// Gets all IP addresses of all network interfaces
  static func getAllIPAddresses() -> [String: String] {
    var addresses: [String: String] = [:]

    var ifaddr: UnsafeMutablePointer<ifaddrs>?
    guard getifaddrs(&ifaddr) == 0 else { return addresses }
    guard let firstAddr = ifaddr else { return addresses }

    defer { freeifaddrs(ifaddr) }

    for ifptr in sequence(first: firstAddr, next: { $0.pointee.ifa_next }) {
      let interface = ifptr.pointee

      guard interface.ifa_addr != nil else { continue }

      let addrFamily = interface.ifa_addr.pointee.sa_family

      if addrFamily == UInt8(AF_INET) || addrFamily == UInt8(AF_INET6) {
        let name = String(cString: interface.ifa_name)

        let addrLen = socklen_t(interface.ifa_addr.pointee.sa_len)
        guard addrLen > 0 else { continue }

        var hostname = [CChar](repeating: 0, count: Int(NI_MAXHOST))
        let result = getnameinfo(
          interface.ifa_addr, addrLen,
          &hostname, socklen_t(hostname.count),
          nil, socklen_t(0), NI_NUMERICHOST)

        guard result == 0 else { continue }

        let address = String(cString: hostname)

        if !address.isEmpty && address != "127.0.0.1" && address != "::1"
          && !address.hasPrefix("169.254.")
        {
          addresses[name] = address
        }
      }
    }

    return addresses
  }

  static func getWiFiIPAddress() -> String? {
    return getLocalIPAddress()
  }

  /// Checks internet availability
  static func isConnectedToNetwork() -> Bool {
    let monitor = NWPathMonitor()
    let semaphore = DispatchSemaphore(value: 0)
    var isConnected = false

    monitor.pathUpdateHandler = { path in
      isConnected = path.status == .satisfied
      semaphore.signal()
    }

    let queue = DispatchQueue(label: "NetworkMonitor")
    monitor.start(queue: queue)

    // Wait for initial path update with timeout
    _ = semaphore.wait(timeout: .now() + 1.0)
    monitor.cancel()

    return isConnected
  }

  /// Formats IP address for display
  static func formatIPAddress(_ ip: String?) -> String {
    guard let ip = ip else {
      return NSLocalizedString(
        "ip_not_determined", value: "Не определён", comment: "IP address not determined")
    }
    return ip
  }
}
