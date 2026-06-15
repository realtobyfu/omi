# Functional Redesign — Agent Prompts (Waves)

These are the **product/feature** work-streams from `00-brief-and-context.md` —
distinct from the purely-visual glass reskin in `02-parallel-agent-plan.md`.

Unlike the reskin, these are **not all cleanly parallel**: they share new
components (Wave 1 must land first) and a few span the backend / need product
decisions (Wave 3 — write a PRD before coding). Dependencies are called out per
wave. Run Wave 2 concurrently only after Wave 1 merges.

---

## Shared preamble (prepend to every prompt below)

> You are implementing ONE feature work-stream of the Omi macOS desktop redesign
> (SwiftUI, SPM) at `/Users/realtobyfu/Documents/omi/desktop/Desktop/Sources/`.
> Read `desktop/docs/redesign/00-brief-and-context.md` first — the product thesis
> ("action is the moat") and the full screen brief. Follow it as direction,
> reconciling against the shipped app (don't blindly add what already exists).
>
> Build: `xcrun swift build -c debug --package-path
> /Users/realtobyfu/Documents/omi/desktop/Desktop` (the `xcrun` prefix is
> required). Run: `OMI_APP_NAME="omi-<feature>" ./run.sh --yolo` from `desktop/`.
>
> Design system (already shipped — use it, don't edit `Theme/`): glass via
> `.omiGlass(.chrome/.panel/.popover)` (chrome only; dense content stays solid);
> `OmiColors` tokens (no raw hex); `OmiSpace` 4pt grid; `OmiChrome` radii;
> `OmiMotion` (navigation stays instant, animate only user-caused state flips).
> Both light + dark; add wide (~900pt) + narrow (~540pt) `#Preview`s. Reuse the
> Wave-1 components (extend, don't fork). Append a one-line user-facing note to
> `unreleased` in `desktop/CHANGELOG.json`.

---

## Wave 1 — Shared components (BLOCKING, one agent, land first)

> Build the reusable components the brief references but that don't exist yet, in
> a new `MainWindow/Components/Kit/` folder, each token/glass-consistent with a
> wide+narrow light/dark `#Preview`. These are the dependency for Wave 2:
> - `SourceChip(source:)` — origin chip (mic / screen / desktop / phone /
>   manual), small icon + label. Source values come from `TaskActionItem.source`
>   and `ServerMemory.source` (see `APIClient.swift`).
> - `ConfidenceBadge(confidence:)` — medium/low pill driven by
>   `ServerMemory.confidence: Double` (high never renders a badge).
> - `StatusTag(...)` — open / done / kept / discarded states for tasks & memories.
> - `AskComposer(scope:onSubmit:)` — a pinned input reusing the look of the
>   existing `MainWindow/Components/ChatInputView.swift`, but reusable and
>   scopeable (to a conversation/entity).
> - `EntityAvatar(name:)` — initials/icon avatar for people/entities.
> - `SegmentedProgress`, `ListeningPill`, `BadgedToolbarButton` — per the brief.
>
> Match existing patterns: `FlowLayout` already exists (`AppsPage.swift`) — reuse
> it. Do not wire these into screens yet; just ship the kit + previews.

---

## Wave 2 — Feature screens (parallel, after Wave 1)

### Stream H — Review inbox
> Build the brief's Screen 1. A right-hand panel/sheet over the current screen
> (NOT a tab), opened from a toolbar tray badge. List pending captures =
> `ServerMemory` rows where `reviewed == false` and confidence is medium/low (see
> the memory model in `APIClient.swift` and `MainWindow/Pages/MemoriesPage.swift`
> for the existing fetch path). Each row: extracted text, one `SourceChip`, one
> `ConfidenceBadge`, and Keep / Edit / Discard. Edit = inline-editable text; Keep
> marks reviewed/kept; Discard removes — both animate the row out
> (`OmiMotion.overlay`) and decrement the toolbar badge. Wire Keep/Discard to the
> existing memory update/delete API. Empty state: "Inbox zero — high-confidence
> memories file themselves."

### Stream I — Conversations receipts + AskComposer
> Rework the detail in `MainWindow/Pages/ConversationsPage.swift` to the brief's
> "receipt" layout: header (title + timestamp), then two stacked sections —
> "What omi captured" (transcript, lightly styled, not chat bubbles) and "What
> omi pulled from it" (extracted tasks + memories as rows, each with `StatusTag`/
> `ConfidenceBadge`). Pin an `AskComposer` at the bottom scoped to this
> conversation. Keep the list grouped by day. Transcript + rows are dense → solid
> surfaces; header / search / composer = glass chrome. Data already exists on
> `ServerConversation` (`structured.actionItems`, `transcriptSegments`).

### Stream J — Tasks full page (Today / Later / No deadline)
> Restructure `MainWindow/Pages/TasksPage.swift` into the brief's sections —
> Today, Later, No deadline — each with a section label + count, reusing `TaskRow`
> exactly. `Stores/TasksStore.swift` already computes `overdueTasks`,
> `todaysTasks`, `tasksWithoutDueDate` — wire sections to those. Keep
> `.searchable`; add a filter/sort menu to the toolbar. "View all" from the
> dashboard `TodaysTasksWidget` lands here.

### Stream K — Weekly recap card (demoted brain map)
> Build the brief's Screen 3: a fixed ~340pt shareable card reached from a toolbar
> share button, rendered to a static image via `ImageRenderer`. Title "Your mind
> this week"; a small STATIC constellation (7–10 nodes at fixed positions, a few
> edges — decorative `Canvas`/`Path`, NOT physics-driven); one stats line ("14 new
> memories · 3 new people · 1 promise kept"); a date-range footer. No interaction
> beyond Share. **Do not port `MemoryGraph/ForceDirectedLayout2D` — this is a
> postcard.**

### Stream L — Apps connector list
> Rework `MainWindow/Pages/AppsPage.swift` to the brief's two-section `List`:
> Imports (Calendar, Email, Local files, Apple Notes, X, ChatGPT, Claude) and
> Exports (Notion, Obsidian, ChatGPT, Claude). Each row: icon, name, one-line
> description, trailing Connect / Sync now / Open. No cards, no grid — a clean
> grouped list in the content column.

---

## Wave 3 — Heavier / spec-first (write a PRD before coding — use `/prd`)

These touch data models, navigation, or the backend and involve product
decisions. Don't hand them straight to a coding agent — spec first.

### Stream M — Rewind → provenance/evidence layer
> Demote Rewind from a destination tab to infrastructure. Keep recording
> (`Rewind/Core`, `Rewind/Services`) but remove the Rewind sidebar tab and instead
> surface screenshot/transcript moments as PROVENANCE attached to tasks and chat
> answers ("you said this to TJ on Tuesday at 2:14, here's the moment"). Add a
> provenance affordance on `TaskRow` / chat citations that opens the specific
> moment. Spans navigation + data linking — **PRD first**, confirm scope before
> deleting the tab. (Brief anti-pattern: no Rewind tab, no screen-history browser.)

### Stream N — Persona/condition-aware onboarding
> Extend `OnboardingFlow.swift` (19-step flow) with persona steps: profession,
> personal conditions (ADHD / neurodivergence / Asperger's — opt-in, sensitive),
> goal selection → nudge intensity. Feed into a profile that tunes suggestion
> frequency/tone. Sensitive data — **PRD first** for storage/consent; keep every
> step skippable.

### Stream O — Memory layer + Task inbox
> (a) Task inbox: screen proposed tasks before they land (shares the Review-inbox
> panel from Stream H). (b) Memory layer: add attributes to the memory/context
> model for "model evolution." Both need backend coordination
> (`backend/utils/llm/memories.py`, `backend/utils/conversations/process_conversation.py`)
> — **PRD first**, coordinate desktop + backend.

---

## Ordering summary
- **Wave 1 (components)** blocks Wave 2.
- **Wave 2 (H–L)** runs concurrently after Wave 1; touches disjoint page files.
- **Wave 3 (M–O)** needs PRDs + backend; sequence after Wave 2 or in parallel by a
  separate track. Recommend generating PRDs with the `/prd` skill first.
