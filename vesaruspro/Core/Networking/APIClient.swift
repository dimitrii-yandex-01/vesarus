import Foundation

class APIClient {
  static let shared = APIClient()

  private var _baseURL: URL?
  private var backupURLs: [URL] = []
  private var failedURLs: Set<String> = []

  var baseURL: URL {
    get {
      if let url = _baseURL {
        return url
      }
      let remoteConfig = RemoteConfigManager.shared
      if let backendUrlString = remoteConfig.getBackendURL(),
        let baseUrl = URL(string: backendUrlString)
      {
        let fullUrl = baseUrl.appendingPathComponent("api").appendingPathComponent("v1")
        _baseURL = fullUrl
        return fullUrl
      }
      DispatchQueue.main.async {
        remoteConfig.fetchConfig { _ in }
      }
      return URL(string: "about:blank")!
    }
    set {
      _baseURL = newValue
    }
  }

  enum APIError: Error, LocalizedError {
    case invalidURL
    case noData
    case decodingError
    case serverError(Int)
    case custom(String)

    var errorDescription: String? {
      switch self {
      case .invalidURL: return "Invalid URL"
      case .noData: return "No data received"
      case .decodingError: return "Decoding error"
      case .serverError(let code): return "Server error \(code)"
      case .custom(let msg): return msg
      }
    }
  }

  private init() {}

  func configure(url: String) {
    if let newURL = URL(string: url) {
      baseURL = newURL
    }
  }

  func configureBackupURLs(from urlString: String) {
    let urls = urlString.split(separator: ";")
      .map { $0.trimmingCharacters(in: .whitespaces) }
      .filter { !$0.isEmpty }
      .compactMap { URL(string: $0) }
      .map { baseURL in
        baseURL.appendingPathComponent("api").appendingPathComponent("v1")
      }

    self.backupURLs = urls
  }

  private func getNextAvailableURL(skipFailed: Bool = true) -> URL? {
    let primaryURL = baseURL
    if !failedURLs.contains(primaryURL.absoluteString) {
      return primaryURL
    }

    for backupURL in backupURLs {
      if !failedURLs.contains(backupURL.absoluteString) {
        return backupURL
      }
    }

    if skipFailed {
      failedURLs.removeAll()
      return baseURL
    }

    return nil
  }

  private func markURLAsFailed(_ url: URL) {
    failedURLs.insert(url.absoluteString)
  }

  func resetFailedURLs() {
    failedURLs.removeAll()
  }

  func authenticateDevice(completion: @escaping (Result<String, Error>) -> Void) {
    authenticateDeviceWithRetry(
      attempt: 0, maxAttempts: 1 + backupURLs.count, completion: completion)
  }

  func authenticateDevice() async throws -> String {
    return try await withCheckedThrowingContinuation { continuation in
      authenticateDevice { result in
        continuation.resume(with: result)
      }
    }
  }

  private func authenticateDeviceWithRetry(
    attempt: Int, maxAttempts: Int, completion: @escaping (Result<String, Error>) -> Void
  ) {
    guard let currentURL = getNextAvailableURL() else {
      completion(.failure(APIError.custom("No available URLs")))
      return
    }

    let endpoint = "app/auth/device"
    let url = currentURL.appendingPathComponent(endpoint)

    #if DEBUG
      print("[APIClient] Authenticating device...")
      print("[APIClient] URL: \(url.absoluteString)")
      print("[APIClient] Attempt: \(attempt + 1)/\(maxAttempts)")
    #endif

    var request = URLRequest(url: url)
    request.httpMethod = "POST"
    request.setValue("application/json", forHTTPHeaderField: "Content-Type")

    let deviceID = Self.getDeviceID()

    #if DEBUG
      print("[APIClient] Device ID: \(deviceID)")
    #endif

    request.setValue(deviceID, forHTTPHeaderField: "xxx-device")
    request.setValue(deviceID, forHTTPHeaderField: "xxx-device-id")
    request.setValue("macos", forHTTPHeaderField: "xxx-platform")

    request.httpBody = Data("{}".utf8)
    let task = URLSession.shared.dataTask(with: request) { data, response, error in
      if let error = error {
        self.markURLAsFailed(url)

        if attempt == 0 && self.backupURLs.count > 0 {
          self.authenticateDeviceWithRetry(
            attempt: attempt + 1, maxAttempts: 1 + self.backupURLs.count, completion: completion)
        } else {
          completion(.failure(error))
        }
        return
      }

      guard let httpResponse = response as? HTTPURLResponse else {
        self.markURLAsFailed(url)

        if attempt == 0 && self.backupURLs.count > 0 {
          self.authenticateDeviceWithRetry(
            attempt: attempt + 1, maxAttempts: 1 + self.backupURLs.count, completion: completion)
        } else {
          completion(.failure(APIError.noData))
        }
        return
      }

      guard let data = data else {
        completion(.failure(APIError.noData))
        return
      }

      do {
        if (200...299).contains(httpResponse.statusCode) {
          let decoder = JSONDecoder()
          let authResponse = try decoder.decode(DeviceAuthResponse.self, from: data)
          let token = authResponse.accessToken
          let subscriptionId = authResponse.subscriptionId
          UserDefaults.standard.set(subscriptionId, forKey: "device_user_id")
          UserDefaults.standard.set(token, forKey: "vpn_api_token")
          UserDefaults.standard.set(deviceID, forKey: "device_id")
          completion(.success(token))
        } else {
          self.markURLAsFailed(url)

          if attempt == 0 && self.backupURLs.count > 0 {
            self.authenticateDeviceWithRetry(
              attempt: attempt + 1, maxAttempts: 1 + self.backupURLs.count, completion: completion)
          } else {
            completion(.failure(APIError.serverError(httpResponse.statusCode)))
          }
        }
      } catch {
        self.markURLAsFailed(url)

        if attempt + 1 < maxAttempts {
          self.authenticateDeviceWithRetry(
            attempt: attempt + 1, maxAttempts: maxAttempts, completion: completion)
        } else {
          completion(.failure(error))
        }
      }
    }
    task.resume()
  }

