import SwiftUI

// MARK: - Toolbar icon button
//
// The quiet, monochrome icon button used throughout the main window header.
// Modeled on the toolbars in the Claude and Codex desktop apps: a single
// regular-weight SF Symbol, low contrast at rest, a subtle hover fill, a
// consistent hit-target, and no colored or shadowed pill. All color, spacing,
// radius and motion come from the design-system tokens — no raw values.

/// A single restrained chrome icon button. Reused for the sidebar toggle, the
/// compose affordance, and the trailing share action so every header control
/// shares one hit-target, hover treatment, and icon weight.
struct ToolbarIconButton: View {
  let systemImage: String
  var help: String? = nil
  /// When true the icon reads at full contrast even at rest (e.g. a toggle
  /// that is currently "on"). Otherwise it sits quiet and lifts on hover.
  var isActive: Bool = false
  let action: () -> Void

  @State private var hovering = false
  @Environment(\.fontScale) private var fontScale

  /// 28pt keeps the cluster compact while staying a comfortable click target on
  /// the 4pt grid (matches the badged tray button's visual footprint). It tracks
  /// the user's font scale so the hit-target grows with the glyph rather than
  /// clipping it at larger text sizes.
  private var side: CGFloat { round(28 * fontScale) }

  var body: some View {
    Button(action: action) {
      Image(systemName: systemImage)
        .scaledFont(size: 15, weight: .regular)
        .foregroundColor(
          hovering || isActive ? OmiColors.textPrimary : OmiColors.textTertiary
        )
        .frame(width: side, height: side)
        .background(
          RoundedRectangle(cornerRadius: OmiChrome.chipRadius, style: .continuous)
            .fill(hovering ? OmiColors.backgroundTertiary.opacity(0.9) : Color.clear)
        )
        .contentShape(RoundedRectangle(cornerRadius: OmiChrome.chipRadius, style: .continuous))
    }
    .buttonStyle(.plain)
    .onHover { hovering = $0 }
    .animation(OmiMotion.hover, value: hovering)
    .help(help ?? "")
    .accessibilityLabel(help ?? systemImage)
  }
}

// MARK: - Main window header
//
// A native, airy top bar for the main content area. It replaces the old
// floated corner button with a proper header surface: a translucent
// `.omiGlass(.chrome)` background, a hairline bottom divider, a compact left
// control cluster inset from the traffic lights, a clean left-aligned title,
// and a right-side cluster of monochrome icon buttons.
//
// The structure is intentionally small and self-contained so an in-flight
// review-inbox tray badge can be dropped into `trailingActions` without
// touching the layout. Navigation stays instant — only hover/press animate.

struct MainToolbar<TrailingActions: View>: View {
  /// Section title, e.g. "Home" / "Tasks". Rendered quiet, not as a banner.
  let title: String
  /// Whether the sidebar is currently collapsed (drives the toggle's help text).
  let isSidebarCollapsed: Bool
  /// Toggle the sidebar open/closed. Instant — no animated navigation.
  let onToggleSidebar: () -> Void
  /// Optional compose / "new" affordance (e.g. open Ask omi). Hidden when nil.
  var onCompose: (() -> Void)? = nil
  /// Trailing monochrome icon-button cluster (share, review-inbox tray, …).
  @ViewBuilder var trailingActions: () -> TrailingActions

  /// Leading inset so the control cluster reads cleanly past the traffic-light
  /// gutter even though the lights live in the window title bar above.
  private let leadingInset: CGFloat = OmiSpace.xs

  var body: some View {
    HStack(spacing: OmiSpace.xs) {
      // Left control cluster — evenly spaced small icon buttons.
      HStack(spacing: OmiSpace.xxs) {
        ToolbarIconButton(
          systemImage: "sidebar.left",
          help: isSidebarCollapsed ? "Show sidebar" : "Hide sidebar",
          action: onToggleSidebar
        )

        if let onCompose {
          ToolbarIconButton(
            systemImage: "square.and.pencil",
            help: "Ask omi",
            action: onCompose
          )
        }
      }
      .padding(.leading, leadingInset)

      // Clean, quiet title — single weight, left-aligned, with a little air.
      Text(title)
        .scaledFont(size: 13, weight: .semibold)
        .foregroundColor(OmiColors.textPrimary)
        .lineLimit(1)
        .padding(.leading, OmiSpace.xxs)

      Spacer(minLength: OmiSpace.sm)

      // Right-side actions — monochrome icon buttons + optional count badge.
      HStack(spacing: OmiSpace.xxs) {
        trailingActions()
      }
    }
    .padding(.horizontal, OmiSpace.sm)
    .padding(.vertical, OmiSpace.xs)
    // A native ~44pt floor that grows with the user's font scale instead of
    // clipping: `minHeight` keeps the bar tall enough for the controls at the
    // default scale while letting larger text expand it.
    .frame(minHeight: 44)
    .frame(maxWidth: .infinity)
    .omiGlass(.chrome, radius: 0)
    .overlay(alignment: .bottom) {
      Rectangle()
        .fill(OmiColors.border.opacity(0.4))
        .frame(height: 1)
    }
  }
}

// MARK: - Previews

private struct MainToolbarPreviewHost: View {
  @State private var collapsed = false

  var body: some View {
    VStack(spacing: 0) {
      MainToolbar(
        title: "Home",
        isSidebarCollapsed: collapsed,
        onToggleSidebar: { collapsed.toggle() },
        onCompose: {}
      ) {
        ToolbarIconButton(systemImage: "square.and.arrow.up", help: "Share recap") {}
        BadgedToolbarButton(systemImage: "tray", count: 3, help: "Review inbox") {}
      }

      // Filler so the divider/background read against page content.
      Rectangle()
        .fill(OmiColors.backgroundPrimary)
        .frame(height: 120)
    }
    .frame(maxWidth: .infinity)
    .background(OmiColors.backgroundPrimary)
  }
}

#Preview("MainToolbar — Wide / Light") {
  MainToolbarPreviewHost()
    .frame(width: 900)
    .preferredColorScheme(.light)
}

#Preview("MainToolbar — Narrow / Dark") {
  MainToolbarPreviewHost()
    .frame(width: 540)
    .preferredColorScheme(.dark)
}
