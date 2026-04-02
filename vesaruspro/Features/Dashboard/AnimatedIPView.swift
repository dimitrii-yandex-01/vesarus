import Combine
import Network
import SwiftUI

// MARK: - Animation Configuration
class AnimationConfig {
  static let shared = AnimationConfig()

  private init() {}

  // IP Animation Settings
  let ipUpdateInterval: UInt64 = 16_666_667  // ~60 FPS (16.67ms) in nanoseconds
  let characterTransitionDuration: Double = 0.8  // 0.8 seconds total animation
  let revealAnimationDuration: TimeInterval = 1.0  // 1 second
  let revealAnimationSteps: Int = 60  // Больше шагов для плавности
  let disappearStageDuration: Double = 0.4  // 40% of animation for disappear
  let appearStageDuration: Double = 0.6  // 60% of animation for appear

  // Animation timeout
  let maxAnimationDuration: TimeInterval = 15.0  // Максимум 15 секунд анимации

  // Network constants
  let networkRequestTimeout: TimeInterval = 10.0
  let ipv4OctetCount = 4
  let maxIpOctetValue = 255
  let minIpOctetValue = 0

  // Animation steps constants
  let temporaryAnimationSteps = 15
  let finalAnimationSteps = 48  // 60 FPS * 0.8s = 48 кадров

  // Random IP generation
  let randomIpMinValue = 100
  let randomIpMaxValue = 255
  let randomDigitMinValue = 0
  let randomDigitMaxValue = 9

  // UI Layout constants
  let dotCharacterWidth: CGFloat = 6
  let digitCharacterWidth: CGFloat = 10

  // Time conversion
  let nanosecondsInSecond: Double = 1_000_000_000

  // Retry delays
  let ipFetchRetryDelay: UInt64 = 500_000_000  // 0.5 seconds in nanoseconds

  // Computed properties for convenience
  var ipUpdateIntervalSeconds: Double {
    return Double(ipUpdateInterval) / nanosecondsInSecond
  }

  var revealStepDuration: UInt64 {
    return UInt64(revealAnimationDuration / Double(revealAnimationSteps) * nanosecondsInSecond)
  }
}

// MARK: - IP Service
@MainActor
class IPAddressService: ObservableObject {
  @Published var currentIP: String = "Loading..."
  @Published var isLoading = true

  private var cancellables = Set<AnyCancellable>()

  private let urls = [
    "https://api.ipify.org?format=text",
    "https://ipv4.icanhazip.com",
  ]

  func fetchFromAPIs() async throws -> String {
    for urlString in urls {
      guard let url = URL(string: urlString) else { continue }

      var request = URLRequest(url: url)
      request.timeoutInterval = AnimationConfig.shared.networkRequestTimeout
      request.cachePolicy = .reloadIgnoringLocalAndRemoteCacheData

      do {
        let (data, _) = try await URLSession.shared.data(for: request)
        let raw =
          String(data: data, encoding: .utf8)?
          .trimmingCharacters(in: .whitespacesAndNewlines) ?? ""

        if let normalized = normalizeIPv4(raw) {
          return normalized
        }
      } catch {
        continue  // Try next URL
      }
    }

    throw URLError(.cannotFindHost)
  }

  private func normalizeIPv4(_ ip: String) -> String? {
    let parts = ip.trimmingCharacters(in: .whitespacesAndNewlines).split(separator: ".")
    guard parts.count == AnimationConfig.shared.ipv4OctetCount else { return nil }
    let nums = parts.compactMap { Int($0) }
    guard nums.count == AnimationConfig.shared.ipv4OctetCount,
      nums.allSatisfy({
        (AnimationConfig.shared.minIpOctetValue...AnimationConfig.shared.maxIpOctetValue).contains(
          $0)
      })
    else { return nil }
    // Естественный формат IP без лишних пробелов
    return nums.map { String($0) }.joined(separator: ".")
  }

  func getSystemIPAddress() -> String? {
    var ifaddr: UnsafeMutablePointer<ifaddrs>?
    defer { if ifaddr != nil { freeifaddrs(ifaddr) } }

    guard getifaddrs(&ifaddr) == 0 else { return nil }

    var ptr = ifaddr
    while ptr != nil {
      defer { ptr = ptr?.pointee.ifa_next }

      guard let interface = ptr?.pointee,
        interface.ifa_addr != nil,
        interface.ifa_addr.pointee.sa_family == sa_family_t(AF_INET)
      else { continue }

      let name = String(cString: interface.ifa_name)
      let flags = interface.ifa_flags
      let isUp = (flags & UInt32(IFF_UP)) != 0
      let isRunning = (flags & UInt32(IFF_RUNNING)) != 0

      guard isUp && isRunning else { continue }

      var hostname = [CChar](repeating: 0, count: Int(NI_MAXHOST))
      guard
        getnameinfo(
          interface.ifa_addr,
          socklen_t(interface.ifa_addr.pointee.sa_len),
          &hostname, socklen_t(hostname.count),
          nil, socklen_t(0), NI_NUMERICHOST) == 0
      else { continue }

      let ipAddress = String(cString: hostname)
      guard !ipAddress.isEmpty && ipAddress != "127.0.0.1" else { continue }

      // Prefer VPN, then WiFi, then Ethernet
      if name.hasPrefix("utun") || name == "en0" || name.hasPrefix("en") {
        return ipAddress
      }
    }

    return nil
  }
}