  func checkSubscription(
    token: String, completion: @escaping (Result<SubscriptionInfo, Error>) -> Void
  ) {
    let url = baseURL.appendingPathComponent("app/subscription")
    let deviceID = Self.getDeviceID()

    #if DEBUG
      print("[APIClient.checkSubscription] Making subscription API request:")
      print("[APIClient.checkSubscription] URL: \(url.absoluteString)")
      print("[APIClient.checkSubscription] Device ID: \(deviceID)")
      print("[APIClient.checkSubscription] Token: \(token.prefix(20))...")
    #endif

    var request = URLRequest(url: url)
    request.httpMethod = "GET"
    request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
    request.setValue(deviceID, forHTTPHeaderField: "xxx-device")
    request.setValue(deviceID, forHTTPHeaderField: "xxx-device-id")

    #if DEBUG
      print("[APIClient.checkSubscription] Request headers:")
      print("[APIClient.checkSubscription] Authorization: Bearer \(token.prefix(10))...")
      print("[APIClient.checkSubscription] xxx-device: \(deviceID)")
      print("[APIClient.checkSubscription] xxx-device-id: \(deviceID)")
    #endif

    performRequest(request) { (result: Result<SubscriptionInfo, Error>) in
      #if DEBUG
        switch result {
        case .success(let subInfo):
          print("[APIClient.checkSubscription] API response success:")
          print("[APIClient.checkSubscription] Subscription data: \(subInfo)")
        case .failure(let error):
          print("[APIClient.checkSubscription] API response failed: \(error)")
        }
      #endif
      completion(result)
    }
  }

  func getRegions(token: String, completion: @escaping (Result<[Region], Error>) -> Void) {
    let url = baseURL.appendingPathComponent("app/client/regions")
    let deviceID = Self.getDeviceID()

    var request = URLRequest(url: url)
    request.httpMethod = "GET"
    request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
    request.setValue(deviceID, forHTTPHeaderField: "xxx-device")
    request.setValue(deviceID, forHTTPHeaderField: "xxx-device-id")
    let task = URLSession.shared.dataTask(with: request) { data, response, error in
      if let error = error {
        completion(.failure(error))
        return
      }
      guard let data = data else {
        completion(.failure(APIError.noData))
        return
      }

      do {
        let responses = try JSONDecoder().decode([RegionResponse].self, from: data)
        let regions = responses.map { resp in
          Region(
            name: resp.translations["en"] ?? resp.regionCode,
            code: resp.regionCode,
            flagEmoji: "",
            flagUrl: resp.flagUrl,
            available: resp.available,
            trafficLimited: resp.trafficLimited
          )
        }
        completion(.success(regions))
      } catch {
        completion(.failure(error))
      }
    }
    task.resume()
  }

  func getRegions(token: String) async throws -> [Region] {
    return try await withCheckedThrowingContinuation { continuation in
      getRegions(token: token) { result in
        continuation.resume(with: result)
      }
    }
  }

