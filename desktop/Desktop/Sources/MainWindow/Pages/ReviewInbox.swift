import Combine
import SwiftUI

// MARK: - Review Inbox Store

/// Backing store for the Review Inbox (brief Screen 1). Holds the pending
/// captures — `ServerMemory` rows that are still unreviewed *and* uncertain
/// (medium/low confidence). High-confidence memories "file themselves" and never
/// appear here.
///
/// This is deliberately its own lightweight store rather than reusing
/// `MemoriesViewModel`: the inbox is a triage surface with its own filtered
/// view and per-row Keep/Edit/Discard lifecycle, and we don't want its mutations
/// tangled up with the full Memories page (search, pagination, undo toast).
@MainActor
final class ReviewInboxStore: ObservableObject {
  /// Pending captures awaiting review, newest first.
  @Published private(set) var pending: [ServerMemory] = []
  @Published private(set) var isLoading = false

  private var cancellables = Set<AnyCancellable>()

  /// Badge count = number of pending captures.
  var pendingCount: Int { pending.count }

  /// A capture is "pending review" when it hasn't been reviewed yet and its
  /// extraction confidence is medium or low. The 0.8 threshold matches
  /// `ConfidenceBadge.Level` (≥ 0.8 is high → no badge → never in the inbox).
  /// Captures with no confidence score are treated as trusted and excluded, so
  /// the inbox only ever surfaces genuinely-uncertain rows.
  static func isPending(_ memory: ServerMemory) -> Bool {
    guard !memory.reviewed, let confidence = memory.confidence else { return false }
    return confidence < 0.8
  }

  init() {
    // Re-pull when the rest of the app refreshes (Cmd+R / app activation), so the
    // tray badge stays in step with the Memories page without its own timer.
    NotificationCenter.default.publisher(for: .refreshAllData)
      .sink { [weak self] _ in Task { await self?.load() } }
      .store(in: &cancellables)
  }

  /// Fetch the latest memories and keep only the pending ones. Uses the same
  /// local-first path the Memories page relies on (API → SQLite → merged read).
  func load() async {
    guard AuthState.shared.isSignedIn else { return }
    guard !AuthBackoffTracker.shared.shouldSkipRequest() else { return }

    isLoading = true
    defer { isLoading = false }

    do {
      // 500 is plenty: pending captures are a small, transient slice of the
      // memory store, and high-confidence rows are filtered out below.
      let fetched = try await APIClient.shared.getMemories(limit: 500, offset: 0)
      try? await MemoryStorage.shared.syncServerMemories(fetched)
      let merged = (try? await MemoryStorage.shared.getLocalMemories(limit: 500, offset: 0)) ?? fetched
      apply(merged)
      AuthBackoffTracker.shared.reportSuccess()
    } catch {
      if case APIError.unauthorized = error {
        AuthBackoffTracker.shared.reportAuthFailure()
      }
      logError("ReviewInboxStore: load failed", error: error)
    }
  }

  private func apply(_ memories: [ServerMemory]) {
    pending = memories
      .filter(Self.isPending)
      .sorted { $0.createdAt > $1.createdAt }
  }

  // MARK: - Row actions

  /// Keep: mark the capture reviewed/kept. It leaves the inbox but stays a memory.
  func keep(_ memory: ServerMemory) async {
    removeLocally(memory.id)
    do {
      try await APIClient.shared.reviewMemory(id: memory.id, value: true)
      try? await MemoryStorage.shared.markReviewedByBackendId(memory.id, reviewed: true)
      PostHogManager.shared.track("review_inbox_memory_kept")
    } catch {
      logError("ReviewInboxStore: keep failed", error: error)
    }
  }

  /// Discard: delete the capture outright.
  func discard(_ memory: ServerMemory) async {
    removeLocally(memory.id)
    do {
      try? await MemoryStorage.shared.deleteMemoryByBackendId(memory.id)
      try await APIClient.shared.deleteMemory(id: memory.id)
      PostHogManager.shared.track("review_inbox_memory_discarded")
    } catch {
      logError("ReviewInboxStore: discard failed", error: error)
    }
  }

