import Foundation

// MARK: - Graph Clustering
//
// Derives "themes" (communities) from the knowledge graph entirely client-side —
// the backend has no community/cluster data. We use a deterministic label-propagation
// pass over the edge graph: dense neighborhoods converge to a shared label, which reads
// as a visual "territory" in the Brain Map. Singletons and tiny groups stay as their own
// cluster but are not drawn as territories (see `BrainMapCanvasView`).

/// The result of clustering: a stable cluster id per node, plus ordered cluster metadata.
struct GraphClusters {
  /// nodeId -> contiguous cluster id (0-based)
  let assignment: [String: Int]
  /// Ordered clusters (largest first), each with its member node ids.
  let clusters: [Cluster]

  struct Cluster {
    let id: Int
    let memberIds: [String]
    /// Palette index for a stable color across reloads.
    var colorIndex: Int { id }
    var size: Int { memberIds.count }
  }

  /// Cluster id for a node, or -1 if unknown.
  func clusterId(for nodeId: String) -> Int { assignment[nodeId] ?? -1 }

  static let empty = GraphClusters(assignment: [:], clusters: [])

  // MARK: - Derivation

  /// Run label propagation over the graph and return stable cluster assignments.
  /// - Parameters:
  ///   - nodeIds: all node ids (sorted internally for determinism)
  ///   - edges: undirected (sourceId, targetId) pairs
  ///   - passes: number of propagation sweeps (a handful is plenty to converge)
  static func derive(
    nodeIds: [String],
    edges: [(String, String)],
    passes: Int = 12
  ) -> GraphClusters {
    guard !nodeIds.isEmpty else { return .empty }

    // Deterministic processing order.
    let ordered = nodeIds.sorted()

    // Build undirected adjacency.
    var adjacency: [String: [String]] = [:]
    for id in ordered { adjacency[id] = [] }
    for (a, b) in edges {
      guard a != b, adjacency[a] != nil, adjacency[b] != nil else { continue }
      adjacency[a]?.append(b)
      adjacency[b]?.append(a)
    }

    // Seed each node with its own label.
    var labels: [String: String] = [:]
    for id in ordered { labels[id] = id }

    // Propagate: each node adopts the most common label among its neighbors,
    // ties broken by the lexicographically smallest label for stability.
    for _ in 0..<passes {
      var changed = false
      for id in ordered {
        let neighbors = adjacency[id] ?? []
        if neighbors.isEmpty { continue }

        var counts: [String: Int] = [:]
        for n in neighbors {
          if let label = labels[n] { counts[label, default: 0] += 1 }
        }
        guard let best = counts.max(by: { lhs, rhs in
          lhs.value != rhs.value ? lhs.value < rhs.value : lhs.key > rhs.key
        })?.key else { continue }

        if labels[id] != best {
          labels[id] = best
          changed = true
        }
      }
      if !changed { break }
    }

    // Group node ids by final label.
    var groups: [String: [String]] = [:]
    for id in ordered {
      let label = labels[id] ?? id
      groups[label, default: []].append(id)
    }

    // Order clusters largest-first (ties by label) and renumber to contiguous ids.
    let orderedGroups = groups
      .sorted { lhs, rhs in
        lhs.value.count != rhs.value.count
          ? lhs.value.count > rhs.value.count
          : lhs.key < rhs.key
      }

    var assignment: [String: Int] = [:]
    var clusters: [Cluster] = []
    for (index, group) in orderedGroups.enumerated() {
      for id in group.value { assignment[id] = index }
      clusters.append(Cluster(id: index, memberIds: group.value))
    }

    return GraphClusters(assignment: assignment, clusters: clusters)
  }
}
