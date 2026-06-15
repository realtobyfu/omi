import SwiftUI

// MARK: - Entity Memories Panel
//
// Slide-in panel that lists the memories behind a tapped Brain Map entity. The graph encodes
// `memory_ids` on every node, so this is a direct drill-down from "an entity" to "what Omi
// actually remembers about it." Memories are loaded from the local cache via
// `MemoryStorage.getMemoriesByBackendIds`.

struct EntityMemoriesPanel: View {
  let nodeId: String
  let title: String
  let subtitle: String?
  let accentColor: Color
  let memoryIds: [String]
  let onClose: () -> Void

  @State private var memories: [ServerMemory] = []
  @State private var isLoading = true
  @State private var expandedIds: Set<String> = []

  var body: some View {
    VStack(alignment: .leading, spacing: 0) {
      header

      Divider()
        .background(OmiColors.border.opacity(0.2))

      if isLoading {
        loading
      } else if memories.isEmpty {
        empty
      } else {
        list
      }
    }
    .frame(width: 340)
    .frame(maxHeight: .infinity)
    .background(OmiColors.backgroundSecondary)
    .overlay(alignment: .leading) {
      Rectangle()
        .fill(OmiColors.border.opacity(0.2))
        .frame(width: 1)
    }
    .task(id: nodeId) {
      await load()
    }
  }

  // MARK: - Sections

  private var header: some View {
    HStack(alignment: .top, spacing: 10) {
      Circle()
        .fill(accentColor)
        .frame(width: 10, height: 10)
        .padding(.top, 4)

      VStack(alignment: .leading, spacing: 2) {
        Text(title)
          .scaledFont(size: 16, weight: .semibold)
          .foregroundColor(OmiColors.textPrimary)
          .lineLimit(2)
        if let subtitle, !subtitle.isEmpty {
          Text(subtitle)
            .scaledFont(size: 12)
            .foregroundColor(OmiColors.textTertiary)
        }
      }

      Spacer()

      Button(action: onClose) {
        Image(systemName: "xmark")
          .scaledFont(size: 12, weight: .semibold)
          .foregroundColor(OmiColors.textTertiary)
          .frame(width: 26, height: 26)
          .omiControlSurface(fill: OmiColors.backgroundRaised, radius: 8)
      }
      .buttonStyle(.plain)
    }
    .padding(16)
  }

  private var loading: some View {
    VStack {
      Spacer()
      ProgressView()
        .scaleEffect(0.9)
        .tint(OmiColors.textTertiary)
      Spacer()
    }
    .frame(maxWidth: .infinity)
  }

  private var empty: some View {
    VStack(spacing: 8) {
      Spacer()
      Image(systemName: "tray")
        .scaledFont(size: 20)
        .foregroundColor(OmiColors.textTertiary)
      Text("No linked memories")
        .scaledFont(size: 13)
        .foregroundColor(OmiColors.textSecondary)
      Spacer()
    }
    .frame(maxWidth: .infinity)
    .padding(.horizontal, 24)
    .multilineTextAlignment(.center)
  }

  private var list: some View {
    ScrollView {
      LazyVStack(alignment: .leading, spacing: 10) {
        Text("\(memories.count) \(memories.count == 1 ? "memory" : "memories")")
          .scaledFont(size: 11, weight: .medium)
          .foregroundColor(OmiColors.textTertiary)
          .padding(.horizontal, 16)
          .padding(.top, 12)

        ForEach(memories) { memory in
          row(memory)
        }
      }
      .padding(.bottom, 16)
    }
  }

  private func row(_ memory: ServerMemory) -> some View {
    let isExpanded = expandedIds.contains(memory.id)
    let isProtected =
      memory.content.hasPrefix("[Protected") || memory.content.hasPrefix("[Encrypted")

    return Button {
      if isExpanded { expandedIds.remove(memory.id) } else { expandedIds.insert(memory.id) }
    } label: {
      VStack(alignment: .leading, spacing: 6) {
        if isProtected {
          Text("Protected memory")
            .italic()
            .scaledFont(size: 13)
            .foregroundColor(OmiColors.textTertiary)
        } else {
          Text(memory.content)
            .scaledFont(size: 13)
            .foregroundColor(OmiColors.textPrimary)
            .lineLimit(isExpanded ? nil : 2)
            .multilineTextAlignment(.leading)
            .fixedSize(horizontal: false, vertical: true)
        }

        Text(relativeDate(memory.createdAt))
          .scaledFont(size: 11)
          .foregroundColor(OmiColors.textTertiary)
      }
      .frame(maxWidth: .infinity, alignment: .leading)
      .padding(.horizontal, 14)
      .padding(.vertical, 12)
      .background(OmiColors.backgroundRaised)
      .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
      .contentShape(Rectangle())
    }
    .buttonStyle(.plain)
    .padding(.horizontal, 16)
  }

  // MARK: - Data

  private func load() async {
    isLoading = true
    expandedIds.removeAll()
    do {
      memories = try await MemoryStorage.shared.getMemoriesByBackendIds(memoryIds)
    } catch {
      memories = []
    }
    isLoading = false
  }

  private func relativeDate(_ date: Date) -> String {
    let formatter = RelativeDateTimeFormatter()
    formatter.unitsStyle = .abbreviated
    return formatter.localizedString(for: date, relativeTo: Date())
  }
}
