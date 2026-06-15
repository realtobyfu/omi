# Omi Desktop Redesign — Brief & Context

> **Status of this document:** the design-system brief below is **context to
> consider, not law.** It was written against an idealized app and conflicts in
> places with what's actually shipped — it assumes `NavigationSplitView`,
> `OmiType`/`OmiSpace`/`OmiMotion` scales, and components (`SourceChip`,
> `StatusTag`, `ConfidenceBadge`, `SegmentedProgress`, `ListeningPill`,
> `BadgedToolbarButton`, `AskComposer`, `EntityAvatar`) that **do not exist yet**.
> The current shell is a custom `HStack` sidebar + rounded content container with
> 13 pages, light/dark already wired via adaptive `OmiColors`. Treat the brief as
> direction; reconcile against reality per screen.
>
> The agreed **first task** is a liquid-glass visual foundation that also works in
> light mode (see `01-liquid-glass-foundation.md`), then a parallel-agent reskin
> (see `02-parallel-agent-plan.md`).

## Product thesis — action is the moat
Capture broadly, but provide **targeted suggestions**. Omi's differentiator is
*all-of-life capture*; the redesign's job is to turn captured context into
trustworthy, **actionable** surfaces (provenance-backed tasks and answers) rather
than dashboards and tabs the user never visits.

---

## Design-system brief (as provided)

**Stack.** macOS 14+, SwiftUI, zero dependencies. Native components first
(`NavigationSplitView`, `.searchable`, `List(.sidebar)`, `.toolbar`).

**Non-negotiable constraints.**
- Color only via `OmiColor` tokens. No raw hex in a view, ever. This is how
  light + dark stay free.
- Type only from the `OmiType` scale. Chrome at 11–12, body at 13, one 18pt title
  per screen.
- Spacing on the `OmiSpace` 4pt grid. Radii from `OmiRadius`.
- Motion = `OmiMotion`. Navigation/section switches are instant. Animate only
  state flips the user caused (check, commit, dismiss, resolve). Nothing ambient,
  nothing decorative.
- Resizing with the existing toolkit only: window floor + capped content column +
  `LazyVGrid(.adaptive)` + `ViewThatFits` + `FlowLayout`. No `GeometryReader`, no
  manual breakpoints, no hardcoded widths.
- Both appearances ship. Every screen has a wide and a narrow `#Preview`, and
  reads correctly in light and dark.

**Reuse, don't rebuild.** `SourceChip`, `StatusTag`, `ConfidenceBadge`,
`SegmentedProgress`, `ListeningPill`, `BadgedToolbarButton`, `FlowLayout`,
`AskComposer`, `EntityAvatar`. Extend a component for a variant; don't fork it.

**Build order.** (1) Review inbox — highest leverage, completes the trust loop.
(2) Conversations list + detail — the backbone, origin of every receipt. (3)
Weekly recap card — the demoted brain map. (4) Tasks full page — Today's triage,
extended. (5) Apps — lowest priority; a clean connector list is enough.

**Screen 1 — Review inbox.** Where uncertain captures wait instead of becoming
facts. A sheet/right-hand panel (not a tab), reached from a toolbar tray badge.
Each row: extracted text, one `SourceChip`, one `ConfidenceBadge` (medium/low
only), and Keep / Edit / Discard. Keep/Discard animate the row out and decrement
the badge. Empty state: "Inbox zero — high-confidence memories file themselves."
Data: `ReviewItem { text, source: Provenance, confidence: Confidence }`.

**Screen 2 — Conversations.** List (newest first, grouped by day) + detail
(push). Detail = title/timestamp header, then two stacked sections — "What omi
captured" (transcript, lightly styled) and "What omi pulled from it" (extracted
tasks/memories as rows with `StatusTag`/`ConfidenceBadge`). The canonical
"receipt" every chip elsewhere points back to. `AskComposer` pinned at the
bottom, scoped to the conversation. Data: `Conversation { title, start, duration,
source, transcript, extractedTasks, extractedMemories }`.

