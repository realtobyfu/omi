import SwiftUI

/// Initials/icon avatar for a person or entity.
///
/// Renders up to two initials derived from `name` on a tinted circle; the tint is
/// chosen deterministically from the name so the same person is always the same
/// color. When `name` yields no usable initials (empty / symbols only), it falls
/// back to a neutral person glyph.
struct EntityAvatar: View {
    let name: String
    var size: CGFloat = 32

    /// Two-letter initials from the first and last word, uppercased. Falls back to
    /// a single initial for one-word names, or nil when nothing usable remains.
    private var initials: String? {
        let words = name
            .split(whereSeparator: { $0 == " " || $0 == "-" || $0 == "_" })
            .filter { $0.contains(where: \.isLetter) || $0.contains(where: \.isNumber) }
        guard let first = words.first?.first else { return nil }
        if words.count >= 2, let last = words.last?.first {
            return "\(first)\(last)".uppercased()
        }
        return String(first).uppercased()
    }

    /// Deterministic tint keyed off the trimmed, case-folded name so an entity's
    /// color is stable across renders. Uses the closed accent set (no new colors).
    private var tint: Color {
        let palette: [Color] = [
            OmiColors.purplePrimary,
            OmiColors.purpleSecondary,
            OmiColors.info,
            OmiColors.success,
            OmiColors.warning,
            OmiColors.purpleLight,
        ]
        let key = name.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !key.isEmpty else { return OmiColors.textQuaternary }
        // Stable, order-independent hash so we don't depend on String.hashValue
        // (which is randomized per process run).
        let hash = key.unicodeScalars.reduce(UInt32(5381)) { acc, scalar in
            acc &* 33 &+ scalar.value
        }
        return palette[Int(hash % UInt32(palette.count))]
    }

    var body: some View {
        Circle()
            .fill(tint.opacity(0.18))
            .overlay(
                Group {
                    if let initials = initials {
                        Text(initials)
                            .scaledFont(size: size * 0.4, weight: .semibold)
                            .foregroundColor(tint)
                    } else {
                        Image(systemName: "person.fill")
                            .scaledFont(size: size * 0.45, weight: .medium)
                            .foregroundColor(tint)
                    }
                }
            )
            .overlay(
                Circle().strokeBorder(tint.opacity(0.28), lineWidth: 1)
            )
            .frame(width: size, height: size)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(name.isEmpty ? "Unknown entity" : name)
    }
}

// MARK: - Previews

private struct EntityAvatarGallery: View {
    private let names = ["Toby Fu", "TJ", "Alexandra Rivera", "omi", "Dr. Chen", ""]

    var body: some View {
        VStack(alignment: .leading, spacing: OmiSpace.lg) {
            FlowLayout(spacing: OmiSpace.md) {
                ForEach(names, id: \.self) { name in
                    EntityAvatar(name: name)
                }
            }
            HStack(spacing: OmiSpace.md) {
                EntityAvatar(name: "Toby Fu", size: 24)
                EntityAvatar(name: "Toby Fu", size: 32)
                EntityAvatar(name: "Toby Fu", size: 48)
                EntityAvatar(name: "Toby Fu", size: 64)
            }
        }
        .padding(OmiSpace.lg)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(OmiColors.backgroundPrimary)
    }
}

#Preview("EntityAvatar — Wide / Light") {
    EntityAvatarGallery()
        .frame(width: 900)
        .preferredColorScheme(.light)
}

#Preview("EntityAvatar — Narrow / Dark") {
    EntityAvatarGallery()
        .frame(width: 540)
        .preferredColorScheme(.dark)
}
