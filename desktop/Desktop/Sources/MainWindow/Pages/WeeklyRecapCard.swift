import AppKit
import SwiftUI

// MARK: - Weekly Recap (Screen 3 — the demoted brain map)
//
// A fixed ~340pt shareable "postcard" that answers the brain map's only real
// job — "look what omi knows about me" — as a generated artifact, not a
// destination. Reached from a toolbar Share button on the dashboard.
//
// The constellation is purely decorative: fixed node positions + a few edges
// drawn with `Canvas`. It is intentionally NOT physics-driven — do not import
// `MemoryGraph/ForceDirectedLayout2D`. This is a postcard, not a graph.
//
// No interaction beyond Share. The card renders to a static image via
// `ImageRenderer` for the Share action.

// MARK: - Stats

/// The three figures shown on the recap card, plus the week's date range.
///
/// `newMemories` is sourced exactly from the memories the user accrued this
/// week. `newPeople` and `promisesKept` are best-effort approximations derived
/// from the data that's readily reachable on the desktop (memory contents and
/// completed tasks) — the app has no first-class "person" or "promise" model.
struct WeeklyRecapStats: Equatable {
  var newMemories: Int
  var newPeople: Int
  var promisesKept: Int
  var weekStart: Date
  var weekEnd: Date

  /// "14 new memories · 3 new people · 1 promise kept"
  var statsLine: String {
    [
      Self.pluralized(newMemories, singular: "new memory", plural: "new memories"),
      Self.pluralized(newPeople, singular: "new person", plural: "new people"),
      Self.pluralized(promisesKept, singular: "promise kept", plural: "promises kept"),
    ].joined(separator: "  ·  ")
  }

  /// "Jun 9 – Jun 15" (year added only when the range spans a year boundary).
  var dateRangeLine: String {
    let f = DateFormatter()
    let spansYear = Calendar.current.component(.year, from: weekStart)
      != Calendar.current.component(.year, from: weekEnd)
    f.dateFormat = spansYear ? "MMM d, yyyy" : "MMM d"
    return "\(f.string(from: weekStart)) – \(f.string(from: weekEnd))"
  }

  private static func pluralized(_ count: Int, singular: String, plural: String) -> String {
    "\(count) \(count == 1 ? singular : plural)"
  }

  /// The current week, defined as the trailing 7 days ending today (inclusive).
  static func currentWeek(now: Date = Date(), calendar: Calendar = .current) -> (start: Date, end: Date) {
    let end = calendar.startOfDay(for: now)
    let start = calendar.date(byAdding: .day, value: -6, to: end) ?? end
    return (start, calendar.date(byAdding: .day, value: 1, to: end) ?? now)
  }

  /// Compute the recap from the data the app already has on hand.
  ///
  /// - `newMemories`: memories created within the week — an exact count.
  /// - `newPeople`: best-effort. Distinct capitalized proper-noun-ish tokens
  ///   mentioned in this week's memory contents (the desktop has no person
  ///   model), capped so the figure stays plausible on the card.
  /// - `promisesKept`: best-effort. Tasks completed within the week — the
  ///   closest stand-in for a "promise kept" the task store exposes.
  static func compute(
    memories: [ServerMemory],
    completedTasks: [TaskActionItem],
    now: Date = Date(),
    calendar: Calendar = .current
  ) -> WeeklyRecapStats {
    let week = currentWeek(now: now, calendar: calendar)
    let inWeek: (Date) -> Bool = { $0 >= week.start && $0 < week.end }

    let weekMemories = memories.filter { inWeek($0.createdAt) }
    let newMemories = weekMemories.count

    let newPeople = distinctPeopleMentioned(in: weekMemories)

    let promisesKept = completedTasks.filter { task in
      guard let completedAt = task.completedAt else { return false }
      return inWeek(completedAt)
    }.count

    return WeeklyRecapStats(
      newMemories: newMemories,
      newPeople: newPeople,
      promisesKept: promisesKept,
      weekStart: week.start,
      // Footer shows the inclusive last day, not the exclusive upper bound.
      weekEnd: calendar.date(byAdding: .day, value: -1, to: week.end) ?? week.end
    )
  }

