import Foundation

enum CacheError: LocalizedError {
  case encodingFailed
  case decodingFailed
  case storageUnavailable
  case cacheSizeExceeded
  case corruptedData

  var errorDescription: String? {
    switch self {
    case .encodingFailed:
      return NSLocalizedString(
        "cache_encoding_failed", value: "Failed to encode cache data",
        comment: "Cache encoding error")
    case .decodingFailed:
      return NSLocalizedString(
        "cache_decoding_failed", value: "Failed to decode cache data",
        comment: "Cache decoding error")
    case .storageUnavailable:
      return NSLocalizedString(
        "cache_storage_unavailable", value: "Cache storage unavailable",
        comment: "Storage unavailable error")
    case .cacheSizeExceeded:
      return NSLocalizedString(
        "cache_size_exceeded", value: "Cache size limit exceeded", comment: "Cache size error")
    case .corruptedData:
      return NSLocalizedString(
        "cache_corrupted_data", value: "Cache data is corrupted", comment: "Corrupted data error")
    }
  }
}

struct CacheConfiguration {
  let expirationInterval: TimeInterval
  let maxCacheSize: Int

  static let production = CacheConfiguration(
    expirationInterval: 3600,  // 1 hour
    maxCacheSize: 10 * 1024 * 1024  // 10MB
  )
}

class CacheManager {
  static let shared = CacheManager()

  private let regionsCacheKey = "com.vesaruspro.regions_cache"
  private let serverConfigPrefix = "com.vesaruspro.server_config_"
  private let trafficStatsPrefix = "com.vesaruspro.traffic_stats_"
  private let lastUpdatePrefix = "com.vesaruspro.last_update_"

  private let configuration: CacheConfiguration
  private let cacheQueue = DispatchQueue(label: "cacheManager", attributes: .concurrent)

  private var cacheExpirationInterval: TimeInterval {
    return configuration.expirationInterval
  }

  private init(configuration: CacheConfiguration = .production) {
    self.configuration = configuration
  }

  // MARK: - Regions Caching

  func saveRegions(_ regions: [Region]) {
    cacheQueue.async(flags: .barrier) { [weak self] in
      guard let self = self else { return }

      do {
        let data = try JSONEncoder().encode(regions)
        UserDefaults.standard.set(data, forKey: self.regionsCacheKey)
        UserDefaults.standard.set(Date(), forKey: self.lastUpdatePrefix + "regions")
      } catch {
        // Silent error handling in production
      }
    }
  }

  func loadRegions() -> [Region]? {
    return cacheQueue.sync { [weak self] in
      guard let self = self else { return nil }

      guard let data = UserDefaults.standard.data(forKey: self.regionsCacheKey) else {
        return nil
      }

      do {
        let regions = try JSONDecoder().decode([Region].self, from: data)
        return regions
      } catch {
        // Clear corrupted data
        UserDefaults.standard.removeObject(forKey: self.regionsCacheKey)
        return nil
      }
    }
  }

  func isRegionsCacheExpired() -> Bool {
    return cacheQueue.sync { [weak self] in
      guard let self = self else { return true }

      guard
        let lastUpdate = UserDefaults.standard.object(forKey: self.lastUpdatePrefix + "regions")
          as? Date
      else {
        return true
      }

      let timeSinceUpdate = Date().timeIntervalSince(lastUpdate)
      return timeSinceUpdate >= self.cacheExpirationInterval
    }
  }

  // MARK: - Server Config Caching

  func saveServerConfig(_ config: String, for regionCode: String) {
    cacheQueue.async(flags: .barrier) { [weak self] in
      guard let self = self else { return }

      let key = self.serverConfigPrefix + regionCode
      UserDefaults.standard.set(config, forKey: key)
      UserDefaults.standard.set(Date(), forKey: self.lastUpdatePrefix + regionCode)
    }
  }

  func loadServerConfig(for regionCode: String) -> String? {
    return cacheQueue.sync { [weak self] in
      guard let self = self else { return nil }

      let key = self.serverConfigPrefix + regionCode
      return UserDefaults.standard.string(forKey: key)
    }
  }

  func isServerConfigExpired(for regionCode: String) -> Bool {
    return cacheQueue.sync { [weak self] in
      guard let self = self else { return true }

      guard
        let lastUpdate = UserDefaults.standard.object(forKey: self.lastUpdatePrefix + regionCode)
          as? Date
      else {
        return true
      }

      let timeSinceUpdate = Date().timeIntervalSince(lastUpdate)
      return timeSinceUpdate >= self.cacheExpirationInterval
    }
  }

  func clearServerConfig(for regionCode: String) {
    cacheQueue.async(flags: .barrier) { [weak self] in
      guard let self = self else { return }

      let key = self.serverConfigPrefix + regionCode
      UserDefaults.standard.removeObject(forKey: key)
      UserDefaults.standard.removeObject(forKey: self.lastUpdatePrefix + regionCode)
    }
  }

