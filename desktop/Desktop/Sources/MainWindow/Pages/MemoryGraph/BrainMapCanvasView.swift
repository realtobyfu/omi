import SwiftUI

// MARK: - Render Snapshot
//
// An immutable, render-ready snapshot of the settled layout. The view model builds this once
// after the force layout settles (off the main thread); the Canvas only ever draws a snapshot,
// so rendering is fully decoupled from physics.

struct BrainMapSnapshot: Equatable {
  struct Node: Identifiable, Equatable {
    let id: String
    let label: String
    let aliases: [String]
    let nodeType: KnowledgeGraphNodeType
    let clusterId: Int
    let position: CGPoint
    let radius: CGFloat
    let memoryIds: [String]
  }

  struct Edge: Equatable {
    let sourceId: String
    let targetId: String
    let from: CGPoint
    let to: CGPoint
    let sourceType: KnowledgeGraphNodeType
    let targetType: KnowledgeGraphNodeType
  }

  struct ClusterBlob: Equatable {
    let id: Int
    let center: CGPoint
    let radius: CGFloat
    let label: String
  }

  var nodes: [Node]
  var edges: [Edge]
  var clusters: [ClusterBlob]
  var worldBounds: CGRect

  static let empty = BrainMapSnapshot(nodes: [], edges: [], clusters: [], worldBounds: .zero)

  /// Stable palette for cluster "territories" (kept low-opacity so it never fights node colors).
  static let clusterPalette: [Color] = [
    Color(red: 0.55, green: 0.40, blue: 0.95),  // violet
    Color(red: 0.20, green: 0.70, blue: 0.95),  // sky
    Color(red: 0.20, green: 0.80, blue: 0.55),  // emerald
    Color(red: 0.95, green: 0.55, blue: 0.25),  // amber
    Color(red: 0.95, green: 0.40, blue: 0.55),  // rose
    Color(red: 0.60, green: 0.80, blue: 0.30),  // lime
    Color(red: 0.85, green: 0.45, blue: 0.85),  // orchid
    Color(red: 0.40, green: 0.60, blue: 0.90),  // indigo
  ]

  static func clusterColor(_ index: Int) -> Color {
    clusterPalette[((index % clusterPalette.count) + clusterPalette.count) % clusterPalette.count]
  }
}

// MARK: - Shared Renderer
//
// Pure drawing + transform math, shared by the interactive canvas and the static image used
// for sharing. No view state — everything is passed in.

enum BrainMapRenderer {
  struct Transform {
    var scale: CGFloat
    var offset: CGSize

    func toScreen(_ p: CGPoint) -> CGPoint {
      CGPoint(x: p.x * scale + offset.width, y: p.y * scale + offset.height)
    }
    func toWorld(_ p: CGPoint) -> CGPoint {
      CGPoint(x: (p.x - offset.width) / scale, y: (p.y - offset.height) / scale)
    }
  }

  /// Fit world bounds into a view of `size`, centered with `padding`.
  static func fitTransform(
    worldBounds bounds: CGRect, size: CGSize, padding: CGFloat,
    minScale: CGFloat = 0.1, maxScale: CGFloat = 6
  ) -> Transform? {
    guard size.width > 0, size.height > 0, bounds.width > 0 || bounds.height > 0 else { return nil }
    let availW = max(size.width - padding * 2, 1)
    let availH = max(size.height - padding * 2, 1)
    let fit = min(availW / max(bounds.width, 1), availH / max(bounds.height, 1))
    let scale = min(max(fit, minScale), maxScale)
    let worldCenter = CGPoint(x: bounds.midX, y: bounds.midY)
    return Transform(
      scale: scale,
      offset: CGSize(
        width: size.width / 2 - worldCenter.x * scale,
        height: size.height / 2 - worldCenter.y * scale
      )
    )
  }

