import SwiftUI

/// A display-only segmented progress bar — N equal segments, the first `completed`
/// filled with the accent, the rest a quiet track.
///
/// Per the brief's anti-pattern, this is *not* interactive: progress is never
/// draggable or self-reported, it only reflects state the app computed (e.g.
/// "3 of 5 steps done"). There is no gesture, no binding to drag.
struct SegmentedProgress: View {
    let completed: Int
    let total: Int
    var tint: Color = OmiColors.purplePrimary

    private var clampedTotal: Int { max(total, 1) }
    private var clampedCompleted: Int { min(max(completed, 0), clampedTotal) }

    var body: some View {
        HStack(spacing: OmiSpace.xxs) {
            ForEach(0..<clampedTotal, id: \.self) { index in
                Capsule(style: .continuous)
                    .fill(index < clampedCompleted ? tint : OmiColors.backgroundQuaternary)
                    .frame(height: 6)
            }
        }
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Progress")
        .accessibilityValue("\(clampedCompleted) of \(clampedTotal) complete")
    }
}

// MARK: - Previews

private struct SegmentedProgressGallery: View {
    var body: some View {
        VStack(alignment: .leading, spacing: OmiSpace.lg) {
            labeled("0 of 5", SegmentedProgress(completed: 0, total: 5))
            labeled("3 of 5", SegmentedProgress(completed: 3, total: 5))
            labeled("5 of 5", SegmentedProgress(completed: 5, total: 5))
            labeled("2 of 4 (success tint)", SegmentedProgress(completed: 2, total: 4, tint: OmiColors.success))
            labeled("1 of 3 (narrow segments)", SegmentedProgress(completed: 1, total: 3))
        }
        .padding(OmiSpace.lg)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(OmiColors.backgroundPrimary)
    }

    private func labeled(_ caption: String, _ bar: SegmentedProgress) -> some View {
        VStack(alignment: .leading, spacing: OmiSpace.xs) {
            Text(caption)
                .scaledFont(size: 12)
                .foregroundColor(OmiColors.textTertiary)
            bar
        }
    }
}

#Preview("SegmentedProgress — Wide / Light") {
    SegmentedProgressGallery()
        .frame(width: 900)
        .preferredColorScheme(.light)
}

#Preview("SegmentedProgress — Narrow / Dark") {
    SegmentedProgressGallery()
        .frame(width: 540)
        .preferredColorScheme(.dark)
}