  // MARK: - Traffic Stats Caching

  func saveTrafficStats(_ stats: TrafficStats, for regionCode: String) {
    cacheQueue.async(flags: .barrier) { [weak self] in
      guard let self = self else { return }

      #if DEBUG
        print("[CacheManager] Saving traffic stats for region: \(regionCode)")
        print("[CacheManager] Stats: \(stats.totalBytes) bytes / \(stats.limit) limit")
      #endif

      do {
        let data = try JSONEncoder().encode(stats)
        UserDefaults.standard.set(data, forKey: self.trafficStatsPrefix + regionCode)
        UserDefaults.standard.set(Date(), forKey: self.lastUpdatePrefix + "traffic_" + regionCode)
        UserDefaults.standard.synchronize()

        #if DEBUG
          print("[CacheManager] Traffic stats saved successfully for \(regionCode)")
        #endif
      } catch {
        #if DEBUG
          print("[CacheManager] Failed to save traffic stats for \(regionCode): \(error)")
        #endif
      }
    }
  }

  func loadTrafficStats(for regionCode: String) -> TrafficStats? {
    return cacheQueue.sync { [weak self] in
      guard let self = self else {
        #if DEBUG
          print("[CacheManager] Self is nil in loadTrafficStats")
        #endif
        return nil
      }

      #if DEBUG
        print("[CacheManager] Loading traffic stats for region: \(regionCode)")
      #endif

      guard let data = UserDefaults.standard.data(forKey: self.trafficStatsPrefix + regionCode)
      else {
        #if DEBUG
          print("[CacheManager] No cached traffic stats found for \(regionCode)")
        #endif
        return nil
      }

      do {
        let stats = try JSONDecoder().decode(TrafficStats.self, from: data)
        #if DEBUG
          print("[CacheManager] Traffic stats loaded for \(regionCode): \(stats.totalBytes) bytes")
        #endif
        return stats
      } catch {
        #if DEBUG
          print("[CacheManager] Failed to decode traffic stats for \(regionCode): \(error)")
        #endif
        return nil
      }
    }
  }

  func clearTrafficStats(for regionCode: String) {
    cacheQueue.async(flags: .barrier) { [weak self] in
      guard let self = self else { return }

      #if DEBUG
        print("[CacheManager] Clearing traffic stats for region: \(regionCode)")
      #endif

      UserDefaults.standard.removeObject(forKey: self.trafficStatsPrefix + regionCode)
      UserDefaults.standard.removeObject(forKey: self.lastUpdatePrefix + "traffic_" + regionCode)
      UserDefaults.standard.synchronize()

      #if DEBUG
        print("[CacheManager] Traffic stats cleared for \(regionCode)")
      #endif
    }
  }

  // MARK: - Cache Management

  func clearAllCache() {
    cacheQueue.async(flags: .barrier) { [weak self] in
      guard let self = self else { return }

      #if DEBUG
        print("[CacheManager] Clearing all cache data")
      #endif

      // Clear regions
      UserDefaults.standard.removeObject(forKey: self.regionsCacheKey)
      UserDefaults.standard.removeObject(forKey: self.lastUpdatePrefix + "regions")

      // Scan and clear all cache keys
      let allKeys = UserDefaults.standard.dictionaryRepresentation().keys
      let keysToRemove = allKeys.filter {
        $0.hasPrefix(self.serverConfigPrefix) || $0.hasPrefix(self.lastUpdatePrefix)
          || $0.hasPrefix(self.trafficStatsPrefix)
      }

      #if DEBUG
        print("[CacheManager] Removing \(keysToRemove.count) cache keys")
      #endif

      for key in keysToRemove {
        UserDefaults.standard.removeObject(forKey: key)
      }

      #if DEBUG
        print("[CacheManager] All cache cleared successfully")
      #endif
    }
  }

  func getCacheInfo() -> [String: Any] {
    return cacheQueue.sync { [weak self] in
      guard let self = self else { return [:] }

      var info: [String: Any] = [:]

      // Regions info
      if let regions = self.loadRegions() {
        info["regions_count"] = regions.count
        if let lastUpdate = UserDefaults.standard.object(forKey: self.lastUpdatePrefix + "regions")
          as? Date
        {
          info["regions_last_update"] = lastUpdate
          info["regions_age"] = Date().timeIntervalSince(lastUpdate)
        }
      }

      // Count cached server configs by scanning all keys
      let allKeys = UserDefaults.standard.dictionaryRepresentation().keys
      let serverConfigKeys = allKeys.filter { $0.hasPrefix(self.serverConfigPrefix) }
      info["cached_servers_count"] = serverConfigKeys.count

      return info
    }
  }
}