  func getWireGuardConfig(
    token: String, regionCode: String,
    completion: @escaping (Result<WireGuardConfigResponse, Error>) -> Void
  ) {
    let url = baseURL.appendingPathComponent("app/client/\(regionCode)")
    let deviceID = Self.getDeviceID()

    #if DEBUG
      print("[APIClient] Fetching WireGuard config for region: \(regionCode)")
      print("[APIClient] URL: \(url.absoluteString)")
      print("[APIClient] Token: \(token.prefix(20))...")
      print("[APIClient] Device ID: \(deviceID)")
    #endif

    var request = URLRequest(url: url)
    request.httpMethod = "GET"
    request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
    request.setValue(deviceID, forHTTPHeaderField: "xxx-device")
    request.setValue(deviceID, forHTTPHeaderField: "xxx-device-id")

    performRequest(request, completion: completion)
  }

  func getRegionConfig(
    token: String, region: String,
    completion: @escaping (Result<WireGuardConfigResponse, Error>) -> Void
  ) {
    getWireGuardConfig(token: token, regionCode: region, completion: completion)
  }

  // MARK: - OTP Methods

  func getOTPCode(completion: @escaping (Result<OTPResponse, Error>) -> Void) {
    // First ensure we have a valid token
    guard let token = UserDefaults.standard.string(forKey: "vpn_api_token") else {
      // Try to authenticate first
      authenticateDevice { [weak self] result in
        switch result {
        case .success(let token):
          self?.requestOTP(token: token, completion: completion)
        case .failure(let error):
          completion(.failure(error))
        }
      }
      return
    }

    // Use existing token
    requestOTP(token: token, completion: completion)
  }

  private func requestOTP(token: String, completion: @escaping (Result<OTPResponse, Error>) -> Void)
  {
    let url = baseURL.appendingPathComponent("app/otp")
    let deviceID = Self.getDeviceID()

    var request = URLRequest(url: url)
    request.httpMethod = "POST"
    request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
    request.setValue(deviceID, forHTTPHeaderField: "xxx-device-id")

    performRequest(request, completion: completion)
  }

  private func performRequest<T: Decodable>(
    _ request: URLRequest, completion: @escaping (Result<T, Error>) -> Void
  ) {
    performRequestWithRetry(
      request, attempt: 0, maxAttempts: 1 + backupURLs.count, completion: completion)
  }

  private func performRequestWithRetry<T: Decodable>(
    _ request: URLRequest, attempt: Int, maxAttempts: Int,
    completion: @escaping (Result<T, Error>) -> Void
  ) {
    guard let originalURL = request.url else {
      completion(.failure(APIError.invalidURL))
      return
    }

    guard let baseURL = getNextAvailableURL() else {
      completion(.failure(APIError.custom("No available URLs")))
      return
    }

    var updatedRequest = request
    if attempt > 0 {
      let originalPath = originalURL.path
      let originalQuery = originalURL.query
      let originalFragment = originalURL.fragment

      var components = URLComponents(url: baseURL, resolvingAgainstBaseURL: false)!
      components.path = originalPath
      components.query = originalQuery
      components.fragment = originalFragment

      if let newURL = components.url {
        updatedRequest.url = newURL
      }
    }

    let task = URLSession.shared.dataTask(with: updatedRequest) { data, response, error in
      if let error = error {
        self.markURLAsFailed(baseURL)

        if attempt == 0 && self.backupURLs.count > 0 {
          self.performRequestWithRetry(
            request, attempt: attempt + 1, maxAttempts: 1 + self.backupURLs.count,
            completion: completion)
        } else {
          completion(.failure(error))
        }
        return
      }

      guard let httpResponse = response as? HTTPURLResponse else {
        self.markURLAsFailed(baseURL)

        if attempt == 0 && self.backupURLs.count > 0 {
          self.performRequestWithRetry(
            request, attempt: attempt + 1, maxAttempts: 1 + self.backupURLs.count,
            completion: completion)
        } else {
          completion(.failure(APIError.noData))
        }
        return
      }

      guard (200...299).contains(httpResponse.statusCode) else {
        #if DEBUG
          print(
            "[APIClient] HTTP Error \(httpResponse.statusCode) for URL: \(updatedRequest.url?.absoluteString ?? "unknown")"
          )
          if let data = data, let responseBody = String(data: data, encoding: .utf8) {
            print("[APIClient] Response body: \(responseBody)")
          }
        #endif

        self.markURLAsFailed(baseURL)

        if attempt == 0 && self.backupURLs.count > 0 {
          self.performRequestWithRetry(
            request, attempt: attempt + 1, maxAttempts: 1 + self.backupURLs.count,
            completion: completion)
        } else {
          completion(.failure(APIError.serverError(httpResponse.statusCode)))
        }
        return
      }

      guard let data = data else {
        completion(.failure(APIError.noData))
        return
      }

      do {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601

        let result = try decoder.decode(T.self, from: data)
        completion(.success(result))
      } catch {
        #if DEBUG
          print("[APIClient] Decode failed for \(updatedRequest.url?.absoluteString ?? "?")")
          print("[APIClient] Swift error: \(error)")
          if let body = String(data: data, encoding: .utf8) {
            print("[APIClient] Raw body: \(body)")
          }
        #endif
        completion(.failure(APIError.decodingError))
      }
    }
    task.resume()
  }

