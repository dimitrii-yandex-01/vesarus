import Combine
import Foundation

/// Service for sending heartbeat to backend for analytics and monitoring
class HeartbeatService {
  static let shared = HeartbeatService()

  private let apiClient = EnhancedAPIClient.shared
  private var timer: Timer?
  private let heartbeatInterval: TimeInterval = 300  // Send every 5 minutes

  private var bytesReceived: Int64 = 0
  private var bytesSent: Int64 = 0
  private var connectionStartTime: Date?
  private var isReauthenticating = false  // Prevent multiple simultaneous re-authentications

  // Temporary flag to disable heartbeat until server endpoint is fixed
  private let heartbeatEnabled = false  // Set to true when server supports this endpoint

  private init() {}

  /// Start sending heartbeat
  func startHeartbeat() {
    guard heartbeatEnabled else {
      return
    }

    stopHeartbeat()  // Stop any existing timer

    connectionStartTime = Date()

    sendHeartbeat(status: "connected")

    // Schedule periodic heartbeats
    timer = Timer.scheduledTimer(withTimeInterval: heartbeatInterval, repeats: true) {
      [weak self] _ in
      self?.sendHeartbeat(status: "connected")
    }
  }

  /// Stop sending heartbeat
  func stopHeartbeat() {
    guard heartbeatEnabled else {
      return
    }

    timer?.invalidate()
    timer = nil

    sendHeartbeat(status: "disconnected")

    connectionStartTime = nil
    bytesReceived = 0
    bytesSent = 0
  }

  /// Update traffic statistics
  func updateTrafficStats(received: Int64, sent: Int64) {
    self.bytesReceived = received
    self.bytesSent = sent
  }

  /// Send heartbeat to backend
  private func sendHeartbeat(status: String) {
    // Get device_id - it might be device_user_id from auth response, not UUID
    let deviceId: String
    if let deviceUserId = UserDefaults.standard.string(forKey: "device_user_id") {
      deviceId = deviceUserId
    } else if let uuid = UserDefaults.standard.string(forKey: "device_id") {
      deviceId = uuid
    } else {
      return
    }

    guard UserDefaults.standard.string(forKey: "vpn_api_token") != nil else {
      // Try to re-authenticate
      reauthenticateAndRetry(status: status)
      return
    }

    let endpoint = "/devices/\(deviceId)/heartbeat"

    var body: [String: Any] = [
      "status": status,
      "timestamp": ISO8601DateFormatter().string(from: Date()),
    ]

    // Add traffic stats if available
    if bytesReceived > 0 || bytesSent > 0 {
      body["bytes_received"] = bytesReceived
      body["bytes_sent"] = bytesSent
    }

    // Add connection duration
    if let startTime = connectionStartTime {
      let duration = Date().timeIntervalSince(startTime)
      body["connection_duration"] = Int(duration)
    }

    guard let bodyData = try? JSONSerialization.data(withJSONObject: body) else {
      return
    }

    struct HeartbeatResponse: Codable {
      let success: Bool
      let message: String?
    }

    apiClient.request(
      endpoint,
      method: "POST",
      body: bodyData,
      headers: nil,
      responseType: HeartbeatResponse.self
    ) { [weak self] result in
      switch result {
      case .success(_):
        break
      case .failure(let error):
        if case EnhancedAPIError.unauthorized = error {
          self?.reauthenticateAndRetry(status: status)
        }
      }
    }
  }

  /// Re-authenticate and retry sending heartbeat
  private func reauthenticateAndRetry(status: String) {
    // Prevent multiple simultaneous re-authentication attempts
    guard !isReauthenticating else {
      return
    }

    isReauthenticating = true

    APIClient.shared.authenticateDevice { [weak self] result in
      guard let self = self else { return }

      self.isReauthenticating = false

      switch result {
      case .success(let token):
        UserDefaults.standard.set(token, forKey: "vpn_api_token")
        UserDefaults.standard.synchronize()
      case .failure(_):
        break
      }
    }
  }
}
