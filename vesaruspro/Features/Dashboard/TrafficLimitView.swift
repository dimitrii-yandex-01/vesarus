import Combine
import SwiftUI

struct TrafficLimitView: View {
  private let trafficStatsService = TrafficStatsService.shared
  @State private var trafficStats: TrafficStats?
  @State private var isLoading = false
  @State private var errorMessage: String?

  let regionCode: String?
  let isTrafficLimited: Bool

  private let refreshTimer = Timer.publish(every: 30, on: .main, in: .common).autoconnect()

  var body: some View {
    if isTrafficLimited {
      VStack(spacing: 12) {
        headerView

        if isLoading && trafficStats == nil {
          loadingView
        } else if let stats = trafficStats {
          statsView(stats)
        } else if let error = errorMessage {
          errorView(error)
        }
      }
      .padding(.vertical, 16)
      .padding(.horizontal, 20)
      .background(
        RoundedRectangle(cornerRadius: 16)
          .fill(Color.white.opacity(0.1))
      )
      .onAppear {
        loadTrafficStats()
      }
      .onReceive(refreshTimer) { _ in
        loadTrafficStats()
      }
    }
  }

  private var headerView: some View {
    HStack {
      Image(systemName: "chart.bar.fill")
        .foregroundColor(.white.opacity(0.8))

      Text("traffic_usage".localizedDynamic)
        .font(.montserrat(size: 16, weight: .semibold))
        .foregroundColor(.white)

      Spacer()

      Button(action: loadTrafficStats) {
        Image(systemName: "arrow.clockwise")
          .foregroundColor(.white.opacity(0.8))
          .font(.system(size: 14))
      }
      .disabled(isLoading)
    }
  }

  private var loadingView: some View {
    HStack {
      ProgressView()
        .scaleEffect(0.8)

      Text("loading_traffic_stats".localizedDynamic)
        .font(.montserrat(size: 14))
        .foregroundColor(.white.opacity(0.7))
    }
    .padding(.vertical, 8)
  }

  private func statsView(_ stats: TrafficStats) -> some View {
    VStack(spacing: 12) {
      // Usage progress bar
      VStack(alignment: .leading, spacing: 6) {
        HStack {
          Text("used_of_limit".localizedDynamic)
            .font(.montserrat(size: 12))
            .foregroundColor(.white)

          Spacer()

          Text(
            "\(trafficStatsService.formatBytes(stats.totalBytes)) / \(trafficStatsService.formatBytes(stats.limit))"
          )
          .font(.montserrat(size: 12, weight: .medium))
          .foregroundColor(.white)
        }

        // Progress bar with gradient
        GeometryReader { geometry in
          ZStack(alignment: .leading) {
            RoundedRectangle(cornerRadius: 4)
              .fill(Color.white.opacity(0.2))
              .frame(height: 8)

            RoundedRectangle(cornerRadius: 4)
              .fill(
                LinearGradient(
                  gradient: Gradient(colors: [.green, .yellow, .red]),
                  startPoint: .leading,
                  endPoint: .trailing
                )
              )
              .frame(
                width: geometry.size.width * CGFloat(min(stats.usagePercentage, 1.0)), height: 8)
          }
        }
        .frame(height: 8)

        HStack {
          Spacer()

          if stats.remainingBytes > 0 {
            Text(
              "remaining_traffic".localizedDynamic
                + ": \(trafficStatsService.formatBytes(stats.remainingBytes))"
            )
            .font(.montserrat(size: 11))
            .foregroundColor(.white)
          } else {
            Text("limit_exceeded".localizedDynamic)
              .font(.montserrat(size: 11, weight: .medium))
              .foregroundColor(.red)
          }
        }
      }

      // Details
      HStack {
        trafficDetailView("download".localizedDynamic, stats.rxBytes, "arrow.down.circle.fill")

        Spacer()

        trafficDetailView("upload".localizedDynamic, stats.txBytes, "arrow.up.circle.fill")
      }

      // Warning if limit is close or exceeded
      if stats.usagePercentage >= 0.9 {
        warningView(stats)
      }
    }
  }

  private func trafficDetailView(_ title: String, _ bytes: Int64, _ iconName: String) -> VStack<
    TupleView<(some View, some View)>
  > {
    VStack(spacing: 4) {
      HStack(spacing: 4) {
        Image(systemName: iconName)
          .font(.system(size: 12))
          .foregroundColor(.white)

        Text(title)
          .font(.montserrat(size: 11))
          .foregroundColor(.white)
      }

      Text(trafficStatsService.formatBytes(bytes))
        .font(.montserrat(size: 13, weight: .medium))
        .foregroundColor(.white)
    }
  }

  private func warningView(_ stats: TrafficStats) -> some View {
    HStack(spacing: 8) {
      Image(
        systemName: stats.isLimitExceeded
          ? "exclamationmark.triangle.fill" : "exclamationmark.circle.fill"
      )
      .foregroundColor(stats.isLimitExceeded ? .red : .orange)
      .font(.system(size: 14))

      Text(
        stats.isLimitExceeded
          ? "traffic_limit_exceeded_message".localizedDynamic
          : "traffic_limit_warning_message".localizedDynamic
      )
      .font(.montserrat(size: 11))
      .foregroundColor(.white.opacity(0.8))

      Spacer()
    }
    .padding(.horizontal, 12)
    .padding(.vertical, 8)
    .background(
      RoundedRectangle(cornerRadius: 8)
        .fill((stats.isLimitExceeded ? Color.red : Color.orange).opacity(0.2))
    )
  }

  private func errorView(_ error: String) -> some View {
    HStack {
      Image(systemName: "exclamationmark.circle")
        .foregroundColor(.red.opacity(0.8))

      Text(error)
        .font(.montserrat(size: 12))
        .foregroundColor(.white.opacity(0.7))
        .multilineTextAlignment(.leading)

      Spacer()
    }
    .padding(.vertical, 8)
  }

  private func usageColor(_ percentage: Double) -> Color {
    if percentage >= 1.0 {
      return .red
    } else if percentage >= 0.9 {
      return .orange
    } else if percentage >= 0.7 {
      return .yellow
    } else {
      return .green
    }
  }

  private func loadTrafficStats() {
    guard let regionCode = regionCode else { return }

    isLoading = true
    errorMessage = nil

    Task {
      do {
        let stats = try await trafficStatsService.fetchTrafficStats(for: regionCode)

        await MainActor.run {
          self.trafficStats = stats
          self.isLoading = false
        }
      } catch {
        await MainActor.run {
          self.errorMessage = error.localizedDescription
          self.isLoading = false
        }
      }
    }
  }
}

// MARK: - Preview

#Preview {
  ZStack {
    Color.black

    VStack(spacing: 20) {
      TrafficLimitView(
        regionCode: "US",
        isTrafficLimited: true
      )

      TrafficLimitView(
        regionCode: nil,
        isTrafficLimited: false
      )
    }
    .padding()
  }
}
