import Foundation

class TrafficStatsService {
  static let shared = TrafficStatsService()
  private let apiClient = APIClient.shared

  private init() {}

  // MARK: - Public Methods

  /// Fetches traffic statistics for all regions
  /// - Returns: Array of TrafficStats for all regions
  func fetchAllTrafficStats() async throws -> [TrafficStats] {
    let url = apiClient.baseURL.appendingPathComponent("app").appendingPathComponent("stats")

    let request = createRequest(for: url)

    let (data, response) = try await URLSession.shared.data(for: request)

    // Check HTTP status
    if let httpResponse = response as? HTTPURLResponse {
      guard httpResponse.statusCode == 200 else {
        throw APIClient.APIError.serverError(httpResponse.statusCode)
      }
    }

    // Decode response - API returns array of TrafficStats objects
    do {
      let statsArray = try JSONDecoder().decode([TrafficStats].self, from: data)
      return statsArray
    } catch {
      print("TrafficStatsService: Failed to decode response: \(error)")
      throw APIClient.APIError.decodingError
    }
  }

  /// Fetches traffic statistics for specific region
  /// - Parameter regionCode: The region code to fetch stats for
  /// - Returns: TrafficStats for the specified region
  func fetchTrafficStats(for regionCode: String) async throws -> TrafficStats {
    let url = apiClient.baseURL
      .appendingPathComponent("app")
      .appendingPathComponent("stats")
      .appendingPathComponent(regionCode.lowercased())

    #if DEBUG
      print("TrafficStatsService: Fetching stats for region: \(regionCode)")
      print(" - URL: \(url.absoluteString)")
      print(" - Device ID: \(APIClient.getDeviceID())")
    #endif

    let request = createRequest(for: url)

    let (data, response) = try await URLSession.shared.data(for: request)

    // Check HTTP status
    if let httpResponse = response as? HTTPURLResponse {
      #if DEBUG
        print("TrafficStatsService: HTTP response: \(httpResponse.statusCode)")
      #endif

      guard httpResponse.statusCode == 200 else {
        #if DEBUG
          print("TrafficStatsService: Server error \(httpResponse.statusCode)")
          if let responseString = String(data: data, encoding: .utf8) {
            print(" - Response body: \(responseString)")
          }
        #endif
        throw APIClient.APIError.serverError(httpResponse.statusCode)
      }
    }

    // Decode response - API might return array or single object
    do {
      // Try to decode as array first
      if let statsArray = try? JSONDecoder().decode([TrafficStats].self, from: data) {
        #if DEBUG
          print(
            "TrafficStatsService: Successfully decoded traffic stats array with \(statsArray.count) items"
          )
        #endif

        // Find stats for the requested region
        if let stats = statsArray.first(where: {
          $0.regionCode.lowercased() == regionCode.lowercased()
        }) {
          #if DEBUG
            print(" - Region: \(stats.regionCode)")
            print(" - Host: \(stats.host)")
            print(" - RX: \(formatBytes(stats.rxBytes))")
            print(" - TX: \(formatBytes(stats.txBytes))")
            print(" - Total: \(formatBytes(stats.totalBytes))")
            print(" - Limit: \(formatBytes(stats.limit))")
            print(" - Usage: \(formatPercentage(stats.usagePercentage))")
          #endif
          return stats
        } else {
          #if DEBUG
            print("TrafficStatsService: No stats found for region \(regionCode) in response")
          #endif
          throw APIClient.APIError.custom("No stats found for region \(regionCode)")
        }
      }

      // Fallback: try to decode as single object
      let stats = try JSONDecoder().decode(TrafficStats.self, from: data)

      #if DEBUG
        print("TrafficStatsService: Successfully decoded single traffic stats object")
        print(" - Region: \(stats.regionCode)")
        print(" - Host: \(stats.host)")
        print(" - RX: \(formatBytes(stats.rxBytes))")
        print(" - TX: \(formatBytes(stats.txBytes))")
        print(" - Total: \(formatBytes(stats.totalBytes))")
        print(" - Limit: \(formatBytes(stats.limit))")
        print(" - Usage: \(formatPercentage(stats.usagePercentage))")
      #endif

      return stats
    } catch {
      #if DEBUG
        print("TrafficStatsService: Failed to decode response: \(error)")
        if let responseString = String(data: data, encoding: .utf8) {
          print(" - Raw response: \(responseString)")
        }
      #endif
      throw APIClient.APIError.decodingError
    }
  }

  /// Checks if traffic limit is exceeded for current region
  /// - Parameter regionCode: Optional region code. If nil, checks all regions
  /// - Returns: Boolean indicating if any limit is exceeded
  func isTrafficLimitExceeded(for regionCode: String? = nil) async throws -> Bool {
    if let regionCode = regionCode {
      let stats = try await fetchTrafficStats(for: regionCode)
      return stats.isLimitExceeded
    } else {
      let allStats = try await fetchAllTrafficStats()
      return allStats.contains { $0.isLimitExceeded }
    }
  }

  /// Gets current traffic usage percentage for region
  /// - Parameter regionCode: The region code to check
  /// - Returns: Usage percentage (0.0 - 1.0)
  func getTrafficUsagePercentage(for regionCode: String) async throws -> Double {
    let stats = try await fetchTrafficStats(for: regionCode)
    return stats.usagePercentage
  }

  /// Gets remaining traffic bytes for region
  /// - Parameter regionCode: The region code to check
  /// - Returns: Remaining bytes
  func getRemainingTrafficBytes(for regionCode: String) async throws -> Int64 {
    let stats = try await fetchTrafficStats(for: regionCode)
    return stats.remainingBytes
  }

  // MARK: - Private Methods

  private func createRequest(for url: URL) -> URLRequest {
    var request = URLRequest(url: url)
    request.httpMethod = "GET"
    request.setValue("application/json", forHTTPHeaderField: "Content-Type")
    request.setValue("application/json", forHTTPHeaderField: "Accept")

    // Add device ID and platform headers as required by API
    let deviceID = APIClient.getDeviceID()
    request.setValue(deviceID, forHTTPHeaderField: "xxx-device-id")
    request.setValue(deviceID, forHTTPHeaderField: "xxx-device")

    #if os(iOS)
      request.setValue("ios", forHTTPHeaderField: "xxx-platform")
    #else
      request.setValue("macos", forHTTPHeaderField: "xxx-platform")
    #endif

    // Add authorization token if available
    if let token = UserDefaults.standard.string(forKey: "vpn_api_token") {
      request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
    }

    return request
  }
}

// MARK: - Convenience Extensions

extension TrafficStatsService {

  /// Formats bytes to human readable string
  /// - Parameter bytes: Number of bytes
  /// - Returns: Formatted string (e.g., "1.2 GB", "500 MB")
  func formatBytes(_ bytes: Int64) -> String {
    let formatter = ByteCountFormatter()
    formatter.allowedUnits = [.useKB, .useMB, .useGB, .useTB]
    formatter.countStyle = .binary
    return formatter.string(fromByteCount: bytes)
  }

  /// Formats percentage to string
  /// - Parameter percentage: Percentage as decimal (0.0 - 1.0)
  /// - Returns: Formatted percentage string (e.g., "75%")
  func formatPercentage(_ percentage: Double) -> String {
    let formatter = NumberFormatter()
    formatter.numberStyle = .percent
    formatter.maximumFractionDigits = 1
    return formatter.string(from: NSNumber(value: percentage)) ?? "0%"
  }
}
