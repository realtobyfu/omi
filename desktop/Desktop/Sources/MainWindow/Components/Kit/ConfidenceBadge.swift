import SwiftUI

/// Confidence pill derived from a `Double` (0–1) — e.g. `ServerMemory.confidence`
/// or a task's parsed `confidence` metadata.
///
/// Only medium and low confidence render a badge; high confidence renders
/// nothing (high-confidence captures "file themselves" and don't need a flag).
/// This is intentional — the badge is a call to attention, so an absent badge
/// reads as "trusted".
struct ConfidenceBadge: View {
    let confidence: Double?

    /// Buckets a raw 0–1 score. The thresholds match the brief's "medium/low only"
    /// rule: ≥ 0.8 is high (no badge), 0.5–0.8 medium, below 0.5 low.
    enum Level {
        case high
        case medium
        case low

        init(_ confidence: Double) {
            switch confidence {
            case 0.8...: self = .high
            case 0.5..<0.8: self = .medium
            default: self = .low
            }
        }

        var label: String {
            switch self {
            case .high: return "High"
            case .medium: return "Medium"
            case .low: return "Low"
            }
        }

        var tint: Color {
            switch self {
            case .high: return OmiColors.success
            case .medium: return OmiColors.warning
            case .low: return OmiColors.error
            }
        }

        var icon: String {
            switch self {
            case .high: return "checkmark.seal.fill"
            case .medium: return "exclamationmark.circle.fill"
            case .low: return "questionmark.circle.fill"
            }
        }
    }

    var body: some View {
        if let confidence = confidence {
            let level = Level(confidence)
            if level != .high {
                HStack(spacing: OmiSpace.xxs) {
                    Image(systemName: level.icon)
                        .scaledFont(size: 10, weight: .semibold)
                    Text(level.label)
                        .scaledFont(size: 11, weight: .semibold)
                }
                .foregroundColor(level.tint)
                .padding(.horizontal, OmiSpace.xs)
                .padding(.vertical, OmiSpace.xxs)
                .background(
                    Capsule(style: .continuous)
                        .fill(level.tint.opacity(0.14))
                )
                .fixedSize()
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("\(level.label) confidence")
            }
        }
    }
}

extension ConfidenceBadge.Level: Equatable {}

// MARK: - Previews

private struct ConfidenceBadgeGallery: View {
    var body: some View {
        VStack(alignment: .leading, spacing: OmiSpace.md) {
            labeledRow("0.95 (high — renders nothing)", 0.95)
            labeledRow("0.65 (medium)", 0.65)
            labeledRow("0.30 (low)", 0.30)
            labeledRow("nil (renders nothing)", nil)
        }
        .padding(OmiSpace.lg)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(OmiColors.backgroundPrimary)
    }

    private func labeledRow(_ caption: String, _ value: Double?) -> some View {
        HStack(spacing: OmiSpace.sm) {
            ConfidenceBadge(confidence: value)
            Text(caption)
                .scaledFont(size: 12)
                .foregroundColor(OmiColors.textTertiary)
        }
    }
}

#Preview("ConfidenceBadge — Wide / Light") {
    ConfidenceBadgeGallery()
        .frame(width: 900)
        .preferredColorScheme(.light)
}

#Preview("ConfidenceBadge — Narrow / Dark") {
    ConfidenceBadgeGallery()
        .frame(width: 540)
        .preferredColorScheme(.dark)
}