**Screen 3 — Weekly recap card.** The brain map's only real job ("look what omi
knows about me") as a generated artifact, not a destination. A fixed ~340pt card
on a quiet backdrop, reached from a toolbar share button, rendering to a static
shareable image. Title "Your mind this week"; a small static constellation (7–10
nodes, fixed positions — decorative, not physics-driven); one stats line; a date
footer. Do not port the force-directed layout. This is a postcard.

**Screen 4 — Tasks (full page).** Today's triage, unfiltered. Reuse `TaskRow`
exactly. Sections matching the store: Today, Later, No deadline, with counts.
Toolbar holds `.searchable` + a filter/sort menu. "View all" lands here.

**Screen 5 — Apps (low priority).** Two-section `List`: Imports (Calendar, Email,
Local files, Apple Notes, X, ChatGPT, Claude) and Exports (Notion, Obsidian,
ChatGPT, Claude). Each row: icon, name, one-line description, trailing
Connect / Sync now / Open. No cards, no grid.

**Acceptance (per screen).** Renders in light and dark. Wide (~900pt) and narrow
(~540pt) `#Preview`. Drag-resize from floor to full screen without truncating,
overlapping, or smearing edge-to-edge; chips wrap, rows restack, grids reflow. No
raw hex, no `GeometryReader`, no off-grid spacing.

**Acceptance (global).** Task: find what omi knows about a person, fix one thing,
delete one thing — under 30s, no dead ends. Tab/section switches instant; only
user-triggered flips animate.

**Anti-patterns — do not.** Add a Rewind tab or screen-history browser. Make any
progress indicator draggable/self-reported. Reintroduce the "Next step → Ask omi"
banner (suggestions live in the composer). Use cards-in-a-grid as a default (the
content column + grouped lists is the house pattern). Animate navigation, hovers
for their own sake, or anything ambient. Invent new accent colors or font sizes
(the scales are closed sets). Reach for `GeometryReader` or
`@Environment(\.horizontalSizeClass)`.

---

## Strategy notes (as provided)

**Where memories come from — three producers.** (1) Backend conversation
pipeline: after a conversation is processed,
`backend/utils/conversations/process_conversation.py` runs LLM memory extraction
(`utils/llm/memories.py`), de-duplicates against semantically similar existing
memories (keep / merge / keep-both), saves to Firestore (`users/{uid}/memories`),
and upserts each into Pinecone for semantic search. (Two more producers noted in
source.)

**Design Question #1 — the core interface.** Tasks + Goals: the slider's role is
unclear and could be redesigned. A sidebar to track progress fundamentally works
against Omi's goal. How prominent should chat be?

**Functionality tweak #1 — Rewind → infrastructure.** Broad capture is good, but
context must be harnessed. Demote Rewind from a destination to an evidence layer:
screenshots and transcript moments become **provenance attached to tasks and
answers** ("you said this to TJ on Tuesday at 2:14, here's the moment") rather
than a screenshot library nobody browses. Same data, inverted role — recording
keeps happening; the *tab* disappears.

**Functionality tweak #2 — Onboarding.** Persona-focused (profession) rather than
functionality-focused. Add personal conditions (ADHD / neurodivergence /
Asperger's). Add goal selection (self-improvement, better focus at work).

**Functionality tweak #3 — Memory layer.** (See producers above.) Re-engineer the
memory graph / context layer to provide attributes for *model evolution*.

**Functionality tweak #4 — Task restructuring.** Use an **Inbox** to screen
proposed tasks instead of adding them directly.

**Competitor studies.** limitless.ai (acquired by Meta), Granola, Siri AI
(personal context awareness). **UI studies.** Structured, Craft.

**Observations.** The "start recording" shortcut (Cmd+Enter) interferes with other
apps. Tab-switch transitions feel unnatural. Capturing local files feels intrusive.

**Additions.** Tailor to persona (neurodivergence, ADHD). Tailored
goals/preferences → nudge intensity. Companion apps ("Omi Notes") or smoother
interop with Craft/Obsidian (import from Obsidian).

**Notes from Craft.** Custom animation via system default transition; UIKit modal
presentation parameters for view-controller transitions.
