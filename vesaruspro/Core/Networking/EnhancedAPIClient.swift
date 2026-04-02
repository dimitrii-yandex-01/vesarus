import Combine
import Foundation

/// Enhanced API error handling
enum EnhancedAPIError: Error, LocalizedError {
  case invalidURL
  case noData
  case allServersUnreachable
  case decodingError(String)
  case serverError(Int, String?)
  case networkError(String)
  case timeout
  case unauthorized

  var errorDescription: String? {
    switch self {
    case .invalidURL:
      return "Invalid URL configuration"
    case .noData:
      return "No data received from server"
    case .allServersUnreachable:
      return "All backend servers are unreachable"
    case .decodingError(let details):
      return "Failed to decode response: \(details)"
    case .serverError(let code, let message):
      return "Server error \(code): \(message ?? "Unknown")"
    case .networkError(let message):
      return "Network error: \(message)"
    case .timeout:
      return "Request timeout"
    case .unauthorized:
      return "Unauthorized - please login again"
    }
  }
}

/// Enhanced API Client with failover, logging, and timeout support
class EnhancedAPIClient {
  static let shared = EnhancedAPIClient()

  private let queue = DispatchQueue(label: "com.vesaruspro.api", attributes: .concurrent)
  private var _baseUrls: [String] = []
  private var currentUrlIndex: Int = 0
  private let requestTimeout: TimeInterval = 30
  private let maxRetries = 3
  private var isInitialized = false

  // Token refresh state
  private var isRefreshingToken = false
  private var tokenRefreshQueue: [(String) -> Void] = []
  private let tokenLock = NSLock()

  var session: URLSession = .shared

  // Thread-safe access to baseUrls
  var baseUrls: [String] {
    queue.sync { _baseUrls }
  }

  var primaryUrl: String? {
    ensureInitialized()
    return baseUrls.first
  }

  private init() {
    ensureInitialized()
  }

  private func ensureInitialized() {
    queue.async(flags: .barrier) { [weak self] in
      guard let self = self, !self.isInitialized else { return }
      self.isInitialized = true

      // Get backend URLs from Firebase Remote Config
      let remoteConfig = RemoteConfigManager.shared
      if let backendUrl = remoteConfig.getBackendURL() {
        // Remove trailing slash if present and append /api/v1
        let cleanUrl = backendUrl.trimmingCharacters(in: CharacterSet(charactersIn: "/"))
        let fullUrl = cleanUrl + "/api/v1"
        self._baseUrls = [fullUrl]
      } else {
        // Request Firebase config
        remoteConfig.fetchConfig { _ in }
      }
    }
  }

  var defaultHeaders: [String: String] {
    var headers: [String: String] = [
      "Content-Type": "application/json",
      "User-Agent": "VesarusPro/1.0",
    ]

    // Add device ID if available (send both variants for compatibility)
    if let deviceId = UserDefaults.standard.string(forKey: "device_id") {
      headers["xxx-device"] = deviceId
      headers["xxx-device-id"] = deviceId
    }

    // Add authorization token if available
    if let token = UserDefaults.standard.string(forKey: "vpn_api_token") {
      headers["Authorization"] = "Bearer \(token)"
    }

    return headers
  }

  func updateBaseUrls(_ urls: [String]) {
    guard !urls.isEmpty else { return }
    queue.async(flags: .barrier) {
      self._baseUrls = urls
      self.currentUrlIndex = 0
    }
  }

  func request<T: Decodable>(
    _ endpoint: String,
    method: String = "GET",
    body: Data? = nil,
    headers: [String: String]? = nil,
    responseType: T.Type,
    completion: @escaping (Result<T, Error>) -> Void
  ) {
    requestWithFailover(
      endpoint, method: method, body: body, headers: headers, responseType: responseType,
      retryCount: 0, completion: completion)
  }