  /// Save an inline edit. The row stays in the inbox (still unreviewed) but with
  /// updated text — editing is a correction, not a verdict.
  func saveEdit(_ memory: ServerMemory, content: String) async {
    let trimmed = content.trimmingCharacters(in: .whitespacesAndNewlines)
    guard !trimmed.isEmpty, trimmed != memory.content else { return }
    do {
      try await APIClient.shared.editMemory(id: memory.id, content: trimmed)
      try? await MemoryStorage.shared.updateContentByBackendId(memory.id, content: trimmed)
      // Reflect the new text in-place without dropping the row out of the list.
      if let index = pending.firstIndex(where: { $0.id == memory.id }) {
        pending[index] = pending[index].withContent(trimmed)
      }
    } catch {
      logError("ReviewInboxStore: edit failed", error: error)
    }
  }

  /// Animate a row out of the list (used by both Keep and Discard).
  private func removeLocally(_ id: String) {
    withAnimation(OmiMotion.overlay) {
      pending.removeAll { $0.id == id }
    }
  }
}

// MARK: - Toolbar tray button

/// The Review-inbox tray that lives in a screen's top-trailing chrome. Reuses the
/// kit's `BadgedToolbarButton`; the icon fills in when captures are waiting.
struct ReviewInboxTrayButton: View {
  @ObservedObject var store: ReviewInboxStore
  let action: () -> Void

  var body: some View {
    BadgedToolbarButton(
      systemImage: store.pendingCount > 0 ? "tray.full" : "tray",
      count: store.pendingCount,
      help: "Review inbox",
      action: action
    )
  }
}

// MARK: - Panel

/// The right-hand review panel presented over the current screen. Header is glass
/// chrome; the dense list of captures sits on solid surfaces for legibility.
struct ReviewInboxPanel: View {
  @ObservedObject var store: ReviewInboxStore
  let onClose: () -> Void

  var body: some View {
    VStack(spacing: 0) {
      header

      if store.pending.isEmpty {
        emptyState
      } else {
        list
      }
    }
    .frame(width: 420)
    .frame(maxHeight: .infinity)
    .background(OmiColors.backgroundPrimary)
    .overlay(
      Rectangle().fill(OmiColors.border.opacity(0.4)).frame(width: 1),
      alignment: .leading
    )
  }

  private var header: some View {
    HStack(spacing: OmiSpace.sm) {
      VStack(alignment: .leading, spacing: 2) {
        Text("Review inbox")
          .scaledFont(size: 18, weight: .semibold)
          .foregroundColor(OmiColors.textPrimary)
        Text(subtitle)
          .scaledFont(size: 12)
          .foregroundColor(OmiColors.textTertiary)
      }

      Spacer(minLength: OmiSpace.sm)

      Button(action: onClose) {
        Image(systemName: "xmark")
          .scaledFont(size: 13, weight: .semibold)
          .foregroundColor(OmiColors.textSecondary)
          .frame(width: 30, height: 30)
          .background(
            RoundedRectangle(cornerRadius: OmiChrome.chipRadius, style: .continuous)
              .fill(OmiColors.backgroundTertiary)
          )
      }
      .buttonStyle(.plain)
      .help("Close review inbox")
    }
    .padding(.horizontal, OmiSpace.lg)
    .padding(.vertical, OmiSpace.md)
    .frame(maxWidth: .infinity)
    .omiGlass(.chrome, radius: 0)
    .overlay(
      Rectangle().fill(OmiColors.border.opacity(0.4)).frame(height: 1),
      alignment: .bottom
    )
  }

  private var subtitle: String {
    switch store.pendingCount {
    case 0: return "All caught up"
    case 1: return "1 capture to review"
    default: return "\(store.pendingCount) captures to review"
    }
  }

