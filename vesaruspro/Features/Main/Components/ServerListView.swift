import SwiftUI

struct ServerListView: View {
  @Binding var isPresented: Bool
  @StateObject var regionManager = RegionServerManager.shared
  let onServerSelected: (Region) -> Void
  @AppStorage("isLiquidGlassMode") private var isLiquidGlassMode: Bool = true

  var body: some View {
    VStack(spacing: UIConstants.Spacing.contentSpacing) {
      HStack {
        Text("select_server_title".localized)
          .font(.montserrat(size: 20, weight: .bold))
          .foregroundColor(.white)

        Spacer()

        Button(action: {
          withAnimation {
            isPresented = false
          }
        }) {
          Image(systemName: "xmark")
            .foregroundColor(.white.opacity(UIConstants.Opacity.secondary))
            .padding(8)
            .background(Color.white.opacity(UIConstants.Opacity.overlay))
            .clipShape(Circle())
        }
        .buttonStyle(.plain)
      }
      .padding(.horizontal, UIConstants.Spacing.topBarHorizontal)
      .padding(.top, UIConstants.Spacing.topBarHorizontal)

      ScrollView {
        VStack(spacing: UIConstants.Spacing.buttonSpacing) {
          if regionManager.isLoading {
            ProgressView("loading".localized)
              .foregroundColor(.white)
              .padding()
          } else if regionManager.regions.isEmpty {
            Text("no_servers_available".localized)
              .foregroundColor(.white.opacity(UIConstants.Opacity.secondary))
              .padding()
          } else {
            ForEach(regionManager.regions) { region in
              ServerListRowView(
                region: region,
                isSelected: regionManager.selectedRegion?.id == region.id,
                isLiquidGlassMode: isLiquidGlassMode,
                onTap: { onServerSelected(region) }
              )
            }
          }
        }
        .padding(.horizontal, UIConstants.Spacing.topBarHorizontal)
        .padding(.bottom, UIConstants.Spacing.topBarHorizontal)
      }
      .frame(maxHeight: 400)
    }
    .frame(width: 420)
    .liquidGlassCard(isEnabled: isLiquidGlassMode, cornerRadius: 28)
    .shadow(color: Color.black.opacity(0.4), radius: 20, x: 0, y: 10)
  }
}

struct ServerListRowView: View {
  let region: Region
  let isSelected: Bool
  let isLiquidGlassMode: Bool
  let onTap: () -> Void

  var body: some View {
    Button(action: onTap) {
      HStack(spacing: 16) {
        FlagImageView(region: region)
          .frame(width: UIConstants.Icon.flagSize, height: UIConstants.Icon.flagSize)

        Text(region.localizedName())
          .font(.montserrat(size: 16, weight: .medium))
          .foregroundColor(.white)

        Spacer()

        if isSelected {
          Image(systemName: "checkmark.circle.fill")
            .font(.system(size: 20))
            .foregroundColor(.white)
            .shadow(color: .white.opacity(0.5), radius: 5)
        }
      }
      .padding(16)
      .background(
        RoundedRectangle(cornerRadius: 16)
          .fill(isSelected ? Color.white.opacity(0.15) : Color.white.opacity(0.05))
          .overlay(
            isLiquidGlassMode
              ? RoundedRectangle(cornerRadius: 16)
                .strokeBorder(
                  LinearGradient(
                    colors: [
                      .white.opacity(isSelected ? 0.4 : 0.2),
                      .white.opacity(isSelected ? 0.1 : 0.05),
                    ],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                  ),
                  lineWidth: 1
                ) : nil
          )
      )
    }
    .buttonStyle(.plain)
  }
}

#Preview("Server List") {
  ServerListView(
    isPresented: .constant(true),
    onServerSelected: { _ in }
  )
  .frame(width: 393, height: 600)
}
