# PRD: Rewind → Provenance/Evidence Layer

> Saved here with the redesign docs (not the skill's default `tasks/`) to keep all
> redesign artifacts together. This is Stream M from `03-functional-streams.md`.
> Verification note: this is a macOS app, so "verify in browser" from the PRD
> template is adapted to "verify in the running app via `./run.sh --yolo` +
> agent-swift/screenshots, in light AND dark."

## 1. Introduction / Overview

Today "Rewind" is a destination tab: a screen-history browser users rarely open.
The recording it does (screenshots + on-screen transcription, stored locally) is
valuable, but as a *place* it competes for attention and contradicts Omi's goal of
turning capture into action.

This feature **inverts Rewind's role**: remove it as a navigation tab and instead
surface its data as **provenance** — small "here's the moment" evidence attached
to the things users actually act on (tasks, chat answers, memories). Example: next
to a task, a user can open *"you said this on Tuesday at 2:14 — here's the
screenshot and what was said."*

Moments are **derived on-demand by timestamp** from the existing local Rewind
store. No new database schema, no backend change, no cross-device sync. Recording
and the standalone rewind-only window (`--mode=rewind`) are **unchanged** — only
the sidebar tab and its navigation wiring are removed.

## 2. Goals

- Remove the Rewind sidebar tab and every piece of its in-app navigation wiring,
  with no dead links, orphaned shortcuts, or reachable-but-removed pages.
- Attach a provenance affordance to **tasks, chat answers, and memories** that
  opens a moment (screenshot + surrounding transcript snippet) for that item.
- Derive moments purely from the existing local store by timestamp — zero new
  schema, zero backend work.
- Keep recording and the standalone rewind-only window fully functional and
  controllable after the tab is gone.
- Degrade gracefully when no moment exists (recording was off/paused).

## 3. User Stories

> macOS verification: "verify in the running app" = build, `OMI_APP_NAME="omi-prov"
> ./run.sh --yolo`, exercise the surface, and screenshot in light AND dark.

### US-001: "Nearest screenshot" local-store accessor
**Description:** As a developer, I need to fetch the screenshot closest to an
absolute time so a moment can be derived from any item's `createdAt`.

**Acceptance Criteria:**
- [ ] Add `func screenshotNearest(to date: Date, within seconds: TimeInterval) throws -> Screenshot?` to the Rewind DB layer (`Rewind/Core/RewindDatabase.swift`), reusing the existing `Screenshot.timestamp` column and the `getScreenshots(from:to:limit:)` pattern.
- [ ] Returns the single closest screenshot inside the window; `nil` when none.
- [ ] Default window constant = 300s (±5 min), defined in one place.
- [ ] Runs off the main thread (GRDB read); no UI dependency.
- [ ] Typecheck/lint passes; unit-level sanity check with a seeded date.

### US-002: "Transcript snippet near time" accessor
**Description:** As a developer, I need the transcript lines around an absolute
time, accounting for segments being stored as relative session times.

**Acceptance Criteria:**
- [ ] Add an accessor that finds the transcription session whose `[startedAt, finishedAt]` contains `date` (or nearest), then returns the N segments (default 3 before/after) whose **absolute** time (`session.startedAt + segment.startTime`) is closest to `date`.
- [ ] Reuses `TranscriptionStorage.getSessionWithSegments(id:)` / `getSegments(sessionId:)`.
- [ ] Returns an ordered snippet with speaker labels and `isUser`; `nil`/empty when no session covers the time.
- [ ] Async, off main thread; typecheck passes.

### US-003: `MomentProvenance` service
**Description:** As a developer, I want one service that turns a timestamp (+
optional context) into a `Moment` value so all three surfaces share logic.

**Acceptance Criteria:**
- [ ] New `MomentProvenance` type with `func moment(for date: Date, conversationId: String?) async -> Moment?` composing US-001 + US-002.
- [ ] `Moment` value carries: screenshot reference, transcript snippet, `appName`, `windowTitle`, absolute `time`.
- [ ] Returns `nil` when neither a screenshot nor a transcript snippet is found.
- [ ] Lightweight per-session/per-timestamp cache so repeated row taps don't re-query.
- [ ] Typecheck passes.

### US-004: Moment popover UI
**Description:** As a user, I want a compact popover showing the screenshot and
what was said at that moment, so I can verify where a task/memory/answer came from.

**Acceptance Criteria:**
- [ ] New `MomentPopoverView(moment:)` renders a screenshot thumbnail (reuse `Rewind/UI/ScreenshotThumbnailView.swift`) + the transcript snippet + a meta line (app / window / formatted time).
- [ ] Header phrasing follows the brief: e.g. "Captured Tue 2:14 PM · <App>".
- [ ] Chrome uses the shipped glass system: `.omiGlass(.popover)`, `OmiColors`/`OmiSpace`/`OmiMotion` tokens, no raw hex.
- [ ] Empty/fallback state when `moment == nil`: "No moment available — recording may have been off."
- [ ] Wide + narrow `#Preview`, correct in light AND dark.
- [ ] Verify in the running app.

### US-005: Provenance affordance on tasks
**Description:** As a user, I want a moment link on a task so I can see the moment
it came from.

**Acceptance Criteria:**
- [ ] `TaskRow` (`MainWindow/Pages/TasksPage.swift`) shows a small provenance icon in its trailing area when a moment exists for `task.createdAt` (pass `task.conversationId` through).
- [ ] Tap opens `MomentPopoverView`; derivation is lazy (on appear or on tap), not eager for the whole list.
- [ ] Icon hidden (or disabled with tooltip) when no moment exists; existing TaskRow behavior (drag/swipe/inline-edit/chat indicator) unchanged.
- [ ] Typecheck passes; verify in the running app in light + dark.

### US-006: Provenance affordance on memories
**Description:** As a user, I want the same moment link on a memory.

**Acceptance Criteria:**
- [ ] Memory rows in `MainWindow/Pages/MemoriesPage.swift` (and the Review-inbox rows if Stream H has shipped) show the affordance keyed on `memory.createdAt` + `conversationId`.
- [ ] Uses `sourceApp`/`windowTitle`/`contextSummary` for the popover meta when present.
- [ ] Same hidden/disabled fallback; typecheck passes; verify in light + dark.

### US-007: Provenance on chat answers (extend citations)
**Description:** As a user, I want a chat answer to link to the moment behind it.

**Acceptance Criteria:**
- [ ] Add a `.moment` case to `CitationSourceType` in `Providers/ChatProvider.swift`.
- [ ] Chat answers render a moment provenance chip (extend `MainWindow/Components/CitationCardView.swift`) that opens `MomentPopoverView` using the answer/citation `createdAt` (+ `conversationId`).
- [ ] Existing conversation/memory citations are unaffected.
- [ ] Typecheck passes; verify in the running app in light + dark.

### US-008: Remove the Rewind tab + all navigation wiring
**Description:** As a user, I should no longer see a Rewind tab, and nothing in
the app should reference it — but recording and the standalone window keep working.

**Acceptance Criteria:**
- [ ] Remove `.rewind` from `SidebarNavItem` (`MainWindow/SidebarView.swift`): the enum case, the `mainItems` entry, the `requiredTier` case, and the rewind `NavItem` render block (incl. the pulsing `SidebarRewindIcon`).
- [ ] Remove `DesktopHomeView.swift` `PageContentView` `case 7: RewindPage(...)`, the `visibleRawValues` tier-redirect entry for rewind, and the `.navigateToRewind` / `.navigateToRewindNotes` / tab-only `.rewindPageDidLoad` observers.
- [ ] Remove the `Cmd+5` "Rewind" menu shortcut in `OmiApp.swift`.
- [ ] No build references to a rewind tab remain; navigating by any old path (shortcut/notification) does not land on a removed page.
- [ ] Recording still runs; `--mode=rewind` standalone window + `RewindOnlyView` + `RewindPage` still build and launch. Verify by launching `--mode=rewind`.

### US-009: Preserve recording controls + repoint the global hotkey
**Description:** As a user, I must still be able to start/stop recording and reach
Rewind settings without the tab.

**Acceptance Criteria:**
- [ ] Audit that screen-capture/audio toggles + Rewind settings are reachable via the status-bar menu and Settings; if any control was reachable ONLY from the tab, add a Settings entry point.
- [ ] Repoint the `Ctrl+Opt+R` global hotkey (`AppDelegate` in `OmiApp.swift`) to open/focus the standalone rewind-only window instead of the removed tab (or remove it — see Open Questions).
- [ ] Verify recording start/stop works end-to-end after the tab removal.

## 4. Functional Requirements

- **FR-1:** Add a local-store accessor returning the screenshot nearest a given `Date` within a bounded window (default ±300s), else `nil`. Reuse `Screenshot.timestamp`.
- **FR-2:** Add a transcript-snippet accessor: locate the session containing (or nearest) the `Date`, convert relative segment times to absolute via `session.startedAt + segment.startTime`, and return the surrounding segments.
- **FR-3:** A `MomentProvenance` service composes FR-1/FR-2 into a `Moment` (screenshot, snippet, appName, windowTitle, time); returns `nil` when no data exists; caches results.
- **FR-4:** A `MomentPopoverView` renders screenshot thumbnail + snippet + meta, in the glass design system, with a `nil` fallback state.
- **FR-5:** `TaskRow` shows a provenance affordance (lazy-derived) keyed on `task.createdAt` (+ `conversationId`); hidden/disabled when no moment.
- **FR-6:** Memory rows (MemoriesPage + Review inbox) show the same affordance keyed on `memory.createdAt`.
- **FR-7:** Chat citations gain a `.moment` source type; chat answers render a moment chip opening the popover.
- **FR-8:** Remove the Rewind sidebar tab and ALL navigation wiring (enum case, mainItems, requiredTier, NavItem block, PageContentView case 7, tier-redirect entry, Cmd+5, navigateToRewind/navigateToRewindNotes observers).
- **FR-9:** Preserve recording, `Rewind/Core`, `Rewind/Services`, `RewindPage`, `RewindOnlyView`, and the `--mode=rewind` window untouched.
- **FR-10:** Keep recording on/off + Rewind settings reachable without the tab; add a Settings entry if needed.
- **FR-11:** Repoint `Ctrl+Opt+R` to the standalone rewind-only window (default) instead of the removed tab.
- **FR-12:** Never show a broken affordance — when no moment exists, hide it or disable with a tooltip.

## 5. Non-Goals (Out of Scope)

- No new database schema, no migration, no backend changes, no cross-device provenance.
- Not removing recording, OCR/transcription, the rewind-only window, or `Rewind/Core`/`Rewind/Services`.
- No moment editing — provenance is read-only evidence.
- No in-popover timeline scrubber or multi-frame playback (single moment + small snippet only).
- No provenance on goals / insights / focus surfaces in v1.

## 6. Design Considerations

- Reuse `Rewind/UI/ScreenshotThumbnailView.swift` and `RewindTimelinePlayerView`'s `frameDisplay`/`frameInfo`; extend `CitationCardView` rather than fork it.
- Popover uses the shipped liquid-glass system (`.omiGlass(.popover)`), `OmiColors`/`OmiSpace`/`OmiMotion`; correct in light + dark; wide + narrow previews.
- Affordance is small and unobtrusive (e.g. an SF Symbol like `camera.viewfinder` or `clock`) shown only when a moment exists.
- Popover header follows the brief's voice ("Captured Tue 2:14 PM · <App>").

## 7. Technical Considerations

- **Relative vs absolute time:** transcript segments store `startTime`/`endTime` relative to their session; compute absolute time from `session.startedAt`. Screenshots are absolute (`Screenshot.timestamp`).
- **Screenshot storage:** frames may be legacy `imagePath` or `videoChunkPath` + `frameOffset`; `ScreenshotThumbnailView` already handles extraction — reuse it, don't decode manually.
- **Recording gaps:** recording can be paused/off, so some items legitimately have no moment — every surface must handle `nil`.
- **Performance:** derive lazily (on appear/tap) with a small cache; never eager-derive for a whole list. Keep GRDB reads off the main thread.
- **Matching window:** ±5 min default; if multiple screenshots qualify, pick nearest by time (consider `focusStatus == "focused"` as a tiebreaker).

## 8. Success Metrics

- A task/memory/chat answer created while recording was on shows a working moment in ≤1 tap; popover opens in <300ms.
- After tab removal: zero dead navigation, zero orphaned shortcuts, no reachable removed page; recording start/stop still works.
- Popover and affordances read correctly in both light and dark.

## 9. Open Questions

- `Ctrl+Opt+R` after tab removal: repoint to the standalone rewind-only window (proposed default) or remove entirely?
- Should provenance later extend to goals/insights/focus?
- Cache granularity: per-session vs per-item moment cache?
- Privacy: should a "don't link screenshots" setting suppress provenance?
- Tiebreaker when multiple screenshots fall in the window — nearest-in-time vs most-"focused" frame?