// MARK: - Animation State
enum IPAnimationState {
  case loading
  case revealing(progress: Double)
  case completed
}

// MARK: - Animated IP View
struct AnimatedIPView: View {
  @ObservedObject var vpnManager = VPNManager.shared
  @StateObject var regionManager = RegionServerManager.shared
  @StateObject private var ipService = IPAddressService()

  var triggerReload: Bool = false

  @State private var animationState: IPAnimationState = .loading
  @State private var displayIP = "***.***.***.***"
  @State private var animationTask: Task<Void, Never>?

  var body: some View {
    HStack(spacing: 8) {
      Text("IP ")
        .font(.montserrat(size: 14))
        .foregroundColor(.white.opacity(0.7))

      IPDisplayView(displayIP: displayIP, animationState: animationState)
    }
    .task(id: triggerReload) {
      await startIPAnimation()
    }
    .onChange(of: vpnManager.status) { oldStatus, newStatus in
      if shouldReloadIP(oldStatus: oldStatus, newStatus: newStatus) {
        Task { await startIPAnimation() }
      }
    }
    .onChange(of: regionManager.selectedRegion?.id) { _, _ in
      // Запускаем анимацию только если VPN активен или активируется
      if vpnManager.status == .active || vpnManager.status == .activating {
        Task { await startIPAnimation() }
      }
    }
    .onDisappear {
      animationTask?.cancel()
    }
  }

  private func shouldReloadIP(oldStatus: TunnelStatus, newStatus: TunnelStatus) -> Bool {
    return (oldStatus == .activating && newStatus == .active)
      || (oldStatus == .deactivating && newStatus == .inactive) || (newStatus == .activating)  // Start animation when connecting
      || (newStatus == .deactivating)  // Start animation when disconnecting
  }

  private func startIPAnimation() async {
    animationTask?.cancel()

    animationTask = Task { @MainActor in
      animationState = .loading
      displayIP = "***.***.***.***"

      // Start continuous loading animation with IP fetching
      await startContinuousLoadingWithIPFetch()
    }
  }

  private func startContinuousLoadingWithIPFetch() async {
    var realIPObtained = false
    var lastDisplayedIP = displayIP
    let startTime = Date()

    // Запускаем параллельно два процесса: анимацию и поиск IP
    async let animationTask: Void = runContinuousAnimation(
      startTime: startTime, realIPObtained: { realIPObtained })
    async let ipFetchTask: String? = fetchRealIPWithRetries(startTime: startTime)

    // Ждем получения реального IP
    if let realIP = await ipFetchTask {
      realIPObtained = true

      // Плавно переходим к финальному IP
      await animateIPTransition(from: displayIP, to: realIP, isTemporary: false)

      animationState = .completed
      displayIP = realIP
      ipService.currentIP = realIP
      ipService.isLoading = false
    } else {
      // Fallback если не получили IP за отведенное время
      realIPObtained = true
      let fallbackIP = ipService.getSystemIPAddress() ?? "Connection Failed"
      await animateIPTransition(from: displayIP, to: fallbackIP, isTemporary: false)

      animationState = .completed
      displayIP = fallbackIP
      ipService.currentIP = fallbackIP
      ipService.isLoading = false
    }

    // Дожидаемся завершения анимации (если еще не завершена)
    await animationTask
  }

  private func runContinuousAnimation(startTime: Date, realIPObtained: @escaping () -> Bool) async {
    var lastDisplayedIP = displayIP

    while !Task.isCancelled && !realIPObtained() {
      // Проверяем timeout
      if Date().timeIntervalSince(startTime) > AnimationConfig.shared.maxAnimationDuration {
        break
      }

      // Генерируем новый случайный IP
      let randomIP = generateRandomIP()

      // Быстрая анимация к новому случайному IP
      await animateIPTransition(from: lastDisplayedIP, to: randomIP, isTemporary: true)
      lastDisplayedIP = randomIP
    }
  }

  private func fetchRealIPWithRetries(startTime: Date) async -> String? {
    while !Task.isCancelled {
      // Проверяем timeout
      if Date().timeIntervalSince(startTime) > AnimationConfig.shared.maxAnimationDuration {
        return nil
      }

      do {
        let realIP = try await ipService.fetchFromAPIs()
        if !realIP.isEmpty && realIP != "IP Unavailable" {
          return realIP
        }
      } catch {
        // Продолжаем попытки при ошибках
      }

      // Небольшая пауза перед следующей попыткой
      try? await Task.sleep(nanoseconds: AnimationConfig.shared.ipFetchRetryDelay)
    }

    return nil
  }

