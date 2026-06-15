import AppKit
import SwiftUI
import simd

// MARK: - Memory Graph Page (Brain Map)
//
// A 2D, interactive map of the user's knowledge graph. Optimized for seeing the *shape* of
// what Omi knows — entities cluster into themed "territories", node size reflects how connected
// an entity is — with tap-to-drill-into-memories as a direct secondary action. Replaces the
// former 3D SceneKit visualization (which was unreadable and non-interactive).

struct MemoryGraphPage: View {
  @StateObject private var viewModel = MemoryGraphViewModel()
  @Environment(\.dismiss) private var dismiss
  @State private var searchText = ""

  var body: some View {
    ZStack {
      OmiColors.backgroundSecondary.ignoresSafeArea()

      if !viewModel.isEmpty {
        BrainMapCanvasView(
          snapshot: viewModel.snapshot,
          visibleTypes: viewModel.visibleTypes,
          selectedNodeId: $viewModel.selectedNodeId,
          focusNodeId: viewModel.focusNodeId
        )
        .ignoresSafeArea()
      }

      controlsOverlay
      legendOverlay
      detailPanelOverlay

      if viewModel.isLoading || (viewModel.isEmpty && !viewModel.isRebuilding) {
        loadingOrEmpty
      }
    }
    .task { await viewModel.prepareGraph() }
  }

  // MARK: - Overlays

  private var controlsOverlay: some View {
    VStack {
      HStack(alignment: .top, spacing: 10) {
        circleButton(systemName: "xmark") { dismiss() }
          .help("Close")

        Spacer()

        if !viewModel.isEmpty {
          searchField
            .frame(maxWidth: 320)
        }

        Spacer()

        if viewModel.isRebuilding {
          ProgressView().scaleEffect(0.6).tint(.white.opacity(0.6)).frame(width: 30, height: 30)
        } else {
          circleButton(systemName: "arrow.clockwise") {
            Task { await viewModel.rebuildGraph() }
          }
          .help("Rebuild brain map")
        }

        if !viewModel.isEmpty {
          circleButton(systemName: "square.and.arrow.up") { viewModel.shareGraph() }
            .help("Copy map to clipboard")
        }
      }
      .padding(.horizontal, 16)
      .padding(.top, 12)

      Spacer()
    }
  }

  private var searchField: some View {
    HStack(spacing: 8) {
      Image(systemName: "magnifyingglass")
        .scaledFont(size: 12)
        .foregroundColor(OmiColors.textTertiary)
      TextField("Find an entity…", text: $searchText)
        .textFieldStyle(.plain)
        .scaledFont(size: 13)
        .foregroundColor(OmiColors.textPrimary)
        .onSubmit { viewModel.focusSearch(query: searchText) }
        .onChange(of: searchText) { _, newValue in
          if newValue.isEmpty { viewModel.clearFocus() }
        }
      if !searchText.isEmpty {
        Button {
          searchText = ""
          viewModel.clearFocus()
        } label: {
          Image(systemName: "xmark.circle.fill")
            .scaledFont(size: 12)
            .foregroundColor(OmiColors.textTertiary)
        }
        .buttonStyle(.plain)
      }
    }
    .padding(.horizontal, 12)
    .padding(.vertical, 8)
    .omiControlSurface(fill: OmiColors.backgroundRaised, radius: 12)
  }

  private var legendOverlay: some View {
    VStack {
      Spacer()
      HStack {
        if !viewModel.isEmpty {
          HStack(spacing: 8) {
            ForEach(KnowledgeGraphNodeType.allCases, id: \.self) { type in
              legendChip(type)
            }
          }
          .padding(8)
          .omiPanel(
            fill: OmiColors.backgroundSecondary.opacity(0.85), radius: 16,
            stroke: OmiColors.border.opacity(0.12))
        }
        Spacer()
      }
      .padding(.horizontal, 16)
      .padding(.bottom, 16)
    }
  }

  private func legendChip(_ type: KnowledgeGraphNodeType) -> some View {
    let isOn = viewModel.visibleTypes.contains(type)
    let count = viewModel.typeCount(type)
    return Button {
      viewModel.toggleType(type)
    } label: {
      HStack(spacing: 6) {
        Circle()
          .fill(type.color)
          .frame(width: 8, height: 8)
        Text(type.displayName)
          .scaledFont(size: 11, weight: .medium)
          .foregroundColor(isOn ? OmiColors.textPrimary : OmiColors.textTertiary)
        if count > 0 {
          Text("\(count)")
            .scaledFont(size: 10)
            .foregroundColor(OmiColors.textTertiary)
        }
      }
      .padding(.horizontal, 8)
      .padding(.vertical, 5)
      .background(isOn ? OmiColors.backgroundRaised : Color.clear)
      .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
      .opacity(isOn ? 1 : 0.55)
      .contentShape(Rectangle())
    }
    .buttonStyle(.plain)
  }

