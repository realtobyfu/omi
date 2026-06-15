import SwiftUI

/// Origin chip — where a captured task/memory came from (mic / screen / desktop /
/// phone / manual). A small SF Symbol + short label on a quiet control surface.
///
/// The `source` string accepts the raw values stored on `TaskActionItem.source`
/// (`"screenshot"`, `"transcription:omi"`, `"transcription:desktop"`,
/// `"transcription:phone"`, `"manual"`) and `ServerMemory.source` (`"omi"`,
/// `"screenshot"`, `"desktop"`, `"phone"`, `"frame"`, `"apple_watch"`, …). It
/// normalizes both families into one origin so callers never branch on which
/// model produced the value (see `APIClient.swift`).
struct SourceChip: View {
    let source: String?

    /// Canonical origins. Both `TaskActionItem` and `ServerMemory` raw strings
    /// collapse onto one of these.
    enum Origin {
        case mic
        case screen
        case desktop
        case phone
        case manual
        case other(label: String, icon: String)

        var label: String {
            switch self {
            case .mic: return "Mic"
            case .screen: return "Screen"
            case .desktop: return "Desktop"
            case .phone: return "Phone"
            case .manual: return "Manual"
            case .other(let label, _): return label
            }
        }

        var icon: String {
            switch self {
            case .mic: return "mic.fill"
            case .screen: return "camera.viewfinder"
            case .desktop: return "desktopcomputer"
            case .phone: return "iphone"
            case .manual: return "square.and.pencil"
            case .other(_, let icon): return icon
            }
        }
    }

    /// Map a raw source string from either model onto a canonical `Origin`.
    static func origin(for source: String?) -> Origin {
        guard let source = source, !source.isEmpty else {
            return .other(label: "Unknown", icon: "questionmark.circle")
        }
        switch source {
        // Microphone / wearable capture (omi audio pipeline + transcription tasks)
        case "transcription:omi", "omi", "mic", "plaud":
            return .mic
        // On-screen capture
        case "screenshot", "screen", "screenpipe":
            return .screen
        // Desktop transcription
        case "transcription:desktop", "desktop":
            return .desktop
        // Phone transcription
        case "transcription:phone", "phone":
            return .phone
        // User-entered
        case "manual":
            return .manual
        // Known device families that don't fold cleanly into the five above —
        // keep their identity rather than guessing.
        case "frame", "openglass":
            return .other(label: "Frame", icon: "eyeglasses")
        case "apple_watch":
            return .other(label: "Watch", icon: "applewatch")
        case "friend", "friend_com":
            return .other(label: "Friend", icon: "person.wave.2")
        case "bee":
            return .other(label: "Bee", icon: "ant")
        case "limitless":
            return .other(label: "Limitless", icon: "infinity")
        case "workflow":
            return .other(label: "Integration", icon: "arrow.triangle.branch")
        default:
            return .other(label: source.capitalized, icon: "circle")
        }
    }

    private var origin: Origin { Self.origin(for: source) }

    var body: some View {
        HStack(spacing: OmiSpace.xxs) {
            Image(systemName: origin.icon)
                .scaledFont(size: 10, weight: .semibold)
                .foregroundColor(OmiColors.textTertiary)
            Text(origin.label)
                .scaledFont(size: 11, weight: .medium)
                .foregroundColor(OmiColors.textSecondary)
        }
        .padding(.horizontal, OmiSpace.xs)
        .padding(.vertical, OmiSpace.xxs)
        .background(
            Capsule(style: .continuous)
                .fill(OmiColors.backgroundTertiary)
        )
        .overlay(
            Capsule(style: .continuous)
                .strokeBorder(OmiColors.border.opacity(0.28), lineWidth: 1)
        )
        .fixedSize()
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Source: \(origin.label)")
    }
}

// MARK: - Previews

private struct SourceChipGallery: View {
    var body: some View {
        FlowLayout(spacing: OmiSpace.xs) {
            SourceChip(source: "transcription:omi")
            SourceChip(source: "screenshot")
            SourceChip(source: "transcription:desktop")
            SourceChip(source: "transcription:phone")
            SourceChip(source: "manual")
            SourceChip(source: "frame")
            SourceChip(source: "apple_watch")
            SourceChip(source: "limitless")
            SourceChip(source: nil)
        }
        .padding(OmiSpace.lg)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(OmiColors.backgroundPrimary)
    }
}

#Preview("SourceChip — Wide / Light") {
    SourceChipGallery()
        .frame(width: 900)
        .preferredColorScheme(.light)
}

#Preview("SourceChip — Narrow / Dark") {
    SourceChipGallery()
        .frame(width: 540)
        .preferredColorScheme(.dark)
}
