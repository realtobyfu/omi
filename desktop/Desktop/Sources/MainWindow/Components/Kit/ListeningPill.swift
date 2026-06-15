import SwiftUI

/// A small live-capture indicator: a pulsing dot + label that signals omi is
/// actively listening/recording.
///
/// The pulse is the one ambient motion permitted here because it communicates a
/// *live* state (recording in progress) rather than decoration — it animates only
/// while `isActive` is true and is fully static otherwise.
struct ListeningPill: View {
    var label: String = "Listening"
    var isActive: Bool = true

    @State private var pulsing = false

    private var tint: Color { isActive ? OmiColors.error : OmiColors.textTertiary }

    var body: some View {
        HStack(spacing: OmiSpace.xs) {
            Circle()
                .fill(tint)
                .frame(width: 7, height: 7)
                .scaleEffect(isActive && pulsing ? 1.0 : 0.7)
                .opacity(isActive && pulsing ? 1.0 : 0.6)
                .animation(
                    isActive
                        ? .easeInOut(duration: 0.8).repeatForever(autoreverses: true)
                        : .default,
                    value: pulsing
                )

            Text(label)
                .scaledFont(size: 12, weight: .medium)
                .foregroundColor(OmiColors.textSecondary)
        }
        .padding(.horizontal, OmiSpace.sm)
        .padding(.vertical, OmiSpace.xs)
        .omiGlass(.popover, radius: OmiChrome.chipRadius)
        .onAppear { pulsing = isActive }
        .onChange(of: isActive) { _, active in pulsing = active }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(isActive ? "\(label), active" : "\(label), paused")
    }
}

// MARK: - Previews

private struct ListeningPillGallery: View {
    var body: some View {
        VStack(alignment: .leading, spacing: OmiSpace.lg) {
            ListeningPill()
            ListeningPill(label: "Recording")
            ListeningPill(label: "Paused", isActive: false)
        }
        .padding(OmiSpace.lg)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(OmiColors.backgroundPrimary)
    }
}

#Preview("ListeningPill — Wide / Light") {
    ListeningPillGallery()
        .frame(width: 900)
        .preferredColorScheme(.light)
}

#Preview("ListeningPill — Narrow / Dark") {
    ListeningPillGallery()
        .frame(width: 540)
        .preferredColorScheme(.dark)
}
