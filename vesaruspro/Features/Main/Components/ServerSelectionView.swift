import SwiftUI

struct ServerSelectionView: View {
  @StateObject var regionManager = RegionServerManager.shared
  @StateObject private var trafficLimitManager = TrafficLimitManager.shared
  @AppStorage("isLiquidGlassMode") private var isLiquidGlassMode: Bool = true

  let onChangeServer: () -> Void

  var body: some View {
    VStack(spacing: 12) {
      // Server selection row
      HStack {
        FlagImageView(region: regionManager.selectedRegion)

        ServerNameText(region: regionManager.selectedRegion)

        Spacer()

        Button(action: onChangeServer) {
          Text("change_server".localized)
            .font(.system(size: 13))
            .foregroundColor(.white.opacity(0.8))
        }
        .buttonStyle(.plain)
      }

      // Traffic usage row (automatically shown when region has traffic limits)
      if let region = regionManager.selectedRegion, region.trafficLimited {
        TrafficUsageRow(
          regionCode: region.code,
          trafficStats: trafficLimitManager.currentTrafficStats
        )
      }
    }
    .padding(12)
    .liquidGlassCard(isEnabled: isLiquidGlassMode, cornerRadius: 24)
    .padding(.horizontal, 20)
    .padding(.bottom, 30)
  }
}

struct FlagImageView: View {
  let region: Region?

  var body: some View {
    Group {
      if let region = region {
        if let flagUrl = region.flagUrl, let url = URL(string: flagUrl) {
          AsyncImage(url: url) { phase in
            switch phase {
            case .empty:
              ProgressView()
                .frame(width: 28, height: 28)
            case .success(let image):
              image
                .resizable()
                .aspectRatio(contentMode: .fit)
                .frame(width: 28, height: 28)
                .clipShape(Circle())
            case .failure:
              Text(region.flagEmoji)
                .font(.system(size: 22))
                .frame(width: 28, height: 28)
            @unknown default:
              EmptyView()
            }
          }
          .frame(width: 28, height: 28)
        } else {
          Text(region.flagEmoji)
            .font(.system(size: 22))
            .frame(width: 28, height: 28)
        }
      } else {
        Image(systemName: "globe")
          .font(.system(size: 18))
          .foregroundColor(.white)
          .frame(width: 28, height: 28)
          .background(Color.white.opacity(0.1))
          .clipShape(Circle())
      }
    }
  }
}

struct ServerNameText: View {
  let region: Region?

  var body: some View {
    Group {
      if let region = region {
        Text(region.localizedName())
          .font(.system(size: 14, weight: .medium))
          .foregroundColor(.white)
      } else {
        Text("select_server".localized)
          .font(.system(size: 14, weight: .medium))
          .foregroundColor(.white.opacity(0.7))
      }
    }
  }
}

#Preview("Server Selection") {
  ServerSelectionView(onChangeServer: {})
    .frame(width: 393, height: 100)
    .background(AppColors.mainGradient)
}

// MARK: - Traffic Usage Row

struct TrafficUsageRow: View {
  let regionCode: String?
  let trafficStats: TrafficStats?
  private let trafficService = TrafficStatsService.shared

  var body: some View {
    if let stats = trafficStats {
      VStack(spacing: 6) {
        // Usage progress bar
        VStack(alignment: .leading, spacing: 14) {
          // Progress bar with gradient
          GeometryReader { geometry in
            ZStack(alignment: .leading) {
              RoundedRectangle(cornerRadius: 6)
                .fill(Color.white.opacity(0.2))
                .frame(height: 12)

              // Full-width gradient masked to remaining percentage
              LinearGradient(
                gradient: Gradient(colors: [.red, .yellow, .green]),
                startPoint: .leading,
                endPoint: .trailing
              )
              .frame(width: geometry.size.width, height: 12)
              .mask(
                HStack(spacing: 0) {
                  Spacer(minLength: 0)
                  Rectangle()
                    .frame(
                      width: max(
                        12, geometry.size.width * CGFloat(min(1.0 - stats.usagePercentage, 1.0))))
                }
              )
              .clipShape(RoundedRectangle(cornerRadius: 6))
            }
          }
          .frame(height: 12)

          HStack {
            Text(
              "\(trafficService.formatBytes(stats.totalBytes)) / \(trafficService.formatBytes(stats.limit))"
            )
            .font(.montserrat(size: 12))
            .foregroundColor(.white)

            Spacer()

            if stats.remainingBytes > 0 {
              Text(
                "\(trafficService.formatBytes(stats.remainingBytes)) \("remaining_traffic".localizedDynamic)"
              )
              .font(.montserrat(size: 12))
              .foregroundColor(.white)
            } else {
              Text("limit_exceeded".localizedDynamic)
                .font(.system(size: 10, weight: .medium))
                .foregroundColor(.red)
            }
          }
        }
      }
      .padding(.top, 2)
    }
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
}
