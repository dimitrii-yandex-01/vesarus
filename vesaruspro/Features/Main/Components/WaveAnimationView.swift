import SwiftUI

struct WaveAnimationView: View {
  let isVisible: Bool
  let message: String

  var body: some View {
    ZStack {
      Color.black.opacity(0.1)
        .ignoresSafeArea()

      VStack {
        Spacer()

        ZStack {
          WaveCircle(
            size: 80,
            lineWidth: 3,
            scaleEffect: isVisible ? 2.0 : 1.0,
            opacity: isVisible ? 0 : 1,
            colors: [
              AppColors.primary.opacity(0.8),
              AppColors.primary.opacity(0.4),
              AppColors.primary.opacity(0),
            ]
          )

          WaveCircle(
            size: 60,
            lineWidth: 2.5,
            scaleEffect: isVisible ? 1.6 : 0.9,
            opacity: isVisible ? 0 : 0.9,
            colors: [
              AppColors.primary.opacity(0.7),
              AppColors.primary.opacity(0),
            ]
          )

          WaveCircle(
            size: 40,
            lineWidth: 2,
            scaleEffect: isVisible ? 1.2 : 0.8,
            opacity: isVisible ? 0 : 0.8,
            colors: [
              AppColors.primary.opacity(0.6),
              AppColors.primary.opacity(0.2),
            ]
          )

          CenterContent(message: message)
        }

        Spacer()
      }
    }
    .transition(.opacity)
    .zIndex(3)
  }
}

struct WaveCircle: View {
  let size: CGFloat
  let lineWidth: CGFloat
  let scaleEffect: CGFloat
  let opacity: Double
  let colors: [Color]

  var body: some View {
    Circle()
      .stroke(
        LinearGradient(
          gradient: Gradient(colors: colors),
          startPoint: .center,
          endPoint: .top
        ),
        lineWidth: lineWidth
      )
      .frame(width: size, height: size)
      .scaleEffect(scaleEffect)
      .opacity(opacity)
      .waveAnimation()
  }
}

struct CenterContent: View {
  let message: String

  var body: some View {
    VStack(spacing: 12) {
      Circle()
        .fill(AppColors.primary)
        .frame(width: 70, height: 70)
        .overlay(
          Image(systemName: "checkmark")
            .font(.system(size: 28, weight: .bold))
            .foregroundColor(.white)
        )

      Text(message)
        .font(.system(size: 14, weight: .medium))
        .foregroundColor(.white)
    }
  }
}

#Preview("Wave Animation") {
  WaveAnimationView(
    isVisible: true,
    message: "Server changed successfully"
  )
  .frame(width: 393, height: 852)
}
