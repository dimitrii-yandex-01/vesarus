import SwiftUI

struct LiquidButton<Content: View>: View {
  let action: () -> Void
  let content: () -> Content
  let cornerRadius: CGFloat

  @AppStorage("isLiquidGlassMode") private var isLiquidMode: Bool = true

  // CSS Variables
  private let cGlass = Color(hex: "bbbbbc")
  private let cLight = Color.white
  private let cDark = Color.black

  init(
    cornerRadius: CGFloat = 12, action: @escaping () -> Void,
    @ViewBuilder content: @escaping () -> Content
  ) {
    self.cornerRadius = cornerRadius
    self.action = action
    self.content = content
  }

  var body: some View {
    Button(action: action) {
      if isLiquidMode {
        // Content with Liquid Background
        content()
          .background(
            LiquidButtonBackground(
              cornerRadius: cornerRadius, cGlass: cGlass, cLight: cLight, cDark: cDark)
          )
      } else {
        // Standard Background
        content()
          .background(Color.white.opacity(0.1))
          .cornerRadius(cornerRadius)
          .overlay(
            RoundedRectangle(cornerRadius: cornerRadius)
              .stroke(Color.white.opacity(0.1), lineWidth: 1)
          )
      }
    }
    .buttonStyle(.plain)
  }
}

struct LiquidButtonBackground: View {
  let cornerRadius: CGFloat
  let cGlass: Color
  let cLight: Color
  let cDark: Color

  init(cornerRadius: CGFloat = 16, cGlass: Color, cLight: Color, cDark: Color) {
    self.cornerRadius = cornerRadius
    self.cGlass = cGlass
    self.cLight = cLight
    self.cDark = cDark
  }

  var body: some View {
    ZStack {
      // Base Material
      RoundedRectangle(cornerRadius: cornerRadius)
        .fill(Color.white.opacity(0.2))
        .background(.thinMaterial, in: RoundedRectangle(cornerRadius: cornerRadius))

      // 1. inset 0 0 0 1px (Light 10%)
      RoundedRectangle(cornerRadius: cornerRadius).stroke(cLight.opacity(0.1), lineWidth: 1)

      // 2. inset 1.8px 3px 0px -2px (Light 90%) - Top Left Highlight
      RoundedRectangle(cornerRadius: cornerRadius)
        .strokeBorder(
          LinearGradient(
            stops: [
              .init(color: cLight.opacity(0.9), location: 0.1),
              .init(color: .clear, location: 0.4),
            ],
            startPoint: .topLeading,
            endPoint: .bottomTrailing
          ),
          lineWidth: 2
        )
        .padding(1)

      // 3. inset -2px -2px 0px -2px (Light 80%) - Bottom Right Highlight
      RoundedRectangle(cornerRadius: cornerRadius)
        .strokeBorder(
          LinearGradient(
            stops: [
              .init(color: .clear, location: 0.6),
              .init(color: cLight.opacity(0.8), location: 0.9),
            ],
            startPoint: .topLeading,
            endPoint: .bottomTrailing
          ),
          lineWidth: 2
        )
        .padding(1)

      // 4. inset -3px -8px 1px -6px (Light 60%) - Bottom Edge
      RoundedRectangle(cornerRadius: cornerRadius)
        .strokeBorder(
          LinearGradient(
            stops: [
              .init(color: .clear, location: 0.8),
              .init(color: cLight.opacity(0.6), location: 1.0),
            ],
            startPoint: .top,
            endPoint: .bottom
          ),
          lineWidth: 3
        )
        .padding(1)

      // Top Inner Shadow
      RoundedRectangle(cornerRadius: cornerRadius)
        .strokeBorder(
          LinearGradient(
            stops: [
              .init(color: cDark.opacity(0.2), location: 0.0),
              .init(color: .clear, location: 0.3),
            ],
            startPoint: .top,
            endPoint: .bottom
          ),
          lineWidth: 4
        )
        .blur(radius: 2)

      // Bottom Inner Shadow
      RoundedRectangle(cornerRadius: cornerRadius)
        .strokeBorder(
          LinearGradient(
            stops: [
              .init(color: .clear, location: 0.7),
              .init(color: cDark.opacity(0.1), location: 1.0),
            ],
            startPoint: .top,
            endPoint: .bottom
          ),
          lineWidth: 4
        )
        .blur(radius: 1)
    }
    // Drop Shadows
    .shadow(color: cDark.opacity(0.1), radius: 5, x: 0, y: 1)
    .shadow(color: cDark.opacity(0.08), radius: 16, x: 0, y: 6)
  }
}
