import SwiftUI
import AppKit

/// User-selectable appearance preference for the app.
///
/// `system` follows the macOS appearance; `light`/`dark` force a scheme. The raw value
/// is persisted via `@AppStorage(AppAppearance.storageKey)`.
enum AppAppearance: String, CaseIterable, Identifiable {
  case system
  case light
  case dark

  var id: String { rawValue }

  /// UserDefaults key shared by every `@AppStorage` binding to this preference.
  static let storageKey = "appAppearancePreference"

  var label: String {
    switch self {
    case .system: return "Auto"
    case .light: return "Light"
    case .dark: return "Dark"
    }
  }

  var systemImage: String {
    switch self {
    case .system: return "circle.lefthalf.filled"
    case .light: return "sun.max"
    case .dark: return "moon"
    }
  }

  /// The SwiftUI scheme to force, or `nil` to follow the system.
  var colorScheme: ColorScheme? {
    switch self {
    case .system: return nil
    case .light: return .light
    case .dark: return .dark
    }
  }

  /// The `NSAppearance` to apply to an `NSWindow`/`NSApp`, or `nil` to follow the system.
  var nsAppearance: NSAppearance? {
    switch self {
    case .system: return nil
    case .light: return NSAppearance(named: .aqua)
    case .dark: return NSAppearance(named: .darkAqua)
    }
  }

  /// Reads the currently stored preference (defaults to `.system`).
  static var current: AppAppearance {
    let raw = UserDefaults.standard.string(forKey: storageKey)
    return raw.flatMap(AppAppearance.init(rawValue:)) ?? .system
  }
}
