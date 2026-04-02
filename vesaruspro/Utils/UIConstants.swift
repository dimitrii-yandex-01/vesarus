import Foundation

// MARK: - UI Constants

struct UIConstants {

  // MARK: - Toggle Switch
  struct ToggleSwitch {
    static let trackWidth: CGFloat = 110
    static let trackHeight: CGFloat = 60
    static let thumbSize: CGFloat = 52
    static let thumbPadding: CGFloat = 4
    static let cornerRadius: CGFloat = 35
  }

  // MARK: - Buttons
  struct Button {
    static let height: CGFloat = 40
    static let cornerRadius: CGFloat = 16
    static let horizontalPadding: CGFloat = 16
    static let verticalPadding: CGFloat = 10
  }

  // MARK: - Cards
  struct Card {
    static let cornerRadius: CGFloat = 24
    static let padding: CGFloat = 12
    static let horizontalMargin: CGFloat = 20
    static let bottomMargin: CGFloat = 30
  }

  // MARK: - Icons
  struct Icon {
    static let flagSize: CGFloat = 28
    static let systemIconSize: CGFloat = 18
    static let largeIconSize: CGFloat = 50
    static let waveIconSize: CGFloat = 70
  }

  // MARK: - Badge
  struct Badge {
    static let size: CGFloat = 24
    static let offsetX: CGFloat = 8
    static let offsetY: CGFloat = -8
  }

  // MARK: - Wave Animation
  struct WaveAnimation {
    static let outerCircleSize: CGFloat = 80
    static let middleCircleSize: CGFloat = 60
    static let innerCircleSize: CGFloat = 40
    static let centerIconSize: CGFloat = 70

    struct LineWidth {
      static let outer: CGFloat = 3
      static let middle: CGFloat = 2.5
      static let inner: CGFloat = 2
    }

    struct ScaleEffect {
      static let outerMax: CGFloat = 2.0
      static let outerMin: CGFloat = 1.0
      static let middleMax: CGFloat = 1.6
      static let middleMin: CGFloat = 0.9
      static let innerMax: CGFloat = 1.2
      static let innerMin: CGFloat = 0.8
    }
  }

  // MARK: - Spacing
  struct Spacing {
    static let topBarTop: CGFloat = 20
    static let topBarHorizontal: CGFloat = 20
    static let buttonSpacing: CGFloat = 12
    static let contentSpacing: CGFloat = 20
    static let sectionSpacing: CGFloat = 40
  }

  // MARK: - Shadow
  struct Shadow {
    static let radius: CGFloat = 8
    static let x: CGFloat = 0
    static let y: CGFloat = 4
    static let opacity: Double = 0.2

    struct Button {
      static let radius: CGFloat = 8
      static let primaryColor = "5B4DFF"
      static let opacity: Double = 0.4
    }
  }

  // MARK: - Animation Timing
  struct AnimationTiming {
    static let quick: Double = 0.1
    static let standard: Double = 0.3
    static let smooth: Double = 0.4
    static let wave: Double = 0.4

    struct Delay {
      static let short: UInt64 = 1_000_000_000  // 1 second
      static let medium: UInt64 = 1_500_000_000  // 1.5 seconds
      static let long: UInt64 = 2_000_000_000  // 2 seconds
    }

    struct Spring {
      static let response: Double = 0.4
      static let dampingFraction: Double = 0.7
    }
  }

  // MARK: - Opacity
  struct Opacity {
    static let disabled: Double = 0.5
    static let secondary: Double = 0.6
    static let tertiary: Double = 0.7
    static let overlay: Double = 0.1

    struct Glass {
      static let background: Double = 0.1
      static let border: [Double] = [0.5, 0.2, 0.1, 0.4]
    }
  }
}
