import SwiftUI

/// A toolbar-style icon button with an optional count badge in its top-right
/// corner — e.g. the Review-inbox tray showing how many captures are pending.
///
/// When `count` is 0 (or negative) no badge renders. Counts above 99 collapse to
/// "99+" so the badge never grows unbounded.
struct BadgedToolbarButton: View {
    let systemImage: String
    var count: Int = 0
    var help: String? = nil
    let action: () -> Void

    @State private var hovering = false

    private var badgeText: String? {
        guard count > 0 else { return nil }
        return count > 99 ? "99+" : "\(count)"
    }

    var body: some View {
        Button(action: action) {
            Image(systemName: systemImage)
                .scaledFont(size: 15, weight: .medium)
                .foregroundColor(OmiColors.textSecondary)
                .frame(width: 30, height: 30)
                .background(
                    RoundedRectangle(cornerRadius: OmiChrome.chipRadius, style: .continuous)
                        .fill(hovering ? OmiColors.backgroundTertiary : Color.clear)
                )
                .overlay(alignment: .topTrailing) {
                    if let badgeText = badgeText {
                        Text(badgeText)
                            .scaledFont(size: 9, weight: .bold)
                            .foregroundColor(.white)
                            .padding(.horizontal, count > 9 ? 4 : 0)
                            .frame(minWidth: 15, minHeight: 15)
                            .background(
                                Capsule(style: .continuous).fill(OmiColors.purplePrimary)
                            )
                            .overlay(
                                Capsule(style: .continuous)
                                    .strokeBorder(OmiColors.backgroundSecondary, lineWidth: 1.5)
                            )
                            .offset(x: 6, y: -5)
                            .accessibilityHidden(true)
                    }
                }
        }
        .buttonStyle(.plain)
        .onHover { hovering = $0 }
        .animation(OmiMotion.hover, value: hovering)
        .help(help ?? "")
        .accessibilityLabel(help ?? systemImage)
        .accessibilityValue(count > 0 ? "\(count) pending" : "")
    }
}

// MARK: - Previews

private struct BadgedToolbarButtonGallery: View {
    var body: some View {
        HStack(spacing: OmiSpace.lg) {
            BadgedToolbarButton(systemImage: "tray", count: 0, help: "Review inbox") {}
            BadgedToolbarButton(systemImage: "tray.full", count: 3, help: "Review inbox") {}
            BadgedToolbarButton(systemImage: "bell", count: 12, help: "Notifications") {}
            BadgedToolbarButton(systemImage: "tray.full", count: 128, help: "Review inbox") {}
            BadgedToolbarButton(systemImage: "square.and.arrow.up", help: "Share") {}
        }
        .padding(OmiSpace.lg)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(OmiColors.backgroundPrimary)
    }
}

#Preview("BadgedToolbarButton — Wide / Light") {
    BadgedToolbarButtonGallery()
        .frame(width: 900)
        .preferredColorScheme(.light)
}

#Preview("BadgedToolbarButton — Narrow / Dark") {
    BadgedToolbarButtonGallery()
        .frame(width: 540)
        .preferredColorScheme(.dark)
}
