import SwiftUI

extension Font {
  // Montserrat Font Family
  static func montserrat(size: CGFloat, weight: Font.Weight = .regular) -> Font {
    switch weight {
    case .bold, .heavy, .black:
      return .custom("MontserratBold", size: size)
    default:
      return .custom("Montserrat", size: size)
    }
  }

  // Convenience methods for common sizes
  static var montserratTitle: Font { .montserrat(size: 24, weight: .bold) }
  static var montserratBody: Font { .montserrat(size: 14) }
  static var montserratButton: Font { .montserrat(size: 16, weight: .bold) }
  static var montserratLarge: Font { .montserrat(size: 28, weight: .bold) }
}