  /// Approximate the number of distinct people referenced this week by scanning
  /// memory contents for capitalized, multi-letter tokens that aren't common
  /// sentence-leading words. Heuristic on purpose — see the doc comment above.
  private static func distinctPeopleMentioned(in memories: [ServerMemory]) -> Int {
    let stopwords: Set<String> = [
      "The", "This", "That", "They", "Their", "There", "Then", "These", "Those",
      "You", "Your", "Yours", "When", "What", "Where", "Which", "While", "With",
      "And", "But", "For", "From", "Into", "Over", "After", "Before", "Today",
      "Tomorrow", "Yesterday", "Omi", "User", "Monday", "Tuesday", "Wednesday",
      "Thursday", "Friday", "Saturday", "Sunday", "January", "February", "March",
      "April", "May", "June", "July", "August", "September", "October",
      "November", "December", "AI", "OK", "Yes", "No", "Not", "His", "Her",
      "Its", "Our", "Was", "Were", "Are", "Has", "Have", "Had", "Will", "Can",
      "Should", "Would", "Could",
    ]

    var names: Set<String> = []
    for memory in memories {
      // Split on non-letters so "Sarah's" and "(Tom)" still yield the name.
      let tokens = memory.content.split { !$0.isLetter }
      for raw in tokens {
        let token = String(raw)
        guard token.count >= 2,
          let first = token.first, first.isUppercase,
          // All-caps tokens are usually acronyms, not names.
          token.dropFirst().contains(where: { $0.isLowercase }),
          !stopwords.contains(token)
        else { continue }
        names.insert(token)
      }
    }
    return names.count
  }
}

// MARK: - Constellation

/// A small, fixed (decorative) constellation. Positions are in a unit space
/// (0...1 on both axes) and scaled into the canvas at draw time. NOT physics.
private struct RecapConstellation {
  struct Node {
    let point: CGPoint
    /// Relative radius weight (0.6...1.4) — a little variety reads as "knowledge".
    let weight: CGFloat
  }

  /// 9 nodes at hand-placed positions — loosely centered, gently scattered.
  static let nodes: [Node] = [
    Node(point: CGPoint(x: 0.50, y: 0.46), weight: 1.40),  // 0 — anchor
    Node(point: CGPoint(x: 0.24, y: 0.30), weight: 0.95),  // 1
    Node(point: CGPoint(x: 0.74, y: 0.26), weight: 1.05),  // 2
    Node(point: CGPoint(x: 0.16, y: 0.62), weight: 0.80),  // 3
    Node(point: CGPoint(x: 0.40, y: 0.74), weight: 0.90),  // 4
    Node(point: CGPoint(x: 0.68, y: 0.70), weight: 0.85),  // 5
    Node(point: CGPoint(x: 0.86, y: 0.52), weight: 0.75),  // 6
    Node(point: CGPoint(x: 0.62, y: 0.14), weight: 0.65),  // 7
    Node(point: CGPoint(x: 0.34, y: 0.16), weight: 0.70),  // 8
  ]

  /// Edges as index pairs — a few connections radiating from the anchor.
  static let edges: [(Int, Int)] = [
    (0, 1), (0, 2), (0, 4), (0, 5),
    (1, 8), (2, 7), (2, 6), (3, 4), (5, 6),
  ]
}

private struct ConstellationView: View {
  var body: some View {
    Canvas { context, size in
      let nodes = RecapConstellation.nodes
      let baseRadius = min(size.width, size.height) * 0.024

      func resolve(_ p: CGPoint) -> CGPoint {
        // Inset so glow doesn't clip at the edges.
        let inset: CGFloat = 0.10
        return CGPoint(
          x: (inset + p.x * (1 - 2 * inset)) * size.width,
          y: (inset + p.y * (1 - 2 * inset)) * size.height
        )
      }

      // Edges (drawn first, behind the nodes).
      var edgePath = Path()
      for (a, b) in RecapConstellation.edges {
        edgePath.move(to: resolve(nodes[a].point))
        edgePath.addLine(to: resolve(nodes[b].point))
      }
      context.stroke(
        edgePath,
        with: .color(OmiColors.purplePrimary.opacity(0.32)),
        lineWidth: 1
      )

      // Nodes with a soft purple glow.
      for node in nodes {
        let center = resolve(node.point)
        let r = baseRadius * node.weight
        let glowRect = CGRect(x: center.x - r * 2.2, y: center.y - r * 2.2, width: r * 4.4, height: r * 4.4)
        context.fill(
          Circle().path(in: glowRect),
          with: .radialGradient(
            Gradient(colors: [OmiColors.purplePrimary.opacity(0.28), OmiColors.purplePrimary.opacity(0)]),
            center: center,
            startRadius: 0,
            endRadius: r * 2.2
          )
        )
        let dotRect = CGRect(x: center.x - r, y: center.y - r, width: r * 2, height: r * 2)
        context.fill(Circle().path(in: dotRect), with: .color(OmiColors.purpleLight))
        context.stroke(
          Circle().path(in: dotRect),
          with: .color(OmiColors.glassEdgeHi.opacity(0.5)),
          lineWidth: 0.5
        )
      }
    }
    .accessibilityHidden(true)
  }
}