  @ViewBuilder
  private var detailPanelOverlay: some View {
    if let id = viewModel.selectedNodeId,
      let node = viewModel.snapshot.nodes.first(where: { $0.id == id }) {
      HStack(spacing: 0) {
        Spacer()
        EntityMemoriesPanel(
          nodeId: node.id,
          title: node.label,
          subtitle: "\(node.nodeType.displayName) · \(node.memoryIds.count) linked",
          accentColor: node.nodeType.color,
          memoryIds: node.memoryIds,
          onClose: { viewModel.selectedNodeId = nil }
        )
        .transition(.move(edge: .trailing))
      }
      .animation(.spring(response: 0.35, dampingFraction: 0.85), value: viewModel.selectedNodeId)
    }
  }

  private var loadingOrEmpty: some View {
    VStack(spacing: 12) {
      if viewModel.isEmpty && !viewModel.isLoading {
        Image(systemName: "brain")
          .scaledFont(size: 28)
          .foregroundColor(OmiColors.textTertiary)
        Text("Your brain map will appear once Omi has enough linked memories.")
          .scaledFont(size: 13)
          .foregroundColor(OmiColors.textSecondary)
          .multilineTextAlignment(.center)
          .frame(maxWidth: 320)
      } else {
        ProgressView().scaleEffect(1.2).tint(.white.opacity(0.45))
      }
    }
  }

  private func circleButton(systemName: String, action: @escaping () -> Void) -> some View {
    Button(action: action) {
      Image(systemName: systemName)
        .scaledFont(size: 13, weight: .semibold)
        .foregroundColor(OmiColors.textSecondary)
        .frame(width: 30, height: 30)
        .omiControlSurface(fill: OmiColors.backgroundRaised, radius: 10)
    }
    .buttonStyle(.plain)
  }
}

// MARK: - Inline Teaser Card (entry point in the Memories list)

struct MemoryGraphInlineCard: View {
  @State private var showFull = false

  var body: some View {
    Button {
      showFull = true
    } label: {
      HStack(spacing: 14) {
        ZStack {
          RoundedRectangle(cornerRadius: 14, style: .continuous)
            .fill(OmiColors.purplePrimary.opacity(0.16))
            .frame(width: 48, height: 48)
          Image(systemName: "brain")
            .scaledFont(size: 22)
            .foregroundColor(OmiColors.purplePrimary)
        }

        VStack(alignment: .leading, spacing: 3) {
          Text("Brain Map")
            .scaledFont(size: 15, weight: .semibold)
            .foregroundColor(OmiColors.textPrimary)
          Text("Explore the shape of your memories — themes, people, and how they connect.")
            .scaledFont(size: 12.5)
            .foregroundColor(OmiColors.textSecondary)
            .lineLimit(2)
            .multilineTextAlignment(.leading)
        }

        Spacer(minLength: 8)

        Image(systemName: "arrow.up.right")
          .scaledFont(size: 13, weight: .semibold)
          .foregroundColor(OmiColors.textTertiary)
      }
      .padding(16)
      .frame(maxWidth: .infinity, alignment: .leading)
      .omiPanel(
        fill: OmiColors.backgroundSecondary, radius: 20, stroke: OmiColors.border.opacity(0.14),
        shadowOpacity: 0.12, shadowRadius: 10, shadowY: 6)
      .contentShape(Rectangle())
    }
    .buttonStyle(.plain)
    .sheet(isPresented: $showFull) {
      MemoryGraphPage()
        .frame(minWidth: 900, idealWidth: 1100, minHeight: 640, idealHeight: 780)
    }
  }
}

// MARK: - View Model

@MainActor
final class MemoryGraphViewModel: ObservableObject {
  @Published var isLoading = false
  @Published var isRebuilding = false
  @Published var isEmpty = true
  @Published var snapshot = BrainMapSnapshot.empty
  @Published var selectedNodeId: String?
  @Published var focusNodeId: String?
  @Published var visibleTypes: Set<KnowledgeGraphNodeType> = Set(KnowledgeGraphNodeType.allCases)