  private var list: some View {
    ScrollView {
      LazyVStack(spacing: OmiSpace.sm) {
        ForEach(store.pending) { memory in
          ReviewInboxRow(
            memory: memory,
            onKeep: { Task { await store.keep(memory) } },
            onDiscard: { Task { await store.discard(memory) } },
            onSaveEdit: { text in Task { await store.saveEdit(memory, content: text) } }
          )
          .transition(.move(edge: .trailing).combined(with: .opacity))
        }
      }
      .padding(OmiSpace.lg)
    }
  }

  private var emptyState: some View {
    VStack(spacing: OmiSpace.md) {
      Image(systemName: "tray")
        .scaledFont(size: 40, weight: .regular)
        .foregroundColor(OmiColors.textTertiary)

      Text("Inbox zero — high-confidence memories file themselves.")
        .scaledFont(size: 14)
        .foregroundColor(OmiColors.textTertiary)
        .multilineTextAlignment(.center)
        .fixedSize(horizontal: false, vertical: true)
        .padding(.horizontal, OmiSpace.xl)
    }
    .frame(maxWidth: .infinity, maxHeight: .infinity)
    .padding(OmiSpace.lg)
  }
}

// MARK: - Row

/// One pending capture: its extracted text, a `SourceChip` + `ConfidenceBadge`,
/// and Keep / Edit / Discard. Edit flips the text to an inline editor.
struct ReviewInboxRow: View {
  let memory: ServerMemory
  let onKeep: () -> Void
  let onDiscard: () -> Void
  let onSaveEdit: (String) -> Void

  @State private var isEditing = false
  @State private var draft = ""
  @FocusState private var editorFocused: Bool

  var body: some View {
    VStack(alignment: .leading, spacing: OmiSpace.sm) {
      // Captured text — editable in place when editing.
      if isEditing {
        editor
      } else {
        Text(memory.content)
          .scaledFont(size: 13.5)
          .foregroundColor(OmiColors.textPrimary)
          .fixedSize(horizontal: false, vertical: true)
          .frame(maxWidth: .infinity, alignment: .leading)
      }

      // Provenance row.
      HStack(spacing: OmiSpace.xs) {
        SourceChip(source: memory.source)
        ConfidenceBadge(confidence: memory.confidence)
        Spacer(minLength: 0)
      }

      Divider().overlay(OmiColors.border.opacity(0.4))

      actions
    }
    .padding(OmiSpace.md)
    .omiPanel(
      fill: OmiColors.backgroundSecondary,
      radius: OmiChrome.sectionRadius,
      stroke: OmiColors.border.opacity(0.22),
      shadowOpacity: 0.10,
      shadowRadius: 10,
      shadowY: 4
    )
  }

  private var editor: some View {
    TextEditor(text: $draft)
      .scaledFont(size: 13.5)
      .foregroundColor(OmiColors.textPrimary)
      .scrollContentBackground(.hidden)
      .frame(minHeight: 60)
      .padding(OmiSpace.xs)
      .background(
        RoundedRectangle(cornerRadius: OmiChrome.chipRadius, style: .continuous)
          .fill(OmiColors.backgroundTertiary)
      )
      .overlay(
        RoundedRectangle(cornerRadius: OmiChrome.chipRadius, style: .continuous)
          .strokeBorder(OmiColors.purplePrimary.opacity(0.4), lineWidth: 1)
      )
      .focused($editorFocused)
  }

  @ViewBuilder
  private var actions: some View {
    if isEditing {
      HStack(spacing: OmiSpace.xs) {
        Spacer(minLength: 0)
        actionButton("Cancel", icon: "xmark", tint: OmiColors.textSecondary) {
          isEditing = false
        }
        actionButton("Save", icon: "checkmark", tint: OmiColors.purplePrimary, filled: true) {
          onSaveEdit(draft)
          isEditing = false
        }
      }
    } else {
      HStack(spacing: OmiSpace.xs) {
        actionButton("Keep", icon: "checkmark.circle", tint: OmiColors.success, action: onKeep)
        actionButton("Edit", icon: "pencil", tint: OmiColors.textSecondary) {
          draft = memory.content
          isEditing = true
          editorFocused = true
        }
        Spacer(minLength: 0)
        actionButton("Discard", icon: "trash", tint: OmiColors.error, action: onDiscard)
      }
    }
  }

