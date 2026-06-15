import CoreGraphics

/// 4pt spacing grid for the native macOS app.
///
/// Closed set — every value is a multiple of 4. `sm = 12` matches the app's
/// dominant 11–12pt padding so adopting the token is visually a no-op.
enum OmiSpace {
  static let xxs: CGFloat = 4
  static let xs: CGFloat = 8
  static let sm: CGFloat = 12
  static let md: CGFloat = 16
  static let lg: CGFloat = 24
  static let xl: CGFloat = 32
  static let xxl: CGFloat = 48
}
