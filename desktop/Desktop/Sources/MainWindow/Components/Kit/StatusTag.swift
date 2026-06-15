import SwiftUI

/// A small status tag for a task or memory: open / done / kept / discarded.
///
/// Tasks live on the open → done axis; reviewed memories live on the
/// kept → discarded axis. One component covers both so a row never has to pick
/// between two visual languages.
struct StatusTag: View {
    let status: Status

    enum Status {
        case open
        case done
        case kept
        case discarded

        var label: String {
            switch self {
            case .open: return "Open"
            case .done: return "Done"
            case .kept: return "Kept"
            case .discarded: return "Discarded"
            }
        }

        var icon: String {
            switch self {
            case .open: return "circle"
            case .done: return "checkmark.circle.fill"
            case .kept: return "bookmark.fill"
            case .discarded: return "trash.fill"
            }
        }

        var tint: Color {
            switch self {
            case .open: return OmiColors.textTertiary
            case .done: return OmiColors.success
            case .kept: return OmiColors.purplePrimary
            case .discarded: return OmiColors.textQuaternary
            }
        }
    }

    var body: some View {
        HStack(spacing: OmiSpace.xxs) {
            Image(systemName: status.icon)
                .scaledFont(size: 10, weight: .semibold)
            Text(status.label)
                .scaledFont(size: 11, weight: .semibold)
        }
        .foregroundColor(status.tint)
        .padding(.horizontal, OmiSpace.xs)
        .padding(.vertical, OmiSpace.xxs)
        .background(
            Capsule(style: .continuous)
                .fill(status.tint.opacity(0.14))
        )
        .fixedSize()
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Status: \(status.label)")
    }
}

// MARK: - Previews

private struct StatusTagGallery: View {
    var body: some View {
        FlowLayout(spacing: OmiSpace.xs) {
            StatusTag(status: .open)
            StatusTag(status: .done)
            StatusTag(status: .kept)
            StatusTag(status: .discarded)
        }
        .padding(OmiSpace.lg)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(OmiColors.backgroundPrimary)
    }
}

#Preview("StatusTag — Wide / Light") {
    StatusTagGallery()
        .frame(width: 900)
        .preferredColorScheme(.light)
}

#Preview("StatusTag — Narrow / Dark") {
    StatusTagGallery()
        .frame(width: 540)
        .preferredColorScheme(.dark)
}