  private func requestWithFailover<T: Decodable>(
    _ endpoint: String,
    method: String,
    body: Data?,
    headers: [String: String]?,
    responseType: T.Type,
    retryCount: Int,
    completion: @escaping (Result<T, Error>) -> Void
  ) {
    let urls = baseUrls
    guard retryCount < urls.count else {
      completion(.failure(EnhancedAPIError.allServersUnreachable))
      return
    }

    let baseUrl = urls[retryCount % urls.count]
    guard let url = URL(string: baseUrl + endpoint) else {
      completion(.failure(EnhancedAPIError.invalidURL))
      return
    }

    var request = URLRequest(url: url, timeoutInterval: requestTimeout)
    request.httpMethod = method
    request.httpBody = body

    // Merge headers
    var allHeaders = defaultHeaders
    if let customHeaders = headers {
      allHeaders.merge(customHeaders) { _, new in new }
    }
    allHeaders.forEach { request.setValue($1, forHTTPHeaderField: $0) }

    let typeToUse = responseType
    let task = session.dataTask(with: request) { [weak self] data, response, error in
      guard let self = self else { return }

      if let error = error {
        self.requestWithFailover(
          endpoint, method: method, body: body, headers: headers, responseType: typeToUse,
          retryCount: retryCount + 1, completion: completion)
        return
      }

      guard let httpResponse = response as? HTTPURLResponse else {
        completion(.failure(EnhancedAPIError.noData))
        return
      }

      guard (200...299).contains(httpResponse.statusCode) else {
        // 401 Unauthorized OR 404 on /app/support/* endpoints → try refresh token
        if httpResponse.statusCode == 401
          || (httpResponse.statusCode == 404 && endpoint.contains("/app/support/"))
        {
          print(
            "[EnhancedAPIClient] Got \(httpResponse.statusCode) on \(endpoint) → refreshing token")
          self.handleUnauthorizedError(
            endpoint: endpoint, method: method, body: body, headers: headers,
            responseType: typeToUse, completion: completion)
        } else {
          // Retry on server error
          if httpResponse.statusCode >= 500 {
            self.requestWithFailover(
              endpoint, method: method, body: body, headers: headers, responseType: typeToUse,
              retryCount: retryCount + 1, completion: completion)
          } else {
            completion(.failure(EnhancedAPIError.serverError(httpResponse.statusCode, nil)))
          }
        }
        return
      }

      guard let data = data else {
        completion(.failure(EnhancedAPIError.noData))
        return
      }

      do {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        let result = try decoder.decode(typeToUse, from: data)
        completion(.success(result))
      } catch {
        completion(.failure(EnhancedAPIError.decodingError(error.localizedDescription)))
      }
    }
    task.resume()
  }

  /// Handle 401 Unauthorized or 404 error by refreshing token and retrying request
  private func handleUnauthorizedError<T: Decodable>(
    endpoint: String,
    method: String,
    body: Data?,
    headers: [String: String]?,
    responseType: T.Type,
    completion: @escaping (Result<T, Error>) -> Void
  ) {
    tokenLock.lock()

    // Check if token refresh is already in progress
    if isRefreshingToken {
      print("[EnhancedAPIClient] Token refresh in progress, queuing request")
      // Queue this request to be retried after token refresh completes
      tokenRefreshQueue.append { [weak self] newToken in
        guard let self = self else { return }
        print("[EnhancedAPIClient] Retrying queued request after token refresh")
        self.requestWithFailover(
          endpoint, method: method, body: body, headers: headers, responseType: responseType,
          retryCount: 0, completion: completion)
      }
      tokenLock.unlock()
      return
    }

    // Start token refresh
    isRefreshingToken = true
    tokenLock.unlock()

    print("[EnhancedAPIClient] Starting token refresh...")

    // Call authenticateDevice to get new token
    APIClient.shared.authenticateDevice { [weak self] result in
      guard let self = self else { return }

      self.tokenLock.lock()
      self.isRefreshingToken = false

      switch result {
      case .success(let newToken):
        print("[EnhancedAPIClient] Token refreshed successfully: \(newToken.prefix(20))...")

        // Save new token
        UserDefaults.standard.set(newToken, forKey: "vpn_api_token")

        // Retry all queued requests
        let queuedRequests = self.tokenRefreshQueue
        self.tokenRefreshQueue = []
        self.tokenLock.unlock()

        // Retry the original request
        self.requestWithFailover(
          endpoint, method: method, body: body, headers: headers, responseType: responseType,
          retryCount: 0, completion: completion)

        // Retry queued requests
        for queuedRequest in queuedRequests {
          queuedRequest(newToken)
        }

      case .failure(let error):
        print("[EnhancedAPIClient] Token refresh failed: \(error)")

        // Clear queue and fail all requests
        let queuedCount = self.tokenRefreshQueue.count
        self.tokenRefreshQueue = []
        self.tokenLock.unlock()

        if queuedCount > 0 {
          print("[EnhancedAPIClient] Failing \(queuedCount) queued requests")
        }

        completion(.failure(EnhancedAPIError.unauthorized))
      }
    }
  }
}

// MARK: - Convenience Methods

extension EnhancedAPIClient {

  /// Fetch app options/configuration from server
  /// - Parameter completion: Completion handler with options array or error
  func fetchOptions(completion: @escaping (Result<OptionsResponse, Error>) -> Void) {
    request(
      "/options/",
      method: "GET",
      responseType: OptionsResponse.self,
      completion: completion)
  }

  /// Async version of fetchOptions
  /// - Returns: Options response or throws error
  func fetchOptions() async throws -> OptionsResponse {
    return try await withCheckedThrowingContinuation { continuation in
      fetchOptions { result in
        continuation.resume(with: result)
      }
    }
  }
}
