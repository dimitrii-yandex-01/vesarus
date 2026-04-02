import Combine
import Network
import SwiftUI

struct NetworkTrafficView: View {
  @StateObject private var monitor = NetworkTrafficMonitor()

  var body: some View {
    HStack(spacing: 0) {
      VStack(spacing: 8) {
        Image("upload")
          .resizable()
          .frame(width: 25, height: 25)
          .foregroundColor(.white.opacity(0.6))
        Text("upload".localizedDynamic)
          .font(.montserrat(size: 12))
          .foregroundColor(.white.opacity(0.6))
        Text(monitor.uploadSpeed)
          .font(.montserrat(size: 14, weight: .bold))
          .foregroundColor(.white)
          .monospacedDigit()
      }
      .frame(maxWidth: .infinity)

      Rectangle()
        .fill(Color.white.opacity(0.2))
        .frame(width: 1, height: 50)

      VStack(spacing: 8) {
        Image("download")
          .resizable()
          .frame(width: 25, height: 25)
          .foregroundColor(.white.opacity(0.6))
        Text("download".localizedDynamic)
          .font(.montserrat(size: 12))
          .foregroundColor(.white.opacity(0.6))
        Text(monitor.downloadSpeed)
          .font(.montserrat(size: 14, weight: .bold))
          .foregroundColor(.white)
          .monospacedDigit()
      }
      .frame(maxWidth: .infinity)
    }
    .onAppear {
      monitor.startMonitoring()
    }
    .onDisappear {
      monitor.stopMonitoring()
    }
  }
}

// MARK: - Network Traffic Monitor

class NetworkTrafficMonitor: ObservableObject {
  @Published var uploadSpeed: String = "0 KB/s"
  @Published var downloadSpeed: String = "0 KB/s"

  private var timer: Timer?
  private var previousUploadBytes: Int64 = 0
  private var previousDownloadBytes: Int64 = 0

  func startMonitoring() {
    updateInitialValues()

    timer = Timer.scheduledTimer(withTimeInterval: 1.0, repeats: true) { [weak self] _ in
      self?.updateTrafficStats()
    }
  }

  func stopMonitoring() {
    timer?.invalidate()
    timer = nil
  }

  private func updateInitialValues() {
    let stats = getNetworkStats()
    previousUploadBytes = stats.upload
    previousDownloadBytes = stats.download
  }

  private func updateTrafficStats() {
    let stats = getNetworkStats()

    let uploadDiff = stats.upload - previousUploadBytes
    let downloadDiff = stats.download - previousDownloadBytes

    previousUploadBytes = stats.upload
    previousDownloadBytes = stats.download

    DispatchQueue.main.async {
      self.uploadSpeed = self.formatBytes(uploadDiff)
      self.downloadSpeed = self.formatBytes(downloadDiff)
    }
  }

  private func getNetworkStats() -> (upload: Int64, download: Int64) {
    var upload: Int64 = 0
    var download: Int64 = 0

    var ifaddr: UnsafeMutablePointer<ifaddrs>?
    guard getifaddrs(&ifaddr) == 0 else { return (0, 0) }
    defer { freeifaddrs(ifaddr) }

    var ptr = ifaddr
    while ptr != nil {
      defer { ptr = ptr?.pointee.ifa_next }

      guard let interface = ptr?.pointee else { continue }
      let name = String(cString: interface.ifa_name)

      if name == "lo0" || interface.ifa_addr == nil {
        continue
      }

      if interface.ifa_addr.pointee.sa_family == UInt8(AF_LINK) {
        let data = unsafeBitCast(interface.ifa_data, to: UnsafeMutablePointer<if_data>.self)

        upload += Int64(data.pointee.ifi_obytes)
        download += Int64(data.pointee.ifi_ibytes)
      }
    }

    return (upload, download)
  }

  private func formatBytes(_ bytes: Int64) -> String {
    let absBytes = abs(bytes)

    if absBytes < 1024 {
      return "\(absBytes) B/s"
    } else if absBytes < 1024 * 1024 {
      let kb = Double(absBytes) / 1024.0
      return String(format: "%.1f KB/s", kb)
    } else if absBytes < 1024 * 1024 * 1024 {
      let mb = Double(absBytes) / (1024.0 * 1024.0)
      return String(format: "%.2f MB/s", mb)
    } else {
      let gb = Double(absBytes) / (1024.0 * 1024.0 * 1024.0)
      return String(format: "%.2f GB/s", gb)
    }
  }
}

#Preview {
  ZStack {
    Color.black
    NetworkTrafficView()
  }
}
