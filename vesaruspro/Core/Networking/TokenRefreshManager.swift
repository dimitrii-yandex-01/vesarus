import Combine
import Foundation

/// Manages automatic token refresh every hour
class TokenRefreshManager: ObservableObject {
  static let shared = TokenRefreshManager()

  private var refreshTimer: Timer?
  private let refreshInterval: TimeInterval = 60 * 60  // 1 hour
  private var cancellables = Set<AnyCancellable>()

  @Published var lastRefreshDate: Date?
  @Published var isRefreshing: Bool = false

  private init() {
    #if DEBUG
      print("[TokenRefreshManager] Initialized")
    #endif
  }

  deinit {
    stopTokenRefresh()
  }

  // MARK: - Public Methods

  /// Start automatic token refresh
  func startTokenRefresh() {
    #if DEBUG
      print(
        "[TokenRefreshManager] Starting automatic token refresh (interval: \(refreshInterval/60) minutes)"
      )
    #endif

    // Stop existing timer
    stopTokenRefresh()

    // Create new timer
    refreshTimer = Timer.scheduledTimer(
      withTimeInterval: refreshInterval,
      repeats: true
    ) { [weak self] _ in
      Task { @MainActor in
        await self?.refreshToken()
      }
    }

    // Ensure timer runs in all run loop modes
    if let timer = refreshTimer {
      RunLoop.main.add(timer, forMode: .common)
    }

    // Do initial refresh
    Task { @MainActor in
      await refreshToken()
    }
  }

  /// Stop automatic token refresh
  func stopTokenRefresh() {
    #if DEBUG
      print("[TokenRefreshManager] Stopping automatic token refresh")
    #endif

    refreshTimer?.invalidate()
    refreshTimer = nil
  }

  /// Manually trigger token refresh
  @MainActor
  func refreshToken() async {
    guard !isRefreshing else {
      #if DEBUG
        print("[TokenRefreshManager] Already refreshing, skipping")
      #endif
      return
    }

    #if DEBUG
      print("[TokenRefreshManager] Refreshing token...")
    #endif

    isRefreshing = true

    do {
      let token = try await APIClient.shared.authenticateDevice()

      // Save token to UserDefaults
      UserDefaults.standard.set(token, forKey: "vpn_api_token")

      lastRefreshDate = Date()

      #if DEBUG
        print("[TokenRefreshManager] Token refreshed successfully")
        print("[TokenRefreshManager] Token prefix: \(token.prefix(20))...")
        print("[TokenRefreshManager] Next refresh in \(refreshInterval/60) minutes")
      #endif

      // Post notification that token was refreshed
      NotificationCenter.default.post(
        name: .tokenDidRefresh,
        object: token
      )

    } catch {
      #if DEBUG
        print("[TokenRefreshManager] Failed to refresh token: \(error)")
      #endif
    }

    isRefreshing = false
  }
}

// MARK: - Notification Names

extension Notification.Name {
  static let tokenDidRefresh = Notification.Name("tokenDidRefresh")
}