  func updateServers(completion: @escaping (Result<Void, Error>) -> Void) {
    guard let token = UserDefaults.standard.string(forKey: "vpn_api_token") else {
      completion(.failure(APIError.custom("No authentication token")))
      return
    }

    let url = baseURL.appendingPathComponent("app/client/update")
    let deviceID = Self.getDeviceID()

    var request = URLRequest(url: url)
    request.httpMethod = "POST"
    request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
    request.setValue(deviceID, forHTTPHeaderField: "xxx-device")
    request.setValue(deviceID, forHTTPHeaderField: "xxx-device-id")
    request.setValue("mac", forHTTPHeaderField: "xxx-platform")

    let task = URLSession.shared.dataTask(with: request) { data, response, error in
      if let error = error {
        completion(.failure(error))
        return
      }
      if let httpResponse = response as? HTTPURLResponse,
        httpResponse.statusCode == 200 || httpResponse.statusCode == 204
      {
        completion(.success(()))
      } else {
        let code = (response as? HTTPURLResponse)?.statusCode ?? -1
        completion(.failure(APIError.custom("Server returned status \(code)")))
      }
    }
    task.resume()
  }

  // MARK: - Invitation / Device Sharing Methods

  /// GET /app/devices — list all devices linked to the subscription
  func getSubscriptionDevices(
    token: String, completion: @escaping (Result<[SubscriptionDevice], Error>) -> Void
  ) {
    let url = baseURL.appendingPathComponent("app/devices")
    let deviceID = Self.getDeviceID()

    var request = URLRequest(url: url)
    request.httpMethod = "GET"
    request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
    request.setValue(deviceID, forHTTPHeaderField: "xxx-device")
    request.setValue(deviceID, forHTTPHeaderField: "xxx-device-id")

    performRequest(request, completion: completion)
  }

  /// POST /app/invitation/generate — generate a shareable invitation code
  func generateInvitationCode(
    token: String, completion: @escaping (Result<InvitationCodeResponse, Error>) -> Void
  ) {
    let url = baseURL.appendingPathComponent("app/invitation/generate")
    let deviceID = Self.getDeviceID()

    var request = URLRequest(url: url)
    request.httpMethod = "POST"
    request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
    request.setValue(deviceID, forHTTPHeaderField: "xxx-device")
    request.setValue(deviceID, forHTTPHeaderField: "xxx-device-id")
    request.setValue("application/json", forHTTPHeaderField: "Content-Type")
    request.httpBody = Data("{}".utf8)

    print("[InvCode] POST \(url.absoluteString)")
    print("[InvCode] Token prefix: \(token.prefix(20))")

    URLSession.shared.dataTask(with: request) { data, response, error in
      if let error = error {
        print("[InvCode] Network error: \(error)")
        completion(.failure(error))
        return
      }
      let statusCode = (response as? HTTPURLResponse)?.statusCode ?? -1
      print("[InvCode] HTTP \(statusCode)")
      if let data = data, let raw = String(data: data, encoding: .utf8) {
        print("[InvCode] Raw response: \(raw)")
      }
      guard let data = data, (200...299).contains(statusCode) else {
        let code = statusCode
        if let data = data,
          let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
          let detail = json["detail"] as? String
        {
          completion(.failure(APIError.custom(detail)))
        } else {
          completion(.failure(APIError.serverError(statusCode)))
        }
        return
      }
      // Try flexible decoding
      if let response = InvitationCodeResponse(from: data) {
        print("[InvCode] code=\(response.code)")
        completion(.success(response))
      } else {
        print("[InvCode] Decoding failed")
        completion(.failure(APIError.decodingError))
      }
    }.resume()
  }

