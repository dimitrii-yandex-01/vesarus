import Combine
import Foundation
import SwiftUI

private enum Constants {
  static let savedRegionKey = "com.vesaruspro.saved_region_code"
  static let tokenCacheKey = "vpn_api_token"
  static let maxRetryAttempts = 3
}

enum RegionManagerError: LocalizedError {
  case authenticationFailed
  case noRegionsAvailable
  case regionNotFound(String)
  case serverConfigurationFailed
  case noAuthToken

  var errorDescription: String? {
    switch self {
    case .authenticationFailed:
      return NSLocalizedString("auth_failed", value: "Authentication failed", comment: "Auth error")
    case .noRegionsAvailable:
      return NSLocalizedString(
        "no_regions", value: "No regions available", comment: "No regions error")
    case .regionNotFound(let code):
      return NSLocalizedString(
        "region_not_found", value: "Region \(code) not found", comment: "Region not found error")
    case .serverConfigurationFailed:
      return NSLocalizedString(
        "server_config_failed", value: "Server configuration failed", comment: "Server config error"
      )
    case .noAuthToken:
      return NSLocalizedString(
        "no_auth_token", value: "No authentication token", comment: "No token error")
    }
  }
}

@MainActor
class RegionServerManager: ObservableObject {
  static let shared = RegionServerManager()

  @Published var isLoading = false
  @Published var regions: [Region] = []
  @Published var selectedRegion: Region?
  @Published var selectedServer: Server?
  @Published var servers: [Server] = []
  @Published var error: Error?

  private let apiClient = APIClient.shared
  private let cacheManager = CacheManager.shared
  private let savedRegionKey = Constants.savedRegionKey

  private init() {}

  private func createServer(for region: Region, config: String) -> Server {
    return Server(
      name: "\(region.name) Server",
      regionId: region.id,
      endpoint: extractEndpoint(from: config) ?? "",
      wgQuickConfig: config,
      load: 0,
      isPremium: false,
      publicKey: extractPublicKey(from: config) ?? ""
    )
  }

  /// Setup initial region and server on app launch
  func setupInitialRegionAndServer(defaultRegionCode: String?) async {
    isLoading = true
    defer { isLoading = false }

    // 1. Load regions from cache first for immediate display
    if let cached = cacheManager.loadRegions() {
      self.regions = cached
    }

    // 2. Fetch fresh regions from API
    do {
      let fetchedRegions = try await fetchRegions()
      self.regions = fetchedRegions
      cacheManager.saveRegions(fetchedRegions)

      // 3. Determine which region to select
      let savedCode = UserDefaults.standard.string(forKey: savedRegionKey)

      // Check if we should use API default region (when default_key_region is available and different from saved)
      let apiDefaultRegion = OptionsService.shared.defaultKeyRegion
      let shouldUseApiDefault =
        !apiDefaultRegion.isEmpty && apiDefaultRegion != "us"  // Don't override if API returns default US
        && savedCode != apiDefaultRegion  // Only if user hasn't explicitly chosen the API default

      let codeToSelect: String?
      if shouldUseApiDefault {
        codeToSelect = apiDefaultRegion
        #if DEBUG
          print("[RegionServerManager] Using API default region: \(apiDefaultRegion)")
        #endif
      } else {
        codeToSelect = savedCode ?? defaultRegionCode
      }

      #if DEBUG
        print("[RegionServerManager] Saved region code: \(savedCode ?? "none")")
        print("[RegionServerManager] Default region code: \(defaultRegionCode ?? "none")")
        print("[RegionServerManager] API default region: \(apiDefaultRegion)")
        print("[RegionServerManager] Should use API default: \(shouldUseApiDefault)")
        print("[RegionServerManager] Code to select: \(codeToSelect ?? "none")")
        print(
          "[RegionServerManager] Available regions: \(regions.map { $0.code }.joined(separator: ", "))"
        )
      #endif

      if let code = codeToSelect,
        let region = regions.first(where: { $0.code.lowercased() == code.lowercased() })
      {
        self.selectedRegion = region

        // Save the selected region if we're using API default
        if shouldUseApiDefault {
          UserDefaults.standard.set(region.code, forKey: savedRegionKey)
          #if DEBUG
            print("[RegionServerManager] Saved API default region: \(region.code)")
          #endif
        }

        #if DEBUG
          print("[RegionServerManager] Selected region: \(region.code) (\(region.name))")
        #endif
      } else {
        // Fallback to first available
        self.selectedRegion = regions.first
        #if DEBUG
          print("[RegionServerManager] Fallback to first region: \(regions.first?.code ?? "none")")
        #endif
      }

      // 4. Fetch server for selected region
      if let region = self.selectedRegion {
        do {
          try await fetchServerForRegion(region)

          #if DEBUG
            if self.selectedServer != nil {
              print("[RegionServerManager] Initial setup complete with server")
            } else {
              print("[RegionServerManager] Setup complete but no server selected")
            }
          #endif
        } catch {
          #if DEBUG
            print("[RegionServerManager] Failed to fetch server: \(error.localizedDescription)")
          #endif
        }
      } else {
        #if DEBUG
          print("[RegionServerManager] No region selected after setup")
        #endif
      }

    } catch {
      self.error = error

      #if DEBUG
        print("[RegionServerManager] Setup error: \(error.localizedDescription)")
      #endif

      if regions.isEmpty, let cached = cacheManager.loadRegions() {
        self.regions = cached
        if let first = cached.first {
          self.selectedRegion = first

          #if DEBUG
            print("[RegionServerManager] Using cached region: \(first.name)")
          #endif

          // Try to load server from cache
          if let cachedConfig = cacheManager.loadServerConfig(for: first.code) {
            let server = createServer(for: first, config: cachedConfig)
            await MainActor.run {
              self.selectedServer = server
            }

            #if DEBUG
              print("[RegionServerManager] Loaded cached server for fallback region")
            #endif
          }
        }
      }
    }
  }

