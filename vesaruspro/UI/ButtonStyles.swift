import SwiftUI

// MARK: - Button Styles

struct PrimaryButtonStyle: ButtonStyle {
  func makeBody(configuration: Configuration) -> some View {
    configuration.label
      .font(.montserratButton)
      .foregroundColor(.white)
      .frame(maxWidth: .infinity)
      .frame(height: 40)
      .background(
        LinearGradient(
          gradient: Gradient(colors: [
            Color(hex: "5B4DFF"),
            Color(hex: "7C4AEE"),
          ]),
          startPoint: .leading,
          endPoint: .trailing
        )
      )
      .cornerRadius(16)
      .shadow(color: Color(hex: "5B4DFF").opacity(0.4), radius: 8, x: 0, y: 4)
      .scaleEffect(configuration.isPressed ? 0.95 : 1.0)
      .animation(.easeInOut(duration: 0.1), value: configuration.isPressed)
  }
}

// MARK: - Input Field Background
struct InputFieldBackground: View {
  var body: some View {
    RoundedRectangle(cornerRadius: 12)
      .fill(Color.white.opacity(0.08))
      .overlay(
        RoundedRectangle(cornerRadius: 12)
          .stroke(Color.white.opacity(0.15), lineWidth: 1)
      )
  }
}

struct LiquidGlassStyle: ViewModifier {
  let isLiquidGlassMode: Bool
  let cornerRadius: CGFloat

  init(isLiquidGlassMode: Bool, cornerRadius: CGFloat = 0) {
    self.isLiquidGlassMode = isLiquidGlassMode
    self.cornerRadius = cornerRadius
  }

  func body(content: Content) -> some View {
    content
      .background(
        Group {
          if isLiquidGlassMode {
            ZStack {
              if cornerRadius > 0 {
                RoundedRectangle(cornerRadius: cornerRadius)
                  .fill(Color.white.opacity(0.1))
                  .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: cornerRadius))

                RoundedRectangle(cornerRadius: cornerRadius)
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
              } else {
                Capsule()
                  .fill(Color.white.opacity(0.1))
                  .background(.ultraThinMaterial, in: Capsule())

                Capsule()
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
            }
            .shadow(color: Color.black.opacity(0.2), radius: 8, x: 0, y: 4)
          } else {
            if cornerRadius > 0 {
              RoundedRectangle(cornerRadius: cornerRadius)
                .fill(Color.white.opacity(0.1))
            } else {
              Capsule()
                .fill(Color.white.opacity(0.1))
            }
          }
        }
      )
  }
}

struct LiquidGlassCardStyle: ViewModifier {
  let isLiquidGlassMode: Bool
  let cornerRadius: CGFloat

  init(isLiquidGlassMode: Bool, cornerRadius: CGFloat = 24) {
    self.isLiquidGlassMode = isLiquidGlassMode
    self.cornerRadius = cornerRadius
  }

  func body(content: Content) -> some View {
    content
      .background(
        Group {
          if isLiquidGlassMode {
            ZStack {
              RoundedRectangle(cornerRadius: cornerRadius)
                .fill(Color.white.opacity(0.1))
                .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: cornerRadius))

              RoundedRectangle(cornerRadius: cornerRadius)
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
            .shadow(color: Color.black.opacity(0.2), radius: 8, x: 0, y: 4)
          } else {
            RoundedRectangle(cornerRadius: cornerRadius)
              .fill(Color.white.opacity(0.1))
          }
        }
      )
  }
}

// MARK: - View Extensions

extension View {
  func primaryButtonStyle() -> some View {
    buttonStyle(PrimaryButtonStyle())
  }

  func liquidGlass(isEnabled: Bool, cornerRadius: CGFloat = 0) -> some View {
    modifier(LiquidGlassStyle(isLiquidGlassMode: isEnabled, cornerRadius: cornerRadius))
  }

  func liquidGlassCard(isEnabled: Bool, cornerRadius: CGFloat = 24) -> some View {
    modifier(LiquidGlassCardStyle(isLiquidGlassMode: isEnabled, cornerRadius: cornerRadius))
  }
}
