# Parallel-Agent Plan — Liquid Glass Reskin

Stream 0 (the design-system foundation) **has merged**: `Theme/OmiGlass.swift`,
`Theme/OmiSpace.swift`, `Theme/OmiMotion.swift`, two sheen tokens in
`Theme/OmiColors.swift`, and the shared `VisualEffectView` (de-duplicated out of
the floating bar). The shell chrome (sidebar, `NeoDesktopBanner`) and the two
floating overlays (`UsageLimitPopupView`, `TryAskingPopupView`) are already
reskinned as **reference call-sites**.

Everything below can run **concurrently**, one agent per stream. They touch
disjoint files; the only shared files (everything under `Theme/`) are **frozen**
— no stream may edit them. Spin up a separate worktree/bundle per stream.

---

## Shared preamble (prepend to every stream prompt)

> You are reskinning ONE screen of the Omi macOS desktop app (SwiftUI, Swift
> Package Manager) at `/Users/realtobyfu/Documents/omi/desktop/Desktop/Sources/`
> to the new "liquid glass" design system. The foundation has already merged —
> **do NOT edit any file under `Theme/`** and do not touch the floating bar.
>
> Build with: `xcrun swift build -c debug --package-path
> /Users/realtobyfu/Documents/omi/desktop/Desktop` (the `xcrun` prefix is
> required; never bare `swift build`, never `xcodebuild`).
>
> Design system you MUST use:
> - **Glass surfaces** (defined in `Theme/OmiGlass.swift`): `.omiGlass(.chrome)`
>   for headers / toolbars / section bars, `.omiGlass(.panel)` for cards that
>   float on a canvas, `.omiGlass(.popover)` for floating overlays.
> - **GLASS IS CHROME ONLY.** Never put `.omiGlass` on a `List` / `ScrollView` /
>   per-row / dense-content surface. Transcripts, task lists, long text, and form
>   fields stay on SOLID `OmiColors.background*` surfaces for legibility. This is
>   the #1 review rule.
> - **Color**: `OmiColors` tokens only — never a raw hex literal in a view.
> - **Spacing**: `OmiSpace` (4pt grid: `xxs/xs/sm/md/lg/xl/xxl`). **Radii**:
>   `OmiChrome` (`windowRadius/cardRadius/sectionRadius/controlRadius/chipRadius`).
> - **Motion**: `OmiMotion` (`hover/nav/overlay/springy`). Navigation and section
>   switches stay INSTANT; animate only user-caused state flips.
> - No `GeometryReader`, no `@Environment(\.horizontalSizeClass)`, no hardcoded
>   widths/breakpoints, no off-grid spacing. Both light and dark must read
>   correctly (tokens already adapt).
>
> Copy these reference call-sites:
> - Sidebar frost: `MainWindow/SidebarView.swift` → `.omiGlass(.sidebar, radius: 0)`.
> - Header chrome: `MainWindow/DesktopHomeView.swift` `NeoDesktopBanner` → `.omiGlass(.chrome, radius: 0)`.
> - Popover frame: `UsageLimitPopupView.swift` / `PostOnboardingPromptViews.swift` → `.omiGlass(.popover, radius:)`.
>
> Acceptance: add/update a **wide (~900pt) and narrow (~540pt) `#Preview`** for
> your screen, each viewable in light AND dark. Drag-resize from window floor to
> full screen must not truncate/overlap; chips wrap, rows restack. Compile clean.
>
> Verify end to end: build, then from `desktop/` run
> `OMI_APP_NAME="omi-glass-<screen>" ./run.sh`, jump to your screen with
> `./scripts/omi-ctl navigate <screen>`, and screenshot in BOTH appearances
> (toggle Settings → appearance). Confirm dense content sits on solid surfaces,
> not blur. Append a one-line user-facing note to `unreleased` in
> `desktop/CHANGELOG.json`.

---

## Stream A — Dashboard
> YOUR SCREEN: the home dashboard. Owns `MainWindow/Pages/DashboardPage.swift`
> and its widgets in `MainWindow/Components/` (`GoalsWidget`,
> `TodaysTasksWidget`, `DailyScoreWidget`, `FocusSummaryWidget`,
> `RecentConversationsWidget`). Float each widget **card** on `.omiGlass(.panel)`
> (replace the solid card backgrounds). The chat message list and chat input
> stay SOLID (dense text). Any section header → `.omiGlass(.chrome)`. Keep all
> widget behavior intact.

## Stream B — Conversations
> YOUR SCREEN: Conversations (list + detail). Owns
> `MainWindow/Pages/ConversationsPage.swift`. The list/section headers, search
> bar, and the detail header bar → `.omiGlass(.chrome)`. Conversation rows,
> transcript bodies, and extracted-item rows stay SOLID — they are text-dense.
> Do NOT glass the transcript.

## Stream C — Tasks
> YOUR SCREEN: Tasks. Owns `MainWindow/Pages/TasksPage.swift` and its task detail
> views. The page header / toolbar / filter bar → `.omiGlass(.chrome)`. `TaskRow`
> and the task list/columns stay SOLID. Preserve all existing `TaskRow` behavior
> (drag-reorder, swipe, inline edit, keyboard nav).

## Stream D — Memories
> YOUR SCREEN: Memories. Owns `MainWindow/Pages/MemoriesPage.swift`. Page header /
> search / filter-chips bar → `.omiGlass(.chrome)`. Memory cards that float on
> the canvas may use `.omiGlass(.panel)`, but keep text-heavy cards solid for
> legibility. Do NOT touch the `MemoryGraph/` subfolder.

## Stream E — Rewind
> YOUR SCREEN: Rewind. Owns `Rewind/UI/*`. Migrate the one existing
> `.ultraThinMaterial` in `Rewind/UI/RewindTimelineView.swift` (~line 100) to
> `.omiGlass(.chrome)`. Any floating timeline/search chrome → glass. Transcript
> and screenshot content stay solid. Do NOT change recording/storage logic
> (`Rewind/Core/*`, `Rewind/Services/*`).

## Stream F — Settings / Apps / Focus / Insight
> YOUR SCREEN: the secondary pages. Owns `MainWindow/Pages/SettingsPage.swift`,
> `AppsPage.swift`, `FocusPage.swift`, `InsightPage.swift`. Section headers, nav
> bars, and sticky toolbars → `.omiGlass(.chrome)`. Forms, settings rows, and the
> Apps connector list stay SOLID. This is a large surface — prioritize headers
> and any floating panels; do not glass dense form content.

## Stream G — Overlay cleanup + Floating-bar QA
> Owns `MainWindow/Components/GoalCelebrationView.swift` (apply
> `.omiGlass(.popover)` to its card frame if present). Then verify the floating
> bar (`FloatingControlBar/*`) still renders DARK and unchanged after the shared
> `VisualEffectView` move: run the app, trigger the bar, screenshot. The bar must
> NOT adopt app light/dark — it stays dark. Report any regression; fix only the
> floating-bar files if needed.

---

## Deferred to later waves (NOT part of this reskin)
Structural product changes from the strategy notes — scope separately once the
visual layer is stable: Rewind demoted from a tab to a provenance/evidence layer;
a **Review inbox** for uncertain captures; **persona/condition-aware onboarding**
(profession, ADHD/neurodivergence, goal selection → nudge intensity); a **task
inbox** to screen proposed tasks before they land; and building the missing brief
components (`SourceChip`, `StatusTag`, `ConfidenceBadge`, `AskComposer`,
`EntityAvatar`, `SegmentedProgress`, `ListeningPill`, `BadgedToolbarButton`).