  /// Refresh regions and servers
  func refreshData() async {
    // Use defaultKeyRegion from OptionsService if available, otherwise fallback to GlobalSettingsManager
    let defaultRegion =
      OptionsService.shared.defaultKeyRegion.isEmpty
      ? GlobalSettingsManager.shared.defaultRegion : OptionsService.shared.defaultKeyRegion

    #if DEBUG
      print("[RegionServerManager] Refreshing with default region: \(defaultRegion)")
    #endif

    await setupInitialRegionAndServer(defaultRegionCode: defaultRegion)
  }

  /// Select a different region
  func selectRegion(_ region: Region) async {
    #if DEBUG
      print("[RegionServerManager.selectRegion] Starting region selection")
      print("[RegionServerManager.selectRegion] Current region: \(selectedRegion?.code ?? "none")")
      print("[RegionServerManager.selectRegion] New region: \(region.code) (\(region.name))")
    #endif

    guard selectedRegion?.id != region.id else {
      #if DEBUG
        print("[RegionServerManager.selectRegion] Same region selected, skipping")
      #endif
      return
    }

    self.selectedRegion = region
    UserDefaults.standard.set(region.code, forKey: savedRegionKey)

    #if DEBUG
      print("[RegionServerManager.selectRegion] Saved region code to UserDefaults")
    #endif

    do {
      #if DEBUG
        print("[RegionServerManager.selectRegion] Fetching server config for \(region.code)...")
      #endif
      try await fetchServerForRegion(region)
      #if DEBUG
        print("[RegionServerManager.selectRegion] Region selection complete")
      #endif
    } catch {
      #if DEBUG
        print("[RegionServerManager.selectRegion] Error: \(error.localizedDescription)")
      #endif
      self.error = error
    }
  }

  /// Reset saved region (for testing API default region)
  func resetSavedRegion() {
    UserDefaults.standard.removeObject(forKey: savedRegionKey)
    #if DEBUG
      print("[RegionServerManager] Saved region cleared")
    #endif
  }

  // MARK: - Private Methods