  private func animateIPTransition(from oldIP: String, to newIP: String, isTemporary: Bool) async {
    let duration =
      isTemporary
      ? AnimationConfig.shared.ipUpdateIntervalSeconds
      : AnimationConfig.shared.characterTransitionDuration
    let steps =
      isTemporary
      ? AnimationConfig.shared.temporaryAnimationSteps : AnimationConfig.shared.finalAnimationSteps

    for i in 0...steps {
      if Task.isCancelled { return }

      let progress = Double(i) / Double(steps)
      let transitionIP = generateTransitionIP(from: oldIP, to: newIP, progress: progress)

      displayIP = transitionIP

      if i < steps {
        try? await Task.sleep(
          nanoseconds: UInt64(duration / Double(steps) * AnimationConfig.shared.nanosecondsInSecond)
        )
      }
    }

    displayIP = newIP
  }

  private func generateTransitionIP(from oldIP: String, to newIP: String, progress: Double)
    -> String
  {
    let maxLength = max(oldIP.count, newIP.count)
    let oldChars = Array(oldIP.padding(toLength: maxLength, withPad: " ", startingAt: 0))
    let newChars = Array(newIP.padding(toLength: maxLength, withPad: " ", startingAt: 0))

    var result: [Character] = []

    for i in 0..<maxLength {
      let charProgress = min(
        1.0, max(0.0, (progress - Double(i) / Double(maxLength)) * Double(maxLength)))

      if charProgress < AnimationConfig.shared.disappearStageDuration {
        // Disappear stage - show old character or *
        let stageProgress = charProgress / AnimationConfig.shared.disappearStageDuration
        result.append(stageProgress > 0.5 ? "*" : oldChars[i])
      } else {
        // Appear stage - show * or new character
        let stageProgress =
          (charProgress - AnimationConfig.shared.disappearStageDuration)
          / AnimationConfig.shared.appearStageDuration
        result.append(stageProgress > 0.5 ? newChars[i] : "*")
      }
    }

    return String(result).trimmingCharacters(in: .whitespaces)
  }

  private func animateToFinalIP(_ finalIP: String) async {
    let duration = AnimationConfig.shared.revealAnimationDuration
    let steps = AnimationConfig.shared.revealAnimationSteps

    for i in 0...steps {
      if Task.isCancelled { return }

      let progress = Double(i) / Double(steps)
      animationState = .revealing(progress: progress)

      displayIP = generateRevealedIP(finalIP: finalIP, progress: progress)

      if i == steps {
        animationState = .completed
        displayIP = finalIP
      } else {
        try? await Task.sleep(nanoseconds: AnimationConfig.shared.revealStepDuration)
      }
    }
  }

  private func generateRandomIP() -> String {
    return (AnimationConfig.shared.minIpOctetValue..<AnimationConfig.shared.ipv4OctetCount).map {
      _ in
      String(
        Int.random(
          in: AnimationConfig.shared.randomIpMinValue...AnimationConfig.shared.randomIpMaxValue))
    }.joined(separator: ".")
  }

  private func generateRevealedIP(finalIP: String, progress: Double) -> String {
    let chars = Array(finalIP)
    let revealCount = Int(Double(chars.count) * progress)

    return String(
      chars.enumerated().map { index, char in
        if index < revealCount {
          return char
        } else if char == "." {
          return char
        } else {
          return Character(
            String(
              Int.random(
                in: AnimationConfig.shared
                  .randomDigitMinValue...AnimationConfig.shared.randomDigitMaxValue)))
        }
      })
  }
}

// MARK: - IP Display View
struct IPDisplayView: View {
  let displayIP: String
  let animationState: IPAnimationState

  var body: some View {
    HStack(spacing: 0) {
      ForEach(Array(displayIP.enumerated()), id: \.offset) { index, char in
        Text(String(char))
          .font(.montserrat(size: 14, weight: .bold))
          .foregroundColor(foregroundColor(for: index))
          .monospacedDigit()
          .frame(
            width: char == "."
              ? AnimationConfig.shared.dotCharacterWidth
              : AnimationConfig.shared.digitCharacterWidth, alignment: .center)
      }
    }
  }

  private func foregroundColor(for index: Int) -> Color {
    switch animationState {
    case .loading:
      return .white
    case .revealing(let progress):
      let revealIndex = Int(Double(displayIP.count) * progress)
      return index < revealIndex ? .white : .white.opacity(0.6)
    case .completed:
      return .white
    }
  }
}

#Preview {
  ZStack {
    Color.black
    VStack(spacing: 40) {
      AnimatedIPView()

      Text("Improved IP loading with better performance")
        .foregroundColor(.white.opacity(0.6))
        .font(.caption)
    }
  }
}