  private func actionButton(
    _ title: String,
    icon: String,
    tint: Color,
    filled: Bool = false,
    action: @escaping () -> Void
  ) -> some View {
    Button(action: action) {
      HStack(spacing: OmiSpace.xxs) {
        Image(systemName: icon)
          .scaledFont(size: 11, weight: .semibold)
        Text(title)
          .scaledFont(size: 12, weight: .semibold)
      }
      .foregroundColor(filled ? .white : tint)
      .padding(.horizontal, OmiSpace.sm)
      .padding(.vertical, OmiSpace.xs)
      .background(
        Capsule(style: .continuous)
          .fill(filled ? tint : tint.opacity(0.12))
      )
    }
    .buttonStyle(.plain)
    .help(title)
  }
}

// MARK: - ServerMemory edit helper

extension ServerMemory {
  /// Returns a copy with replaced content. `ServerMemory` decodes from the wire
  /// and has no memberwise init, so we round-trip through JSON to apply an inline
  /// edit locally without re-fetching.
  func withContent(_ newContent: String) -> ServerMemory {
    guard
      let data = try? JSONEncoder().encode(self),
      var object = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any]
    else {
      return self
    }
    object["content"] = newContent
    guard
      let patched = try? JSONSerialization.data(withJSONObject: object),
      let decoded = try? JSONDecoder().decode(ServerMemory.self, from: patched)
    else {
      return self
    }
    return decoded
  }
}

// MARK: - Previews

private struct ReviewInboxPreviewRow: View {
  let json: String

  var body: some View {
    if let memory = try? JSONDecoder().decode(ServerMemory.self, from: Data(json.utf8)) {
      ReviewInboxRow(memory: memory, onKeep: {}, onDiscard: {}, onSaveEdit: { _ in })
    } else {
      Text("decode failed").foregroundColor(.red)
    }
  }
}

private func previewMemoryJSON(
  id: String, content: String, source: String, confidence: Double
) -> String {
  """
  {
    "id": "\(id)",
    "content": "\(content)",
    "category": "interesting",
    "created_at": "2026-06-12T10:00:00Z",
    "updated_at": "2026-06-12T10:00:00Z",
    "reviewed": false,
    "visibility": "private",
    "manually_added": false,
    "source": "\(source)",
    "confidence": \(confidence)
  }
  """
}

private struct ReviewInboxGallery: View {
  var body: some View {
    VStack(spacing: OmiSpace.lg) {
      VStack(spacing: OmiSpace.sm) {
        ReviewInboxPreviewRow(
          json: previewMemoryJSON(
            id: "1",
            content: "Prefers async standups over live meetings on Mondays.",
            source: "transcription:omi",
            confidence: 0.62
          ))
        ReviewInboxPreviewRow(
          json: previewMemoryJSON(
            id: "2",
            content: "Might be allergic to shellfish — mentioned once, unconfirmed.",
            source: "screenshot",
            confidence: 0.34
          ))
      }
      .padding(OmiSpace.lg)
      .frame(maxWidth: .infinity, alignment: .leading)
    }
    .background(OmiColors.backgroundPrimary)
  }
}

#Preview("ReviewInbox rows — Wide / Light") {
  ReviewInboxGallery()
    .frame(width: 900)
    .preferredColorScheme(.light)
}

#Preview("ReviewInbox rows — Narrow / Dark") {
  ReviewInboxGallery()
    .frame(width: 540)
    .preferredColorScheme(.dark)
}

#Preview("ReviewInbox empty — Light") {
  ReviewInboxPanel(store: ReviewInboxStore(), onClose: {})
    .frame(width: 420, height: 600)
    .preferredColorScheme(.light)
}
