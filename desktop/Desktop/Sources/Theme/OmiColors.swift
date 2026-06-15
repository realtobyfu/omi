import SwiftUI

/// Shared adaptive palette for the native macOS app.
///
/// Each token resolves to a light or dark value at draw time based on the view's
/// effective `NSAppearance` (see `Color.omiDynamic`). The `dark:` values preserve the
/// original dark-only palette, so dark mode is unchanged; the `light:` values are the
/// new light ramp. Because the *definitions* adapt, the 200+ existing `OmiColors.xxx`
/// call sites need no changes to gain light-mode support.
///
/// Keep this aligned with the stronger parts of the older Flutter desktop styling:
/// neutral surfaces, restrained borders, and a purple accent without neon overload.
enum OmiColors {
  // MARK: - Background Colors
  static let backgroundPrimary = Color.omiDynamic(light: 0xF4F4F7, dark: 0x0F0F0F)
  static let backgroundSecondary = Color.omiDynamic(light: 0xFFFFFF, dark: 0x1A1A1A)
  static let backgroundTertiary = Color.omiDynamic(light: 0xEDEDF0, dark: 0x252525)
  static let backgroundQuaternary = Color.omiDynamic(light: 0xDFDEE6, dark: 0x35343B)
  static let backgroundRaised = Color.omiDynamic(light: 0xF1F0F5, dark: 0x1F1F25)

  // MARK: - Border Colors
  static let border = Color.omiDynamic(light: 0xD9D8E0, dark: 0x3A3940)

  // MARK: - Accent System
  static let purplePrimary = Color.omiDynamic(light: 0x7C3AED, dark: 0x8B5CF6)
  static let purpleSecondary = Color.omiDynamic(light: 0x9333EA, dark: 0xA855F7)
  static let purpleAccent = Color.omiDynamic(light: 0x6D28D9, dark: 0x7C3AED)
  static let purpleLight = Color.omiDynamic(light: 0xC026D3, dark: 0xD946EF)

  // MARK: - Text Colors
  static let textPrimary = Color.omiDynamic(light: 0x18181B, dark: 0xFFFFFF)
  static let textSecondary = Color.omiDynamic(light: 0x3F3F46, dark: 0xE5E5E5)
  static let textTertiary = Color.omiDynamic(light: 0x6B6B73, dark: 0xB0B0B0)
  static let textQuaternary = Color.omiDynamic(light: 0x8E8E96, dark: 0x888888)

  // MARK: - Status Colors
  static let success = Color.omiDynamic(light: 0x059669, dark: 0x10B981)  // Green
  static let warning = Color.omiDynamic(light: 0xD97706, dark: 0xF59E0B)  // Amber
  static let error = Color.omiDynamic(light: 0xDC2626, dark: 0xEF4444)  // Red
  static let info = Color.omiDynamic(light: 0x2563EB, dark: 0x3B82F6)  // Blue
  static let amber = Color.omiDynamic(light: 0xD97706, dark: 0xF59E0B)  // Same as warning, for starred items

  // MARK: - Mac Window Button Colors
  static let windowButtonClose = Color(hex: 0xFF5F57)
  static let windowButtonMinimize = Color(hex: 0xFFBD2E)
  static let windowButtonMaximize = Color(hex: 0x28CA42)

  // MARK: - Speaker Colors (for transcript bubbles)
  static let speakerColors: [Color] = [
    Color(hex: 0x2D3748),  // Dark blue-gray
    Color(hex: 0x1E3A5F),  // Navy
    Color(hex: 0x2D4A3E),  // Dark teal
    Color(hex: 0x4A3728),  // Dark brown
    Color(hex: 0x3D2E4A),  // Dark purple
    Color(hex: 0x4A3A2D),  // Dark amber
  ]

  /// User bubble color: richer than the page chrome, softer than a flat primary fill.
  static let userBubble = Color(hex: 0x43389F)

  // MARK: - Glass Sheen (liquid-glass highlights)
  /// White highlight layered over blur to give the "liquid" top-lit sheen.
  /// Adaptive: a clean frost in light, a top-lit rim in dark. Opacity is applied
  /// at the use site (see `OmiGlass`).
  static let glassSheen = Color.omiDynamic(light: 0xFFFFFF, dark: 0xFFFFFF)
  static let glassEdgeHi = Color.omiDynamic(light: 0xFFFFFF, dark: 0xFFFFFF)

  // MARK: - Gradients
  static let purpleGradient = LinearGradient(
    colors: [purplePrimary, purpleAccent],
    startPoint: .topLeading,
    endPoint: .bottomTrailing
  )

  static let purpleLightGradient = LinearGradient(
    colors: [purpleSecondary, purpleLight],
    startPoint: .topLeading,
    endPoint: .bottomTrailing
  )
}

// MARK: - Color Extension for Hex
extension Color {
  /// A color that resolves to `light` or `dark` based on the view's effective
  /// `NSAppearance` at draw time. This is what makes the `OmiColors` tokens
  /// adapt to Light/Dark without editing call sites.
  static func omiDynamic(light: UInt, dark: UInt) -> Color {
    Color(nsColor: NSColor(name: nil) { appearance in
      let isDark = appearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua
      return NSColor(hex: isDark ? dark : light)
    })
  }

  init(hex: UInt, alpha: Double = 1.0) {
    self.init(
      .sRGB,
      red: Double((hex >> 16) & 0xFF) / 255.0,
      green: Double((hex >> 8) & 0xFF) / 255.0,
      blue: Double(hex & 0xFF) / 255.0,
      opacity: alpha
    )
  }

  /// Initialize from a hex string like "#6B7280" or "6B7280"
  init?(hex hexString: String) {
    var cleanedString = hexString.trimmingCharacters(in: .whitespacesAndNewlines)
    cleanedString = cleanedString.replacingOccurrences(of: "#", with: "")

    guard cleanedString.count == 6,
      let hexValue = UInt(cleanedString, radix: 16)
    else {
      return nil
    }

    self.init(hex: hexValue)
  }
}

// MARK: - NSColor Hex Helper (backs Color.omiDynamic)
extension NSColor {
  convenience init(hex: UInt, alpha: CGFloat = 1.0) {
    self.init(
      srgbRed: CGFloat((hex >> 16) & 0xFF) / 255.0,
      green: CGFloat((hex >> 8) & 0xFF) / 255.0,
      blue: CGFloat(hex & 0xFF) / 255.0,
      alpha: alpha
    )
  }
}
