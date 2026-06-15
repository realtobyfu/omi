import SwiftUI

/// A reusable, pinned text input that matches the look of `ChatInputView`
/// (rounded inner field on `backgroundTertiary`, inline send button, glass-panel
/// chrome) but is standalone — no `ChatProvider`, no attachments, no Ask/Act
/// toggle — so it can be dropped at the bottom of any surface and scoped to a
/// conversation/entity.
///
/// `scope`, when set, renders a small leading chip ("In: <scope>") so the user
/// knows what their question is scoped to (e.g. a conversation title or a
/// person's name). `onSubmit` fires with the trimmed text; the field clears
/// itself afterward.
struct AskComposer: View {
    var placeholder: String = "Ask omi…"
    /// Optional scope label, e.g. a conversation title or entity name.
    var scope: String? = nil
    let onSubmit: (String) -> Void

    @State private var text: String = ""
    @FocusState private var isFocused: Bool

    private var trimmed: String {
        text.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private var canSend: Bool { !trimmed.isEmpty }

    // Match ChatInputView's inner-field padding so the look is consistent.
    private let inputPaddingH: CGFloat = OmiSpace.sm
    private let inputPaddingV: CGFloat = OmiSpace.sm

    var body: some View {
        VStack(alignment: .leading, spacing: OmiSpace.xs) {
            if let scope = scope, !scope.isEmpty {
                scopeChip(scope)
            }

            HStack(alignment: .bottom, spacing: OmiSpace.xs) {
                TextField(placeholder, text: $text, axis: .vertical)
                    .textFieldStyle(.plain)
                    .scaledFont(size: 14)
                    .foregroundColor(OmiColors.textPrimary)
                    .lineLimit(1...6)
                    .focused($isFocused)
                    .padding(.horizontal, inputPaddingH)
                    .padding(.vertical, inputPaddingV)
                    .background(OmiColors.backgroundTertiary)
                    .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
                    .onSubmit(handleSubmit)

                Button(action: handleSubmit) {
                    Image(systemName: "arrow.up.circle.fill")
                        .scaledFont(size: 24)
                        .foregroundColor(canSend ? OmiColors.purplePrimary : OmiColors.textQuaternary)
                }
                .buttonStyle(.plain)
                .keyboardShortcut(.return, modifiers: [])
                .disabled(!canSend)
                .help("Send")
            }
        }
        .padding(OmiSpace.sm)
        .omiGlass(.chrome, radius: 22)
        .fixedSize(horizontal: false, vertical: true)
    }

    private func scopeChip(_ scope: String) -> some View {
        HStack(spacing: OmiSpace.xxs) {
            Image(systemName: "scope")
                .scaledFont(size: 10, weight: .semibold)
            Text(scope)
                .scaledFont(size: 11, weight: .medium)
                .lineLimit(1)
                .truncationMode(.tail)
        }
        .foregroundColor(OmiColors.textSecondary)
        .padding(.horizontal, OmiSpace.xs)
        .padding(.vertical, OmiSpace.xxs)
        .background(
            Capsule(style: .continuous).fill(OmiColors.backgroundTertiary)
        )
        .accessibilityLabel("Scoped to \(scope)")
    }

    private func handleSubmit() {
        guard canSend else { return }
        let value = trimmed
        text = ""
        onSubmit(value)
    }
}

// MARK: - Previews

private struct AskComposerGallery: View {
    var body: some View {
        VStack(spacing: OmiSpace.lg) {
            Spacer()
            AskComposer(placeholder: "Ask omi…") { _ in }
            AskComposer(
                placeholder: "Ask about this conversation…",
                scope: "Standup with the design team"
            ) { _ in }
        }
        .padding(OmiSpace.lg)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottom)
        .background(OmiColors.backgroundPrimary)
    }
}

#Preview("AskComposer — Wide / Light") {
    AskComposerGallery()
        .frame(width: 900, height: 360)
        .preferredColorScheme(.light)
}

#Preview("AskComposer — Narrow / Dark") {
    AskComposerGallery()
        .frame(width: 540, height: 360)
        .preferredColorScheme(.dark)
}