  /// POST /app/invitation/accept — link this device to another subscription via code
  func acceptInvitation(
    token: String, code: String,
    completion: @escaping (Result<InvitationActionResponse, Error>) -> Void
  ) {
    let url = baseURL.appendingPathComponent("app/invitation/accept")
    let deviceID = Self.getDeviceID()

    var request = URLRequest(url: url)
    request.httpMethod = "POST"
    request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
    request.setValue(deviceID, forHTTPHeaderField: "xxx-device")
    request.setValue(deviceID, forHTTPHeaderField: "xxx-device-id")
    request.setValue("application/json", forHTTPHeaderField: "Content-Type")
    request.httpBody = try? JSONSerialization.data(withJSONObject: ["code": code])

    performRequest(request, completion: completion)
  }

  /// POST /app/invitation/leave — leave a shared subscription
  func leaveInvitation(token: String, completion: @escaping (Result<Void, Error>) -> Void) {
    let myDeviceId = Self.getDeviceID()
    let url = baseURL.appendingPathComponent("app/invitation/leave")

    var request = URLRequest(url: url)
    request.httpMethod = "POST"
    request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
    request.setValue(myDeviceId, forHTTPHeaderField: "xxx-device")
    request.setValue(myDeviceId, forHTTPHeaderField: "xxx-device-id")
    request.setValue("application/json", forHTTPHeaderField: "Content-Type")
    request.httpBody = Data("{}".utf8)

    print("[APIClient.leaveInvitation] POST \(url.absoluteString)")
    print("[APIClient.leaveInvitation] xxx-device-id = \(myDeviceId)")
    print("[APIClient.leaveInvitation] token prefix = \(token.prefix(20))")

    URLSession.shared.dataTask(with: request) { data, response, error in
      if let error = error {
        print("[APIClient.leaveInvitation] Network error: \(error)")
        completion(.failure(error))
        return
      }
      let statusCode = (response as? HTTPURLResponse)?.statusCode ?? -1
      let body = data.flatMap { String(data: $0, encoding: .utf8) } ?? "-"
      print("[APIClient.leaveInvitation] HTTP \(statusCode) body=\(body)")
      if (200...299).contains(statusCode) {
        completion(.success(()))
      } else {
        completion(.failure(APIError.serverError(statusCode)))
      }
    }.resume()
  }

  /// DELETE /app/device/{id}/unbind — remove a device from the subscription
  func unbindDevice(
    token: String, targetDeviceId: String, completion: @escaping (Result<Void, Error>) -> Void
  ) {
    let myDeviceId = Self.getDeviceID()
    let url = baseURL.appendingPathComponent("app/device/\(targetDeviceId)/unbind")

    var request = URLRequest(url: url)
    request.httpMethod = "DELETE"
    request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
    request.setValue(myDeviceId, forHTTPHeaderField: "xxx-device")
    request.setValue(myDeviceId, forHTTPHeaderField: "xxx-device-id")

    print("[APIClient.unbindDevice] DELETE \(url.absoluteString)")
    print("[APIClient.unbindDevice] xxx-device-id (caller) = \(myDeviceId)")
    print("[APIClient.unbindDevice] target record id = \(targetDeviceId)")
    print("[APIClient.unbindDevice] token prefix = \(token.prefix(20))")

    URLSession.shared.dataTask(with: request) { data, response, error in
      if let error = error {
        print("[APIClient.unbindDevice] Network error: \(error)")
        completion(.failure(error))
        return
      }
      let statusCode = (response as? HTTPURLResponse)?.statusCode ?? -1
      let body = data.flatMap { String(data: $0, encoding: .utf8) } ?? "-"
      print("[APIClient.unbindDevice] HTTP \(statusCode) body=\(body)")
      if (200...299).contains(statusCode) {
        completion(.success(()))
      } else {
        completion(.failure(APIError.serverError(statusCode)))
      }
    }.resume()
  }

  static func getDeviceID() -> String {
    let key = "device_id"

    // Check if Device ID exists in Keychain
    if let uuid = Keychain.getString(forKey: key) {
      #if DEBUG
        print("[APIClient] Device ID from Keychain: \(uuid)")
      #endif
      return uuid
    }

    // No Device ID found - generate new one
    let uuid = UUID().uuidString.lowercased()

    #if DEBUG
      print("[APIClient] Generated NEW Device ID: \(uuid)")
      print("[APIClient] Device will be registered with this ID")
    #endif

    // Save to Keychain
    if Keychain.saveString(uuid, forKey: key) {
      #if DEBUG
        print("[APIClient] Device ID saved to Keychain")
      #endif
    } else {
      #if DEBUG
        print("[APIClient] Failed to save Device ID to Keychain")
      #endif
    }

    return uuid
  }
}
