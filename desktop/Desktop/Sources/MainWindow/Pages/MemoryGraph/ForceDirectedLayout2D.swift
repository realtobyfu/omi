import Foundation
import simd

// MARK: - 2D Graph Node for Physics

final class GraphNode2D {
  let id: String
  let label: String
  let aliases: [String]
  let nodeType: KnowledgeGraphNodeType
  let memoryIds: [String]

  var position: SIMD2<Float>
  var velocity: SIMD2<Float> = .zero
  var force: SIMD2<Float> = .zero
  var connectionCount: Int = 0
  var clusterId: Int = -1

  init(
    id: String, label: String, aliases: [String], nodeType: KnowledgeGraphNodeType,
    memoryIds: [String]
  ) {
    self.id = id
    self.label = label
    self.aliases = aliases
    self.nodeType = nodeType
    self.memoryIds = memoryIds
    // Random initial position in a disc so the layout doesn't start degenerate.
    let theta = Float.random(in: 0...(2 * .pi))
    let r = Float.random(in: 100...500)
    self.position = SIMD2<Float>(r * cos(theta), r * sin(theta))
  }
}

struct GraphEdge2D {
  let id: String
  let sourceId: String
  let targetId: String
  let label: String
}

// MARK: - 2D Force-Directed Layout
//
// A flat (2D) adaptation of the former SceneKit `ForceDirectedSimulation`. Keeps the proven
// structure — Coulomb repulsion, spring attraction along edges, center gravity, and
// kinetic-energy stability detection with parameters that adapt to graph size — but adds a
// mild pull toward each node's cluster centroid so themes form visible "territories"
// instead of one uniform blob. Layout runs to a settled state off the main thread once;
// there is no per-frame physics after that.

final class ForceDirectedLayout2D {
  private(set) var nodes: [GraphNode2D] = []
  private(set) var edges: [GraphEdge2D] = []
  private(set) var nodeMap: [String: GraphNode2D] = [:]

  // Physics parameters (tuned by graph size in `populate`).
  private var repulsion: Float = 80_000
  private var attraction: Float = 0.003
  private var centerGravity: Float = 0.0008
  private var clusterCohesion: Float = 0.004
  private var restLength: Float = 160
  private let damping: Float = 0.9
  private let dt: Float = 0.016
  private let maxSpeed: Float = 40

  private var clusterCentroids: [Int: SIMD2<Float>] = [:]
  private var stableFrameCount = 0
  private let stableThreshold: Float = 0.2
  private let stableFramesRequired = 10

  var isStable: Bool { stableFrameCount >= stableFramesRequired }
  var isEmpty: Bool { nodes.isEmpty }

  // MARK: - Populate

  func populate(graphResponse: KnowledgeGraphResponse, clusters: GraphClusters) {
    nodes.removeAll()
    edges.removeAll()
    nodeMap.removeAll()
    clusterCentroids.removeAll()
    stableFrameCount = 0

    // Connection counts from edges.
    var connectionCounts: [String: Int] = [:]
    for edge in graphResponse.edges {
      connectionCounts[edge.sourceId, default: 0] += 1
      connectionCounts[edge.targetId, default: 0] += 1
    }

    for node in graphResponse.nodes {
      let node2D = GraphNode2D(
        id: node.id,
        label: node.label,
        aliases: node.aliases,
        nodeType: node.nodeType,
        memoryIds: node.memoryIds
      )
      node2D.connectionCount = connectionCounts[node.id] ?? 0
      node2D.clusterId = clusters.clusterId(for: node.id)
      nodes.append(node2D)
      nodeMap[node.id] = node2D
    }

    for edge in graphResponse.edges {
      guard nodeMap[edge.sourceId] != nil, nodeMap[edge.targetId] != nil else { continue }
      edges.append(
        GraphEdge2D(
          id: edge.id, sourceId: edge.sourceId, targetId: edge.targetId, label: edge.label))
    }

    // Adapt physics to graph size.
    let count = nodes.count
    if count <= 15 {
      restLength = 120; repulsion = 28_000; centerGravity = 0.0020; attraction = 0.006
    } else if count <= 40 {
      restLength = 150; repulsion = 40_000; centerGravity = 0.0014; attraction = 0.005
    } else {
      restLength = 180; repulsion = 55_000; centerGravity = 0.0010; attraction = 0.004
    }
  }

  // MARK: - Stepping

  /// Run `ticks` physics steps synchronously (initial layout, off the main thread).
  func runSync(ticks: Int) {
    for _ in 0..<ticks { step() }
  }

  private func recomputeClusterCentroids() {
    var sums: [Int: SIMD2<Float>] = [:]
    var counts: [Int: Int] = [:]
    for node in nodes where node.clusterId >= 0 {
      sums[node.clusterId, default: .zero] += node.position
      counts[node.clusterId, default: 0] += 1
    }
    clusterCentroids.removeAll(keepingCapacity: true)
    for (cluster, sum) in sums {
      let n = Float(counts[cluster] ?? 1)
      clusterCentroids[cluster] = sum / n
    }
  }

  private func step() {
    recomputeClusterCentroids()

    for node in nodes { node.force = .zero }

    let count = nodes.count

    // Repulsion (Coulomb-like), skipping very distant pairs for performance.
    for i in 0..<count {
      for j in (i + 1)..<count {
        let delta = nodes[j].position - nodes[i].position
        let distSq = max(simd_length_squared(delta), 100)
        guard distSq < 100_000_000 else { continue }
        let dist = sqrt(distSq)
        let direction = delta / dist
        let f = direction * (repulsion / distSq)
        nodes[i].force -= f
        nodes[j].force += f
      }
    }

    // Spring attraction along edges.
    for edge in edges {
      guard let source = nodeMap[edge.sourceId], let target = nodeMap[edge.targetId] else {
        continue
      }
      let delta = target.position - source.position
      let dist = simd_length(delta)
      guard dist > 0 else { continue }
      let direction = delta / dist
      let f = direction * ((dist - restLength) * attraction)
      source.force += f
      target.force -= f
    }

    // Center gravity + cluster cohesion.
    for node in nodes {
      node.force -= node.position * centerGravity
      if node.clusterId >= 0, let centroid = clusterCentroids[node.clusterId] {
        node.force += (centroid - node.position) * clusterCohesion
      }
    }

    // Integrate.
    var totalEnergy: Float = 0
    for node in nodes {
      node.velocity += node.force * dt
      node.velocity *= damping
      let speed = simd_length(node.velocity)
      if speed > maxSpeed { node.velocity = simd_normalize(node.velocity) * maxSpeed }
      node.position += node.velocity
      totalEnergy += speed * speed
    }

    if totalEnergy < stableThreshold {
      stableFrameCount += 1
    } else {
      stableFrameCount = 0
    }
  }

  // MARK: - Bounds

  /// Axis-aligned bounds of all node positions (for camera auto-fit). Returns nil if empty.
  func bounds() -> (min: SIMD2<Float>, max: SIMD2<Float>)? {
    guard let first = nodes.first else { return nil }
    var minP = first.position
    var maxP = first.position
    for node in nodes {
      minP = simd_min(minP, node.position)
      maxP = simd_max(maxP, node.position)
    }
    return (minP, maxP)
  }
}