// MARK: - Card

/// The shareable card itself. Fixed ~340pt wide so the rendered image is stable
/// regardless of window size. This view is what `ImageRenderer` captures.
struct WeeklyRecapCard: View {
  let stats: WeeklyRecapStats

  static let cardWidth: CGFloat = 340

  var body: some View {
    VStack(alignment: .leading, spacing: OmiSpace.md) {
      // Eyebrow + title
      VStack(alignment: .leading, spacing: OmiSpace.xxs) {
        Text("WEEKLY RECAP")
          .scaledFont(size: 11, weight: .semibold)
          .tracking(1.4)
          .foregroundColor(OmiColors.purplePrimary)
        Text("Your mind this week")
          .scaledFont(size: 22, weight: .bold)
          .foregroundColor(OmiColors.textPrimary)
          .fixedSize(horizontal: false, vertical: true)
      }

      // Decorative constellation
      ConstellationView()
        .frame(height: 168)
        .frame(maxWidth: .infinity)
        .background(
          RoundedRectangle(cornerRadius: OmiChrome.sectionRadius, style: .continuous)
            .fill(OmiColors.backgroundTertiary.opacity(0.6))
        )
        .overlay(
          RoundedRectangle(cornerRadius: OmiChrome.sectionRadius, style: .continuous)
            .stroke(OmiColors.border.opacity(0.4), lineWidth: 1)
        )

      // Stats line
      Text(stats.statsLine)
        .scaledFont(size: 13, weight: .medium)
        .foregroundColor(OmiColors.textSecondary)
        .multilineTextAlignment(.leading)
        .fixedSize(horizontal: false, vertical: true)

      Rectangle()
        .fill(OmiColors.border.opacity(0.5))
        .frame(height: 1)

      // Footer: date range + wordmark
      HStack(alignment: .center) {
        Text(stats.dateRangeLine)
          .scaledFont(size: 12, weight: .medium)
          .foregroundColor(OmiColors.textTertiary)
        Spacer(minLength: OmiSpace.sm)
        Text("omi")
          .scaledFont(size: 13, weight: .bold)
          .foregroundColor(OmiColors.textQuaternary)
      }
    }
    .padding(OmiSpace.lg)
    .frame(width: Self.cardWidth, alignment: .leading)
    .background(
      RoundedRectangle(cornerRadius: OmiChrome.cardRadius, style: .continuous)
        .fill(
          LinearGradient(
            colors: [
              OmiColors.backgroundSecondary,
              OmiColors.backgroundRaised,
            ],
            startPoint: .topLeading,
            endPoint: .bottomTrailing
          )
        )
    )
    .overlay(
      RoundedRectangle(cornerRadius: OmiChrome.cardRadius, style: .continuous)
        .stroke(OmiColors.border.opacity(0.5), lineWidth: 1)
    )
    .clipShape(RoundedRectangle(cornerRadius: OmiChrome.cardRadius, style: .continuous))
  }
}

// MARK: - Presentation

/// The recap card centered on a quiet backdrop, with Share + Done chrome.
/// Presented as a sheet from the dashboard's toolbar Share button.
struct WeeklyRecapView: View {
  let stats: WeeklyRecapStats
  var onClose: () -> Void

  @State private var didCopy = false