  private func fetchRegions() async throws -> [Region] {
    // Use cached token if available (SplashHandler authenticates first and stores it).
    // Only re-authenticate when no token exists (e.g. cold launch without SplashHandler).
    let token: String
    if let cached = UserDefaults.standard.string(forKey: Constants.tokenCacheKey), !cached.isEmpty {
      token = cached
    } else {
      token = try await apiClient.authenticateDevice()
      UserDefaults.standard.set(token, forKey: Constants.tokenCacheKey)
    }
    return try await apiClient.getRegions(token: token)
  }

  private func fetchServerForRegion(_ region: Region) async throws {
    #if DEBUG
      print("[RegionServerManager] Fetching server for region: \(region.code)")
    #endif

    // First, try to load from cache and set immediately
    if let cached = cacheManager.loadServerConfig(for: region.code) {
      let server = createServer(for: region, config: cached)
      await MainActor.run {
        self.selectedServer = server
      }
      #if DEBUG
        print("[RegionServerManager] Loaded server from CACHE for region: \(region.code)")
        print("[RegionServerManager] name : \(server.name)")
        print("[RegionServerManager] endpoint : \(server.endpoint)")
        print("[RegionServerManager] publicKey : \(server.publicKey)")
        print("[RegionServerManager] regionId : \(server.regionId)")
        print("[RegionServerManager] configLen : \(server.wgQuickConfig.count) chars")
      #endif
    }

    return try await withCheckedThrowingContinuation { continuation in
      guard let token = UserDefaults.standard.string(forKey: Constants.tokenCacheKey) else {
        #if DEBUG
          print("[RegionServerManager] No auth token available")
        #endif

        // If we have cached server, that's okay
        if self.selectedServer != nil {
          continuation.resume()
        } else {
          continuation.resume(throwing: RegionManagerError.noAuthToken)
        }
        return
      }

      #if DEBUG
        print("[RegionServerManager] Fetching fresh config from API for: \(region.code)")
      #endif

      APIClient.shared.getRegionConfig(token: token, region: region.code) { [weak self] result in
        guard let self = self else { return }

        switch result {
        case .success(let response):
          let server = self.createServer(for: region, config: response.config)

          #if DEBUG
            print("[RegionServerManager] Fetched server from API for region: \(region.code)")
            print("[RegionServerManager] name : \(server.name)")
            print("[RegionServerManager] endpoint : \(server.endpoint)")
            print("[RegionServerManager] publicKey : \(server.publicKey)")
            print("[RegionServerManager] regionId : \(server.regionId)")
            print("[RegionServerManager] configLen : \(server.wgQuickConfig.count) chars")
          #endif

          Task { @MainActor in
            self.selectedServer = server
            self.cacheManager.saveServerConfig(response.config, for: region.code)

            #if DEBUG
              print("[RegionServerManager] Server set and cached")
            #endif

            continuation.resume()
          }

        case .failure(let error):
          #if DEBUG
            print("[RegionServerManager] API error: \(error.localizedDescription)")
          #endif

          // If we have cached server, that's okay
          if self.selectedServer != nil {
            #if DEBUG
              print("[RegionServerManager] Using cached server despite API error")
            #endif
            continuation.resume()
          } else {
            #if DEBUG
              print("[RegionServerManager] No cached server available, failing")
            #endif
            continuation.resume(throwing: RegionManagerError.serverConfigurationFailed)
          }
        }
      }
    }
  }

  // MARK: - Helper Methods

  private func extractEndpoint(from config: String) -> String? {
    if let endpointLine = config.components(separatedBy: "\n").first(where: {
      $0.contains("Endpoint")
    }) {
      let parts = endpointLine.components(separatedBy: "=")
      if parts.count > 1 {
        let endpoint = parts[1].trimmingCharacters(in: .whitespaces)
        return endpoint.components(separatedBy: ":").first
      }
    }
    return nil
  }

  private func extractPublicKey(from config: String) -> String? {
    if let keyLine = config.components(separatedBy: "\n").first(where: { $0.contains("PublicKey") })
    {
      let parts = keyLine.components(separatedBy: "=")
      if parts.count > 1 {
        return parts[1].trimmingCharacters(in: .whitespaces)
      }
    }
    return nil
  }
}