  private var typeCounts: [KnowledgeGraphNodeType: Int] = [:]

  func typeCount(_ type: KnowledgeGraphNodeType) -> Int { typeCounts[type] ?? 0 }

  func toggleType(_ type: KnowledgeGraphNodeType) {
    if visibleTypes.contains(type) {
      visibleTypes.remove(type)
    } else {
      visibleTypes.insert(type)
    }
  }

  // MARK: - Search focus

  func focusSearch(query: String) {
    let q = query.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
    guard !q.isEmpty else { return }
    let match =
      snapshot.nodes.first { $0.label.lowercased() == q }
      ?? snapshot.nodes.first { $0.label.lowercased().contains(q) }
      ?? snapshot.nodes.first { node in node.aliases.contains { $0.lowercased().contains(q) } }
    guard let match else { return }
    selectedNodeId = match.id
    // Reassign to retrigger focus even if the same node is searched twice.
    focusNodeId = nil
    DispatchQueue.main.async { self.focusNodeId = match.id }
  }

  func clearFocus() {
    focusNodeId = nil
  }

  // MARK: - Load

  func prepareGraph() async {
    await loadGraph()
    if isEmpty {
      await rebuildGraph()
      for _ in 1...10 {
        try? await Task.sleep(nanoseconds: 3_000_000_000)
        await loadGraph()
        if !isEmpty { break }
      }
    }
  }

  func loadGraph() async {
    isLoading = true
    defer { isLoading = false }

    do {
      let response = try await fetchGraph()
      log("Brain map: \(response.nodes.count) nodes, \(response.edges.count) edges")
      isEmpty = response.nodes.isEmpty
      guard !isEmpty else { return }

      let built = await Task.detached(priority: .userInitiated) {
        MemoryGraphViewModel.buildSnapshot(from: response)
      }.value

      snapshot = built.snapshot
      typeCounts = built.typeCounts
    } catch {
      log("Failed to load brain map: \(error.localizedDescription)")
    }
  }

  /// Reload from the local graph cache and rebuild the snapshot. Used during onboarding /
  /// file indexing, where the graph "grows" as Omi learns — each call re-lays-out the latest cache.
  func addGraphFromStorage() async {
    let response = await KnowledgeGraphStorage.shared.loadGraph()
    isEmpty = response.nodes.isEmpty
    guard !isEmpty else { return }
    let built = await Task.detached(priority: .userInitiated) {
      MemoryGraphViewModel.buildSnapshot(from: response)
    }.value
    snapshot = built.snapshot
    typeCounts = built.typeCounts
  }

  func rebuildGraph() async {
    isRebuilding = true
    defer { isRebuilding = false }
    do {
      _ = try await APIClient.shared.rebuildKnowledgeGraph()
      try await Task.sleep(nanoseconds: 2_000_000_000)
      await loadGraph()
    } catch {
      log("Failed to rebuild brain map: \(error.localizedDescription)")
    }
  }

  private func fetchGraph() async throws -> KnowledgeGraphResponse {
    var response = await KnowledgeGraphStorage.shared.loadGraph()
    if !response.nodes.isEmpty { return response }

    for attempt in 0..<4 {
      if AuthState.shared.isRestoringAuth {
        try? await Task.sleep(nanoseconds: 500_000_000)
        continue
      }
      do {
        return try await APIClient.shared.getKnowledgeGraph()
      } catch {
        if case AuthError.notSignedIn = error,
          AuthState.shared.isSignedIn || AuthState.shared.isRestoringAuth,
          attempt < 3 {
          try? await Task.sleep(nanoseconds: 1_000_000_000)
          continue
        }
        throw error
      }
    }

    response = await KnowledgeGraphStorage.shared.loadGraph()
    return response
  }

  // MARK: - Share

