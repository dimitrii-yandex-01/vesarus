import Combine
import Foundation

/// Manager responsible for handling traffic limits and integrating with VPN status
@MainActor
class TrafficLimitManager: ObservableObject {
  static let shared = TrafficLimitManager()

  @Published var isTrafficLimited: Bool = false
  @Published var currentTrafficStats: TrafficStats?
  @Published var isCheckingTraffic: Bool = false
  @Published var trafficError: String?

  private let trafficStatsService = TrafficStatsService.shared
  private let regionManager = RegionServerManager.shared
  private let vpnManager = VPNManager.shared

  private var cancellables = Set<AnyCancellable>()
  private var trafficCheckTimer: Timer?
  private var currentMonitoredRegion: String?  // Store currently monitored region

  // Configuration
  private let trafficCheckInterval: TimeInterval = 30  // Check every 30 seconds
  private let trafficWarningThreshold: Double = 0.9  // 90% usage warning

  private init() {
    setupTrafficMonitoring()
  }

  deinit {
    trafficCheckTimer?.invalidate()
  }

  // MARK: - Setup

  private func setupTrafficMonitoring() {
    // Timer is started/stopped via setTrafficLimited(_:for:) — not tied to VPN state
  }

  // MARK: - Public Methods

  /// Manually check traffic limit for current region
  func checkTrafficLimitForCurrentRegion() {
    // Use stored monitored region, fallback to current selected region
    let regionCode = currentMonitoredRegion ?? regionManager.selectedRegion?.code

    guard let code = regionCode else {
      isTrafficLimited = false
      return
    }

    checkTrafficLimit(for: code)
  }

  /// Check if traffic limit applies to specific region
  /// This method should be called with server configuration data
  func setTrafficLimited(_ limited: Bool, for regionCode: String? = nil) {
    let targetRegion = regionCode ?? regionManager.selectedRegion?.code

    #if DEBUG
      print(
        "TrafficLimitManager: setTrafficLimited(\(limited)) for region: \(targetRegion ?? "nil")")
      print(" - Previous state: \(self.isTrafficLimited)")
      print(" - New state: \(limited)")
      print(" - Previous monitored region: \(self.currentMonitoredRegion ?? "nil")")
      print(" - New monitored region: \(targetRegion ?? "nil")")
    #endif

    // Update monitored region
    self.currentMonitoredRegion = targetRegion
    self.isTrafficLimited = limited

    if limited {
      // Restore last known stats from cache immediately (no blank state on startup)
      if let region = targetRegion,
        let cached = CacheManager.shared.loadTrafficStats(for: region)
      {
        self.currentTrafficStats = cached
        #if DEBUG
          print(
            "TrafficLimitManager: Restored cached stats for \(region): \(TrafficStatsService.shared.formatPercentage(cached.usagePercentage)) used"
          )
        #endif
      }
      #if DEBUG
        print("TrafficLimitManager: Traffic limiting enabled, starting monitoring")
      #endif
      // Restart monitoring with new region (runs regardless of VPN state)
      stopTrafficMonitoring()
      startTrafficMonitoring()
    } else {
      #if DEBUG
        print("TrafficLimitManager: Traffic limiting disabled, clearing data")
      #endif
      stopTrafficMonitoring()
      currentTrafficStats = nil
      trafficError = nil
    }
  }

  /// Force refresh traffic statistics
  func refreshTrafficStats() {
    checkTrafficLimitForCurrentRegion()
  }

  /// For testing purposes - force enable traffic limits
  #if DEBUG
    func enableTrafficLimitForTesting() {
      isTrafficLimited = true

      // Create mock data for testing
      currentTrafficStats = TrafficStats(
        regionCode: regionManager.selectedRegion?.code ?? "US",
        host: "test-server.example.com",
        rxBytes: 850_000_000,  // 850 MB downloaded
        txBytes: 150_000_000,  // 150 MB uploaded
        totalBytes: 1_000_000_000,  // 1 GB total
        limit: 1_073_741_824  // 1 GB limit
      )

      print("TrafficLimitManager: Test mode enabled with mock data")
      print(" - Region: \(currentTrafficStats?.regionCode ?? "unknown")")
      print(
        " - Usage: \(currentTrafficStats.map { TrafficStatsService.shared.formatPercentage($0.usagePercentage) } ?? "0%")"
      )
    }

    func disableTrafficLimitForTesting() {
      isTrafficLimited = false
      currentTrafficStats = nil
      print("TrafficLimitManager: Test mode disabled")
    }

    /// Force check traffic for current region (for debugging)
    func forceCheckTraffic() {
      print("TrafficLimitManager: Force checking traffic for current region")
      checkTrafficLimitForCurrentRegion()
    }
  #endif

  // MARK: - Private Methods

