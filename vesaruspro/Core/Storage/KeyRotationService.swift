import Combine
import Foundation

/// Service for rotating WireGuard keys for enhanced security
class KeyRotationService {
  static let shared = KeyRotationService()

  // MARK: - Error Types
  enum KeyRotationError: LocalizedError {
    case noDeviceId
    case invalidResponse
    case configurationSaveFailed(Error)
    case networkTimeout
    case serverError(String)

    var errorDescription: String? {
      switch self {
      case .noDeviceId:
        return NSLocalizedString(
          "key_rotation_no_device_id", value: "Device ID not found", comment: "")
      case .invalidResponse:
        return NSLocalizedString(
          "key_rotation_invalid_response", value: "Invalid server response", comment: "")
      case .configurationSaveFailed(let error):
        return NSLocalizedString(
          "key_rotation_save_failed",
          value: "Failed to save configuration: \(error.localizedDescription)", comment: "")
      case .networkTimeout:
        return NSLocalizedString(
          "key_rotation_timeout", value: "Network request timed out", comment: "")
      case .serverError(let message):
        return NSLocalizedString(
          "key_rotation_server_error", value: "Server error: \(message)", comment: "")
      }
    }
  }

  private let apiClient = EnhancedAPIClient.shared
  private let rotationInterval: TimeInterval = 86400  // 24 hours
  private let lastRotationKey = "com.vesaruspro.last_key_rotation"
  private let queue = DispatchQueue(label: "com.vesaruspro.keyrotation", qos: .utility)

  private init() {}

  /// Check if key rotation is needed
  func shouldRotateKeys() -> Bool {
    return queue.sync {
      guard let lastRotation = UserDefaults.standard.object(forKey: lastRotationKey) as? Date else {
        return true  // Never rotated before
      }

      let timeSinceLastRotation = Date().timeIntervalSince(lastRotation)
      return timeSinceLastRotation >= rotationInterval
    }
  }

  /// Rotate WireGuard keys
  func rotateKeys(completion: @escaping (Result<String, Error>) -> Void) {
    queue.async { [weak self] in
      guard let self = self else { return }

      guard let deviceId = UserDefaults.standard.string(forKey: "device_id") else {
        DispatchQueue.main.async {
          completion(.failure(KeyRotationError.noDeviceId))
        }
        return
      }

      #if DEBUG
        print("[KeyRotation] Starting key rotation for device: \(deviceId)")
      #endif

      let endpoint = "/devices/\(deviceId)/wireguard/rotate"

      struct KeyRotationResponse: Codable {
        let success: Bool
        let newConfig: String
        let clientAddress: String
        let message: String?

        enum CodingKeys: String, CodingKey {
          case success
          case newConfig = "new_config"
          case clientAddress = "client_address"
          case message
        }
      }

      self.apiClient.request(
        endpoint,
        method: "POST",
        body: nil,
        headers: nil,
        responseType: KeyRotationResponse.self
      ) { [weak self] result in
        guard let self = self else { return }

        switch result {
        case .success(let response):
          guard response.success, !response.newConfig.isEmpty else {
            DispatchQueue.main.async {
              completion(.failure(KeyRotationError.invalidResponse))
            }
            return
          }

          #if DEBUG
            print("[KeyRotation] Keys rotated successfully")
            print("[KeyRotation] New client IP: \(response.clientAddress)")
          #endif

          // Save rotation timestamp thread-safely
          self.queue.async {
            UserDefaults.standard.set(Date(), forKey: self.lastRotationKey)

            DispatchQueue.main.async {
              completion(.success(response.newConfig))
            }
          }

        case .failure(let error):
          #if DEBUG
            print("[KeyRotation] Failed to rotate keys: \(error.localizedDescription)")
          #endif

          DispatchQueue.main.async {
            completion(.failure(error))
          }
        }
      }
    }
  }

  /// Perform automatic key rotation if needed
  func performAutomaticRotationIfNeeded(completion: @escaping (Bool) -> Void) {
    guard shouldRotateKeys() else {
      #if DEBUG
        print("[KeyRotation] Automatic rotation not needed yet")
      #endif
      completion(false)
      return
    }

    #if DEBUG
      print("[KeyRotation] Performing automatic key rotation...")
    #endif

    rotateKeys { result in
      switch result {
      case .success(let newConfig):
        #if DEBUG
          print("[KeyRotation] Automatic rotation successful")
        #endif

        // Save new config to VPNManager
        VPNManager.shared.saveProfile(wgConfig: newConfig) { error in
          if let error = error {
            #if DEBUG
              print("[KeyRotation] Failed to save new config: \(error)")
            #endif
            completion(false)
          } else {
            #if DEBUG
              print("[KeyRotation] New config saved successfully")
            #endif
            completion(true)
          }
        }

      case .failure(let error):
        #if DEBUG
          print("[KeyRotation] Automatic rotation failed: \(error)")
        #endif
        completion(false)
      }
    }
  }

  /// Get time until next rotation
  func timeUntilNextRotation() -> TimeInterval {
    return queue.sync {
      guard let lastRotation = UserDefaults.standard.object(forKey: lastRotationKey) as? Date else {
        return 0  // Should rotate immediately
      }

      let timeSinceLastRotation = Date().timeIntervalSince(lastRotation)
      let timeRemaining = rotationInterval - timeSinceLastRotation
      return max(0, timeRemaining)
    }
  }

  /// Format time remaining as human readable string
  func formattedTimeUntilRotation() -> String {
    let seconds = timeUntilNextRotation()

    if seconds <= 0 {
      return NSLocalizedString(
        "key_rotation_available_now", value: "Rotation available now", comment: "")
    }

    let hours = Int(seconds) / 3600
    let minutes = (Int(seconds) % 3600) / 60

    if hours > 0 {
      let format = NSLocalizedString(
        "key_rotation_time_hours_minutes", value: "%dh %dm until next rotation", comment: "")
      return String(format: format, hours, minutes)
    } else {
      let format = NSLocalizedString(
        "key_rotation_time_minutes", value: "%dm until next rotation", comment: "")
      return String(format: format, minutes)
    }
  }
}