  func shareGraph() {
    if #available(macOS 13.0, *) {
      let view = BrainMapStaticImage(
        snapshot: snapshot, visibleTypes: visibleTypes, size: CGSize(width: 1600, height: 1000))
      let renderer = ImageRenderer(content: view)
      renderer.scale = 2
      if let image = renderer.nsImage {
        NSPasteboard.general.clearContents()
        NSPasteboard.general.writeObjects([image])
        log("Brain map copied to clipboard")
      }
    } else {
      log("Brain map share requires macOS 13+")
    }
  }

  // MARK: - Snapshot building (off-main, pure)

  private struct BuildResult {
    let snapshot: BrainMapSnapshot
    let typeCounts: [KnowledgeGraphNodeType: Int]
  }

  private nonisolated static func nodeRadius(connectionCount: Int) -> CGFloat {
    6 + CGFloat(min(connectionCount, 12)) * 1.6
  }

  private nonisolated static func buildSnapshot(from response: KnowledgeGraphResponse)
    -> BuildResult {
    // Derive themes.
    let nodeIds = response.nodes.map(\.id)
    let edgePairs = response.edges.map { ($0.sourceId, $0.targetId) }
    let clusters = GraphClusters.derive(nodeIds: nodeIds, edges: edgePairs)

    // Lay out in 2D.
    let layout = ForceDirectedLayout2D()
    layout.populate(graphResponse: response, clusters: clusters)
    layout.runSync(ticks: 600)

    // Render nodes.
    var typeCounts: [KnowledgeGraphNodeType: Int] = [:]
    var snapNodes: [BrainMapSnapshot.Node] = []
    for node in layout.nodes {
      typeCounts[node.nodeType, default: 0] += 1
      snapNodes.append(
        BrainMapSnapshot.Node(
          id: node.id,
          label: node.label,
          aliases: node.aliases,
          nodeType: node.nodeType,
          clusterId: node.clusterId,
          position: CGPoint(x: CGFloat(node.position.x), y: CGFloat(node.position.y)),
          radius: nodeRadius(connectionCount: node.connectionCount),
          memoryIds: node.memoryIds
        ))
    }

    // Render edges.
    var snapEdges: [BrainMapSnapshot.Edge] = []
    for edge in layout.edges {
      guard let s = layout.nodeMap[edge.sourceId], let t = layout.nodeMap[edge.targetId] else {
        continue
      }
      snapEdges.append(
        BrainMapSnapshot.Edge(
          sourceId: edge.sourceId,
          targetId: edge.targetId,
          from: CGPoint(x: CGFloat(s.position.x), y: CGFloat(s.position.y)),
          to: CGPoint(x: CGFloat(t.position.x), y: CGFloat(t.position.y)),
          sourceType: s.nodeType,
          targetType: t.nodeType
        ))
    }

    // Cluster territory blobs (only for clusters of 3+ members).
    var blobs: [BrainMapSnapshot.ClusterBlob] = []
    for cluster in clusters.clusters where cluster.size >= 3 {
      let members = cluster.memberIds.compactMap { layout.nodeMap[$0] }
      guard members.count >= 3 else { continue }
      var centroid = SIMD2<Float>.zero
      for m in members { centroid += m.position }
      centroid /= Float(members.count)
      var maxDist: Float = 0
      var topNode = members[0]
      for m in members {
        maxDist = max(maxDist, simd_distance(m.position, centroid))
        if m.connectionCount > topNode.connectionCount { topNode = m }
      }
      blobs.append(
        BrainMapSnapshot.ClusterBlob(
          id: cluster.id,
          center: CGPoint(x: CGFloat(centroid.x), y: CGFloat(centroid.y)),
          radius: CGFloat(maxDist) + 55,
          label: topNode.label
        ))
    }

    // World bounds (expanded for node radius + labels).
    var bounds = CGRect.zero
    if let b = layout.bounds() {
      let pad: CGFloat = 70
      bounds = CGRect(
        x: CGFloat(b.min.x) - pad,
        y: CGFloat(b.min.y) - pad,
        width: CGFloat(b.max.x - b.min.x) + pad * 2,
        height: CGFloat(b.max.y - b.min.y) + pad * 2
      )
    }

    let snapshot = BrainMapSnapshot(
      nodes: snapNodes, edges: snapEdges, clusters: blobs, worldBounds: bounds)
    return BuildResult(snapshot: snapshot, typeCounts: typeCounts)
  }
}

// MARK: - Node Type Presentation

extension KnowledgeGraphNodeType: CaseIterable {
  static var allCases: [KnowledgeGraphNodeType] {
    [.person, .place, .organization, .thing, .concept]
  }

  var displayName: String {
    switch self {
    case .person: return "People"
    case .place: return "Places"
    case .organization: return "Orgs"
    case .thing: return "Things"
    case .concept: return "Concepts"
    }
  }

  var color: Color {
    switch self {
    case .person: return .cyan
    case .place: return Color(red: 0, green: 1, blue: 0.62)  // mint
    case .organization: return .orange
    case .thing: return .purple
    case .concept: return .blue
    }
  }
}

// MARK: - Preview

#Preview {
  MemoryGraphPage()
    .frame(width: 900, height: 640)
}
