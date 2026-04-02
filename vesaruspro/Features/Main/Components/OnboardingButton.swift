import SwiftUI

struct OnboardingButton: View {
  let isLiquidGlassMode: Bool
  let action: () -> Void

  var body: some View {
    Button(action: action) {
      Image(systemName: "questionmark.circle.fill")
        .foregroundColor(.white)
        .font(.system(size: 20, weight: .medium))
        .frame(width: 44, height: 44)
        .background(
          Group {
            if isLiquidGlassMode {
              ZStack {
                Circle()
                  .fill(Color.white.opacity(0.1))
                  .background(.ultraThinMaterial, in: Circle())

                Circle()
                  .strokeBorder(
                    LinearGradient(
                      stops: [
                        .init(color: .white.opacity(0.5), location: 0),
                        .init(color: .white.opacity(0.2), location: 0.4),
                        .init(color: .white.opacity(0.1), location: 0.6),
                        .init(color: .white.opacity(0.4), location: 1),
                      ],
                      startPoint: .topLeading,
                      endPoint: .bottomTrailing
                    ),
                    lineWidth: 1
                  )
              }
            } else {
              Circle()
                .fill(Color.white.opacity(0.1))
            }
          }
        )
    }
    .buttonStyle(.plain)
    .help("show_onboarding".localized)
  }
}

#Preview {
  OnboardingButton(isLiquidGlassMode: true, action: {})
    .padding()
    .background(Color.blue.gradient)
}
