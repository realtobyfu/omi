import SwiftUI

/// Named animations for the native macOS app.
///
/// Closed set. Durations match the magic numbers already scattered through
/// `DesktopHomeView`/`SidebarView` (0.15 / 0.2 / 0.3), so adopting a token is
/// visually a no-op while removing the inline literals.
///
/// Motion is reserved for user-caused state flips (check, commit, dismiss,
/// resolve, hover). Navigation and section switches stay instant.
enum OmiMotion {
  static let fast: Double = 0.15
  static let standard: Double = 0.2
  static let slow: Double = 0.3

  static let hover = Animation.easeInOut(duration: fast)
  static let nav = Animation.easeInOut(duration: standard)
  static let overlay = Animation.easeInOut(duration: slow)
  static let springy = Animation.spring(response: 0.32, dampingFraction: 0.82)
}