  static func draw(
    into context: inout GraphicsContext,
    snapshot: BrainMapSnapshot,
    transform t: Transform,
    selectedNodeId: String?,
    neighborIds: Set<String>,
    visibleTypes: Set<KnowledgeGraphNodeType>
  ) {
    let hasSelection = selectedNodeId != nil
    func visible(_ type: KnowledgeGraphNodeType) -> Bool {
      visibleTypes.isEmpty || visibleTypes.contains(type)
    }

    // 1. Cluster territories.
    for blob in snapshot.clusters {
      let c = t.toScreen(blob.center)
      let r = blob.radius * t.scale
      guard r > 4 else { continue }
      let rect = CGRect(x: c.x - r, y: c.y - r, width: r * 2, height: r * 2)
      let color = BrainMapSnapshot.clusterColor(blob.id)
      context.fill(Path(ellipseIn: rect), with: .color(color.opacity(hasSelection ? 0.05 : 0.10)))
    }

    // 2. Edges.
    for edge in snapshot.edges {
      guard visible(edge.sourceType), visible(edge.targetType) else { continue }
      let touches =
        hasSelection && (edge.sourceId == selectedNodeId || edge.targetId == selectedNodeId)
      let opacity: Double = hasSelection ? (touches ? 0.55 : 0.05) : 0.18
      var path = Path()
      path.move(to: t.toScreen(edge.from))
      path.addLine(to: t.toScreen(edge.to))
      context.stroke(
        path, with: .color(OmiColors.textTertiary.opacity(opacity)),
        lineWidth: touches ? 1.4 : 0.8)
    }

    // 3. Nodes + labels.
    for node in snapshot.nodes {
      guard visible(node.nodeType) else { continue }
      let center = t.toScreen(node.position)
      let r = max(node.radius * t.scale, 2)
      let isSelected = node.id == selectedNodeId
      let isNeighbor = neighborIds.contains(node.id)
      let dimmed = hasSelection && !isSelected && !isNeighbor
      let baseOpacity: Double = dimmed ? 0.18 : 1.0

      if isSelected {
        let gr = r * 2.4
        context.fill(
          Path(ellipseIn: CGRect(x: center.x - gr, y: center.y - gr, width: gr * 2, height: gr * 2)),
          with: .color(node.nodeType.color.opacity(0.25)))
      }

      let rect = CGRect(x: center.x - r, y: center.y - r, width: r * 2, height: r * 2)
      context.fill(Path(ellipseIn: rect), with: .color(node.nodeType.color.opacity(baseOpacity)))
      if isSelected {
        context.stroke(Path(ellipseIn: rect), with: .color(.white.opacity(0.9)), lineWidth: 2)
      }

      let showLabel = !dimmed && (isSelected || isNeighbor || r >= 9 || t.scale >= 1.6)
      if showLabel {
        let text = Text(node.label)
          .font(.system(size: isSelected ? 13 : 11, weight: isSelected ? .semibold : .medium))
        var resolved = context.resolve(text)
        resolved.shading = .color(OmiColors.textPrimary.opacity(dimmed ? 0.3 : 0.95))
        context.draw(resolved, at: CGPoint(x: center.x, y: center.y + r + 9), anchor: .top)
      }
    }

    // 4. Cluster labels (hidden while focused on a node).
    if !hasSelection {
      for blob in snapshot.clusters {
        let c = t.toScreen(blob.center)
        let text = Text(blob.label.uppercased()).font(.system(size: 10, weight: .bold))
        var resolved = context.resolve(text)
        resolved.shading = .color(BrainMapSnapshot.clusterColor(blob.id).opacity(0.7))
        context.draw(
          resolved, at: CGPoint(x: c.x, y: c.y - blob.radius * t.scale - 6), anchor: .bottom)
      }
    }
  }

  static func neighborSet(of selectedNodeId: String?, in snapshot: BrainMapSnapshot) -> Set<String>
  {
    guard let selected = selectedNodeId else { return [] }
    var result: Set<String> = []
    for edge in snapshot.edges {
      if edge.sourceId == selected { result.insert(edge.targetId) }
      if edge.targetId == selected { result.insert(edge.sourceId) }
    }
    return result
  }
}

// MARK: - Interactive Brain Map Canvas

struct BrainMapCanvasView: View {
  let snapshot: BrainMapSnapshot
  let visibleTypes: Set<KnowledgeGraphNodeType>
  @Binding var selectedNodeId: String?
  /// Set by the view model to recenter on a searched node; consumed by auto-fit.
  let focusNodeId: String?

  @State private var scale: CGFloat = 1
  @State private var offset: CGSize = .zero
  @State private var gestureStartScale: CGFloat = 1
  @State private var gestureStartOffset: CGSize = .zero
  @State private var isPanning = false
  @State private var lastFitKey: String = ""
  @State private var lastFocusNodeId: String?

  private let minScale: CGFloat = 0.1
  private let maxScale: CGFloat = 6
  private let fitPadding: CGFloat = 80

