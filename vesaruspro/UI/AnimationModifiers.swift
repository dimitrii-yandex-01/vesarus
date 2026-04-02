import SwiftUI

// MARK: - Toggle Animation Modifier

struct ToggleAnimationModifier: ViewModifier {
  let isConnected: Bool

  func body(content: Content) -> some View {
    content
      .animation(.spring(response: 0.4, dampingFraction: 0.7), value: isConnected)
  }
}

// MARK: - Wave Animation Modifier

struct WaveAnimationModifier: ViewModifier {
  func body(content: Content) -> some View {
    content
      .animation(.easeInOut(duration: 0.4), value: true)
  }
}

// MARK: - Fade Animation Modifier

struct FadeAnimationModifier: ViewModifier {
  let duration: Double

  init(duration: Double = 0.3) {
    self.duration = duration
  }

  func body(content: Content) -> some View {
    content
      .animation(.easeInOut(duration: duration), value: true)
  }
}

// MARK: - Scale Animation Modifier

struct ScaleAnimationModifier: ViewModifier {
  let isPressed: Bool
  let scale: CGFloat

  init(isPressed: Bool, scale: CGFloat = 0.95) {
    self.isPressed = isPressed
    self.scale = scale
  }

  func body(content: Content) -> some View {
    content
      .scaleEffect(isPressed ? scale : 1.0)
      .animation(.easeInOut(duration: 0.1), value: isPressed)
  }
}

// MARK: - Spring Animation Modifier

struct SpringAnimationModifier: ViewModifier {
  let trigger: Bool
  let response: Double
  let dampingFraction: Double

  init(trigger: Bool, response: Double = 0.4, dampingFraction: Double = 0.7) {
    self.trigger = trigger
    self.response = response
    self.dampingFraction = dampingFraction
  }

  func body(content: Content) -> some View {
    content
      .animation(.spring(response: response, dampingFraction: dampingFraction), value: trigger)
  }
}

// MARK: - View Extensions

extension View {
  func toggleAnimation(isConnected: Bool) -> some View {
    modifier(ToggleAnimationModifier(isConnected: isConnected))
  }

  func waveAnimation() -> some View {
    modifier(WaveAnimationModifier())
  }

  func fadeAnimation(duration: Double = 0.3) -> some View {
    modifier(FadeAnimationModifier(duration: duration))
  }

  func scaleAnimation(isPressed: Bool, scale: CGFloat = 0.95) -> some View {
    modifier(ScaleAnimationModifier(isPressed: isPressed, scale: scale))
  }

  func springAnimation(trigger: Bool, response: Double = 0.4, dampingFraction: Double = 0.7)
    -> some View
  {
    modifier(
      SpringAnimationModifier(
        trigger: trigger, response: response, dampingFraction: dampingFraction))
  }
}