  var body: some View {
    VStack(spacing: OmiSpace.lg) {
      WeeklyRecapCard(stats: stats)
        .shadow(color: .black.opacity(0.22), radius: 26, x: 0, y: 14)

      HStack(spacing: OmiSpace.sm) {
        Button(action: { onClose() }) {
          Text("Done")
            .scaledFont(size: 13, weight: .medium)
            .foregroundColor(OmiColors.textSecondary)
            .padding(.horizontal, OmiSpace.md)
            .padding(.vertical, OmiSpace.xs)
            .omiControlSurface(fill: OmiColors.backgroundTertiary, radius: OmiChrome.chipRadius)
        }
        .buttonStyle(.plain)

        Button(action: shareCard) {
          HStack(spacing: OmiSpace.xs) {
            Image(systemName: didCopy ? "checkmark" : "square.and.arrow.up")
              .scaledFont(size: 12, weight: .semibold)
            Text(didCopy ? "Copied" : "Share")
              .scaledFont(size: 13, weight: .semibold)
          }
          .foregroundColor(.white)
          .padding(.horizontal, OmiSpace.md)
          .padding(.vertical, OmiSpace.xs)
          .background(
            RoundedRectangle(cornerRadius: OmiChrome.chipRadius, style: .continuous)
              .fill(OmiColors.purplePrimary)
          )
        }
        .buttonStyle(.plain)
      }
    }
    .padding(OmiSpace.xxl)
    .frame(minWidth: 440, minHeight: 460)
    .background(OmiColors.backgroundPrimary)
  }

  /// Render the card to an `NSImage` and offer it via the system share sheet,
  /// falling back to copying the image to the pasteboard.
  @MainActor
  private func shareCard() {
    guard let image = renderCardImage() else { return }

    // Try the system share picker, anchored to the Share button's view.
    if let contentView = NSApp.keyWindow?.contentView {
      let picker = NSSharingServicePicker(items: [image])
      let anchor = NSRect(x: contentView.bounds.midX, y: contentView.bounds.midY, width: 1, height: 1)
      picker.show(relativeTo: anchor, of: contentView, preferredEdge: .minY)
      return
    }

    // Fallback: copy to pasteboard.
    NSPasteboard.general.clearContents()
    NSPasteboard.general.writeObjects([image])
    withAnimation(OmiMotion.overlay) { didCopy = true }
    DispatchQueue.main.asyncAfter(deadline: .now() + 1.6) {
      withAnimation(OmiMotion.overlay) { didCopy = false }
    }
  }

  @MainActor
  private func renderCardImage() -> NSImage? {
    let renderer = ImageRenderer(content: WeeklyRecapCard(stats: stats))
    renderer.scale = 2  // crisp on retina + when shared
    guard let cgImage = renderer.cgImage else { return nil }
    return NSImage(cgImage: cgImage, size: NSSize(width: WeeklyRecapCard.cardWidth, height: 0))
  }
}

// MARK: - Toolbar affordance

/// The quiet Share button that opens the weekly recap. Lives in the dashboard's
/// top-trailing corner; styled as restrained chrome, not a primary action.
struct WeeklyRecapShareButton: View {
  var action: () -> Void
  @State private var isHovering = false

  var body: some View {
    Button(action: action) {
      HStack(spacing: OmiSpace.xs) {
        Image(systemName: "square.and.arrow.up")
          .scaledFont(size: 12, weight: .semibold)
        Text("Recap")
          .scaledFont(size: 12, weight: .semibold)
      }
      .foregroundColor(isHovering ? OmiColors.textPrimary : OmiColors.textSecondary)
      .padding(.horizontal, OmiSpace.sm)
      .padding(.vertical, OmiSpace.xs)
      .omiControlSurface(
        fill: OmiColors.backgroundTertiary.opacity(isHovering ? 1.0 : 0.85),
        radius: OmiChrome.chipRadius,
        stroke: OmiColors.border.opacity(0.4)
      )
    }
    .buttonStyle(.plain)
    .onHover { hovering in
      withAnimation(OmiMotion.hover) { isHovering = hovering }
    }
    .help("Share your weekly recap")
  }
}

// MARK: - Previews

#Preview("Recap — Light") {
  WeeklyRecapView(
    stats: WeeklyRecapStats(
      newMemories: 14,
      newPeople: 3,
      promisesKept: 1,
      weekStart: Calendar.current.date(byAdding: .day, value: -6, to: Date()) ?? Date(),
      weekEnd: Date()
    ),
    onClose: {}
  )
  .preferredColorScheme(.light)
}

#Preview("Recap — Dark") {
  WeeklyRecapView(
    stats: WeeklyRecapStats(
      newMemories: 1,
      newPeople: 0,
      promisesKept: 2,
      weekStart: Calendar.current.date(byAdding: .day, value: -6, to: Date()) ?? Date(),
      weekEnd: Date()
    ),
    onClose: {}
  )
  .preferredColorScheme(.dark)
}