  private var transform: BrainMapRenderer.Transform {
    .init(scale: scale, offset: offset)
  }

  var body: some View {
    GeometryReader { geo in
      let size = geo.size
      let neighborIds = BrainMapRenderer.neighborSet(of: selectedNodeId, in: snapshot)

      Canvas { context, _ in
        BrainMapRenderer.draw(
          into: &context, snapshot: snapshot, transform: transform,
          selectedNodeId: selectedNodeId, neighborIds: neighborIds, visibleTypes: visibleTypes)
      }
      .contentShape(Rectangle())
      .gesture(panGesture)
      .simultaneousGesture(zoomGesture)
      .simultaneousGesture(tapGesture)
      .onAppear { fitIfNeeded(size: size) }
      .onChange(of: size) { _, newSize in fitIfNeeded(size: newSize, force: true) }
      .onChange(of: snapshot) { _, _ in fitIfNeeded(size: size, force: true) }
      .onChange(of: focusNodeId) { _, newValue in focus(on: newValue, size: size) }
    }
  }

  // MARK: - Camera

  private func fitIfNeeded(size: CGSize, force: Bool = false) {
    let key = "\(snapshot.nodes.count)|\(Int(size.width))x\(Int(size.height))"
    guard force || key != lastFitKey else { return }
    guard let t = BrainMapRenderer.fitTransform(
      worldBounds: snapshot.worldBounds, size: size, padding: fitPadding,
      minScale: minScale, maxScale: maxScale)
    else { return }
    lastFitKey = key
    scale = t.scale
    offset = t.offset
  }

  private func focus(on nodeId: String?, size: CGSize) {
    guard let nodeId, nodeId != lastFocusNodeId,
      let node = snapshot.nodes.first(where: { $0.id == nodeId })
    else { return }
    lastFocusNodeId = nodeId
    let target = max(scale, 1.4)
    withAnimation(.easeInOut(duration: 0.45)) {
      scale = target
      offset = CGSize(
        width: size.width / 2 - node.position.x * target,
        height: size.height / 2 - node.position.y * target)
    }
  }

  // MARK: - Gestures

  private var panGesture: some Gesture {
    DragGesture()
      .onChanged { value in
        if !isPanning {
          isPanning = true
          gestureStartOffset = offset
        }
        offset = CGSize(
          width: gestureStartOffset.width + value.translation.width,
          height: gestureStartOffset.height + value.translation.height)
      }
      .onEnded { _ in isPanning = false }
  }

  private var zoomGesture: some Gesture {
    MagnificationGesture()
      .onChanged { value in
        if gestureStartScale == 1 { gestureStartScale = scale }
        scale = min(max(gestureStartScale * value, minScale), maxScale)
      }
      .onEnded { _ in gestureStartScale = 1 }
  }

  private var tapGesture: some Gesture {
    SpatialTapGesture()
      .onEnded { event in selectedNodeId = nodeId(at: event.location) }
  }

  /// Nearest node whose disc contains the tap (screen space). Returns nil to deselect.
  private func nodeId(at screenPoint: CGPoint) -> String? {
    var best: (id: String, dist: CGFloat)?
    for node in snapshot.nodes
    where visibleTypes.isEmpty || visibleTypes.contains(node.nodeType) {
      let center = transform.toScreen(node.position)
      let hitRadius = max(node.radius * scale, 12)
      let dx = center.x - screenPoint.x
      let dy = center.y - screenPoint.y
      let dist = (dx * dx + dy * dy).squareRoot()
      if dist <= hitRadius, best == nil || dist < best!.dist { best = (node.id, dist) }
    }
    return best?.id
  }
}

// MARK: - Static Image (for share / export)

struct BrainMapStaticImage: View {
  let snapshot: BrainMapSnapshot
  let visibleTypes: Set<KnowledgeGraphNodeType>
  let size: CGSize

  var body: some View {
    Canvas { context, canvasSize in
      guard let t = BrainMapRenderer.fitTransform(
        worldBounds: snapshot.worldBounds, size: canvasSize, padding: 100)
      else { return }
      BrainMapRenderer.draw(
        into: &context, snapshot: snapshot, transform: t,
        selectedNodeId: nil, neighborIds: [], visibleTypes: visibleTypes)
    }
    .frame(width: size.width, height: size.height)
    .background(OmiColors.backgroundSecondary)
  }
}
