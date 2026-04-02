import SwiftUI

// MARK: - App Color Scheme

/// Central app color palette
struct AppColors {
  // MARK: - Primary Colors
  static let primary = Color(red: 147 / 255, green: 112 / 255, blue: 219 / 255)  // #9370DB
  static let primaryVariant = Color(red: 75 / 255, green: 0 / 255, blue: 130 / 255)  // #4B0082
  static let onPrimary = Color.white

  // MARK: - Secondary Colors
  static let secondary = Color(red: 101 / 255, green: 81 / 255, blue: 174 / 255)  // #6551AE
  static let onSecondary = Color.white

  // MARK: - Background Colors
  static let background = Color(red: 19 / 255, green: 18 / 255, blue: 50 / 255)  // #131232
  static let backgroundVariant = Color(red: 39 / 255, green: 36 / 255, blue: 89 / 255)  // #272459
  static let onBackground = Color.white
  static let onBackgroundVariant = Color(
    red: 255 / 255, green: 255 / 255, blue: 255 / 255, opacity: 0.6)

  // MARK: - Decorative Elements
  static let backgroundCirclePurple = Color(red: 101 / 255, green: 66 / 255, blue: 166 / 255)  // #6542A6
  static let backgroundCircleWhitePurple = Color(red: 132 / 255, green: 136 / 255, blue: 200 / 255)  // #8488C8
  static let backgroundCircleBlue = Color(red: 52 / 255, green: 34 / 255, blue: 146 / 255)  // #342292

  // MARK: - Surface & UI Colors
  static let surface = Color(red: 32 / 255, green: 27 / 255, blue: 67 / 255)  // #201B43
  static let onSurface = Color.white
  static let disabled = Color(red: 41 / 255, green: 39 / 255, blue: 64 / 255)  // #292740
  static let onDisabled = Color(red: 255 / 255, green: 255 / 255, blue: 255 / 255, opacity: 0.5)
  static let error = Color.red
  static let onError = Color.white
  static let white = Color.white
  static let grey = Color.gray
  static let shadow = Color.black.opacity(0.3)

  // MARK: - Effects & Text
  static let shimmerBase = Color.white.opacity(0.3)
  static let shimmerHighlight = Color(red: 39 / 255, green: 36 / 255, blue: 89 / 255, opacity: 0.5)
  static let secondaryText = Color.white.opacity(0.7)

  // MARK: - Gradients
  static let mainGradient = LinearGradient(
    gradient: Gradient(colors: [
      Color(red: 80 / 255, green: 50 / 255, blue: 140 / 255),
      Color(red: 40 / 255, green: 20 / 255, blue: 100 / 255),
    ]),
    startPoint: .top,
    endPoint: .bottom
  )

  static let modalGradient = LinearGradient(
    gradient: Gradient(colors: [
      Color(red: 70 / 255, green: 40 / 255, blue: 130 / 255),
      Color(red: 40 / 255, green: 20 / 255, blue: 100 / 255),
    ]),
    startPoint: .top,
    endPoint: .bottom
  )
}

// MARK: - App Background View

struct AppBackground: View {
  var body: some View {
    AppColors.mainGradient
      .ignoresSafeArea()
  }
}

// MARK: - Background Modifier

struct AppBackgroundModifier: ViewModifier {
  func body(content: Content) -> some View {
    ZStack {
      AppColors.mainGradient
        .ignoresSafeArea()
      content
    }
  }
}

extension View {
  func appBackground() -> some View {
    modifier(AppBackgroundModifier())
  }
}
