import AppKit
import SwiftUI

/// Liquid-glass material system for the native macOS app.
///
/// Mirrors the `.omiPanel` / `.omiControlSurface` pattern in `OmiChrome.swift`:
/// a single `.omiGlass(_:)` view modifier that composes a blurred surface +
/// adaptive tint + hairline + sheen. The tint/hairline/sheen are all `OmiColors`
/// tokens, so the glass reads correctly in BOTH light and dark with no call-site
/// branching.
///
/// Floor is macOS 14. The custom `NSVisualEffectView` path works everywhere;
/// Apple's native Liquid Glass (`.glassEffect`, `GlassEffectContainer`) is used
/// only as progressive enhancement on macOS 26+, behind the same `.omiGlass` API.
///
/// Glass is for CHROME ONLY — sidebar, toolbars/headers, floating overlays, and
/// cards that float on a canvas. Dense content (transcripts, task lists, long
/// text) must stay on solid `OmiColors.background*` surfaces for legibility.

// MARK: - Shared NSVisualEffectView wrapper

/// Single source of truth for the blurred surface (also used by the floating bar).
struct VisualEffectView: NSViewRepresentable {
  var material: NSVisualEffectView.Material
  var blendingMode: NSVisualEffectView.BlendingMode
  var alphaValue: CGFloat = 1.0
  var isEmphasized: Bool = false

  func makeNSView(context: Context) -> NSVisualEffectView {
    let view = NSVisualEffectView()
    view.state = .active  // keep blurring even when the window is inactive
    apply(to: view)
    return view
  }

  func updateNSView(_ nsView: NSVisualEffectView, context: Context) {
    apply(to: nsView)
  }

  private func apply(to view: NSVisualEffectView) {
    view.material = material
    view.blendingMode = blendingMode
    view.alphaValue = alphaValue
    view.isEmphasized = isEmphasized
  }
}

// MARK: - Glass levels

/// Semantic glass roles. Each resolves a material, blending mode, radius, and a
/// set of adaptive `OmiColors` tints. Note: the main window is opaque, so every
/// in-window level uses `.withinWindow` blending — only `.barOverlay` (the
/// transparent floating-bar panel) can use `.behindWindow` desktop blur.
enum GlassLevel {
  case sidebar
  case chrome
  case panel
  case popover
  case barOverlay

  var material: NSVisualEffectView.Material {
    switch self {
    case .sidebar: return .sidebar
    case .chrome: return .headerView
    case .panel: return .hudWindow
    case .popover: return .popover
    case .barOverlay: return .hudWindow
    }
  }

  var defaultBlending: NSVisualEffectView.BlendingMode {
    switch self {
    case .barOverlay: return .behindWindow
    default: return .withinWindow
    }
  }

  var radius: CGFloat {
    switch self {
    case .sidebar: return 0
    case .chrome: return OmiChrome.sectionRadius
    case .panel: return OmiChrome.cardRadius
    case .popover: return OmiChrome.cardRadius
    case .barOverlay: return OmiChrome.controlRadius
    }
  }

  /// Adaptive tint pulled over the blur. Low opacity keeps the blur readable
  /// while lifting contrast for any short chrome text on top. Resolves light/dark
  /// automatically because the underlying tokens are `omiDynamic`.
  var tint: Color {
    switch self {
    case .sidebar: return OmiColors.backgroundPrimary.opacity(0.30)
    case .chrome: return OmiColors.backgroundSecondary.opacity(0.22)
    case .panel: return OmiColors.backgroundSecondary.opacity(0.28)
    case .popover: return OmiColors.backgroundRaised.opacity(0.35)
    case .barOverlay: return OmiColors.backgroundPrimary.opacity(0.18)
    }
  }

  var hairline: Color { OmiColors.border.opacity(0.28) }

  var showsBorder: Bool {
    switch self {
    case .sidebar: return false  // a full-rect border would hard-line the rail edge
    default: return true
    }
  }

  var shadowOpacity: Double {
    switch self {
    case .panel: return 0.12
    case .popover: return 0.18
    default: return 0.0  // full-bleed chrome/sidebar/bar carry no drop shadow
    }
  }

  var shadowRadius: CGFloat {
    switch self {
    case .popover: return 24
    default: return 16
    }
  }
}

// MARK: - Modifier

private struct OmiGlassModifier: ViewModifier {
  let level: GlassLevel
  var radius: CGFloat?
  var blending: NSVisualEffectView.BlendingMode?

  func body(content: Content) -> some View {
    let r = radius ?? level.radius
    let blend = blending ?? level.defaultBlending

    return Group {
      #if compiler(>=6.2)
        if #available(macOS 26.0, *) {
          content.glassEffect(
            .regular.tint(level.tint),
            in: RoundedRectangle(cornerRadius: r, style: .continuous)
          )
        } else {
          legacy(content, radius: r, blending: blend)
        }
      #else
        legacy(content, radius: r, blending: blend)
      #endif
    }
  }

  @ViewBuilder
  private func legacy(_ content: Content, radius: CGFloat, blending: NSVisualEffectView.BlendingMode)
    -> some View
  {
    content
      .background(glassBackground(radius: radius, blending: blending))
      .overlay(border(radius: radius))
      .shadow(color: .black.opacity(level.shadowOpacity), radius: level.shadowRadius, x: 0, y: 8)
  }

  @ViewBuilder
  private func glassBackground(radius: CGFloat, blending: NSVisualEffectView.BlendingMode)
    -> some View
  {
    let shape = RoundedRectangle(cornerRadius: radius, style: .continuous)
    if isPreview {
      // NSViewRepresentable renders empty in Xcode previews — substitute a solid
      // tinted fill so chrome previews still read correctly.
      shape.fill(OmiColors.backgroundSecondary).overlay(shape.fill(level.tint))
    } else {
      ZStack {
        VisualEffectView(material: level.material, blendingMode: blending)
        level.tint
        // "Liquid" sheen: soft top-lit highlight.
        LinearGradient(
          colors: [OmiColors.glassSheen.opacity(0.45), .clear],
          startPoint: .top,
          endPoint: .center
        )
        .blendMode(.plusLighter)
      }
      .clipShape(shape)
    }
  }

  @ViewBuilder
  private func border(radius: CGFloat) -> some View {
    if level.showsBorder {
      RoundedRectangle(cornerRadius: radius, style: .continuous)
        .strokeBorder(
          LinearGradient(
            colors: [OmiColors.glassEdgeHi.opacity(0.5), level.hairline],
            startPoint: .top,
            endPoint: .bottom
          ),
          lineWidth: 1
        )
    }
  }

  private var isPreview: Bool {
    ProcessInfo.processInfo.environment["XCODE_RUNNING_FOR_PREVIEWS"] == "1"
  }
}

extension View {
  /// Apply a semantic glass surface. Chrome only — never on list/scroll/content.
  func omiGlass(
    _ level: GlassLevel,
    radius: CGFloat? = nil,
    blending: NSVisualEffectView.BlendingMode? = nil
  ) -> some View {
    modifier(OmiGlassModifier(level: level, radius: radius, blending: blending))
  }
}

// MARK: - Container

/// Groups adjacent glass surfaces so they morph/merge natively on macOS 26.
/// A plain passthrough on macOS 14–15.
struct OmiGlassContainer<Content: View>: View {
  @ViewBuilder var content: Content

  var body: some View {
    #if compiler(>=6.2)
      if #available(macOS 26.0, *) {
        GlassEffectContainer { content }
      } else {
        content
      }
    #else
      content
    #endif
  }
}