  private func startTrafficMonitoring() {
    guard isTrafficLimited else { return }

    #if DEBUG
      print("TrafficLimitManager: Starting traffic monitoring with 10-second interval")
    #endif

    trafficCheckTimer?.invalidate()
    trafficCheckTimer = Timer.scheduledTimer(withTimeInterval: trafficCheckInterval, repeats: true)
    { [weak self] _ in
      Task { @MainActor in
        self?.checkTrafficLimitForCurrentRegion()
      }
    }

    // Initial check
    checkTrafficLimitForCurrentRegion()
  }

  private func stopTrafficMonitoring() {
    #if DEBUG
      print("TrafficLimitManager: Stopping traffic monitoring")
    #endif

    trafficCheckTimer?.invalidate()
    trafficCheckTimer = nil
  }

  private func checkTrafficLimit(for regionCode: String) {
    guard !isCheckingTraffic else { return }

    #if DEBUG
      print("TrafficLimitManager: Checking traffic for region: \(regionCode)")
    #endif

    isCheckingTraffic = true
    trafficError = nil

    Task {
      do {
        let stats = try await trafficStatsService.fetchTrafficStats(for: regionCode)

        #if DEBUG
          print("TrafficLimitManager: Received traffic stats for \(regionCode):")
          print(" - Total bytes: \(trafficStatsService.formatBytes(stats.totalBytes))")
          print(" - Limit: \(trafficStatsService.formatBytes(stats.limit))")
          print(" - Usage: \(trafficStatsService.formatPercentage(stats.usagePercentage))")
          print(" - Remaining: \(trafficStatsService.formatBytes(stats.remainingBytes))")
          print(" - Host: \(stats.host)")
        #endif

        await MainActor.run {
          self.currentTrafficStats = stats
          self.isCheckingTraffic = false

          // Persist stats so they survive app restarts
          CacheManager.shared.saveTrafficStats(stats, for: regionCode)

          // Handle traffic limit exceeded
          if stats.isLimitExceeded {
            self.handleTrafficLimitExceeded(stats)
          } else if stats.usagePercentage >= trafficWarningThreshold {
            self.handleTrafficWarning(stats)
          }
        }

      } catch {
        #if DEBUG
          print("TrafficLimitManager: Failed to check traffic for \(regionCode): \(error)")
        #endif

        await MainActor.run {
          self.trafficError = error.localizedDescription
          self.isCheckingTraffic = false
        }
      }
    }
  }

  private func handleTrafficLimitExceeded(_ stats: TrafficStats) {
    #if DEBUG
      print("TrafficLimitManager: TRAFFIC LIMIT EXCEEDED for region \(stats.regionCode)")
      print(" - Used: \(trafficStatsService.formatBytes(stats.totalBytes))")
      print(" - Limit: \(trafficStatsService.formatBytes(stats.limit))")
      print(" - Overage: \(trafficStatsService.formatBytes(stats.totalBytes - stats.limit))")
    #endif

    NotificationCenter.default.post(
      name: .trafficLimitExceeded,
      object: stats
    )
  }

  private func handleTrafficWarning(_ stats: TrafficStats) {
    #if DEBUG
      print("TrafficLimitManager: TRAFFIC WARNING for region \(stats.regionCode)")
      print(" - Usage: \(trafficStatsService.formatPercentage(stats.usagePercentage))")
      print(" - Remaining: \(trafficStatsService.formatBytes(stats.remainingBytes))")
    #endif

    NotificationCenter.default.post(
      name: .trafficLimitWarning,
      object: stats
    )
  }
}

// MARK: - Notification Names

extension Notification.Name {
  static let trafficLimitExceeded = Notification.Name("trafficLimitExceeded")
  static let trafficLimitWarning = Notification.Name("trafficLimitWarning")
}

// MARK: - Helper Extensions

extension TrafficLimitManager {

  /// Returns true if traffic is currently being limited and stats are available
  var hasTrafficStats: Bool {
    return isTrafficLimited && currentTrafficStats != nil
  }

  /// Returns true if current usage is approaching the limit
  var isApproachingLimit: Bool {
    guard let stats = currentTrafficStats else { return false }
    return stats.usagePercentage >= trafficWarningThreshold
  }

  /// Returns true if the limit is currently exceeded
  var isLimitCurrentlyExceeded: Bool {
    return currentTrafficStats?.isLimitExceeded ?? false
  }

  /// Returns current usage percentage as a formatted string
  var formattedUsagePercentage: String {
    guard let stats = currentTrafficStats else { return "0%" }
    return trafficStatsService.formatPercentage(stats.usagePercentage)
  }

  /// Returns remaining traffic as a formatted string
  var formattedRemainingTraffic: String {
    guard let stats = currentTrafficStats else { return "0 B" }
    return trafficStatsService.formatBytes(stats.remainingBytes)
  }
}
