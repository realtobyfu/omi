# Liquid Glass Foundation

The shared design layer all screen reskins build on. Targets **macOS 14+**;
Apple's native Liquid Glass is used only as progressive enhancement on macOS 26+.

## Decisions
1. **Custom glass on macOS 14+**, built on `NSVisualEffectView`. On macOS 26 the
   same `.omiGlass(_:)` API swaps in Apple's native `.glassEffect()` behind
   `if #available(macOS 26, *)` — call sites never branch. Deployment target is
   never raised.
2. **Glass is restrained to chrome**: sidebar, toolbars/headers, floating
   overlays, and cards-on-a-canvas. Dense content (transcripts, task lists, long
   text) stays on solid, legible `OmiColors` surfaces.
3. **Critical constraint**: the main `Window` is opaque, so `.behindWindow`
   desktop blur is a no-op inside it. In-window glass uses `.withinWindow`
   (frosts the app's own layers). True `.behindWindow` is used only by the
   floating bar, whose panel window is transparent.

## Token files (`Desktop/Sources/Theme/`, frozen)
- **`OmiGlass.swift`** — the system:
  - `VisualEffectView` — shared `NSViewRepresentable` blur (also used by the floating bar).
  - `enum GlassLevel { sidebar, chrome, panel, popover, barOverlay }` — each
    resolves a material (`.sidebar` / `.headerView` / `.hudWindow` / `.popover`),
    a blending mode (`.withinWindow` everywhere except `.barOverlay`), a radius
    from `OmiChrome`, an adaptive `OmiColors` tint (0.18–0.35 opacity), a hairline,
    and a shadow.
  - `.omiGlass(_ level:radius:blending:)` — view modifier mirroring `.omiPanel`
    (background + hairline overlay + shadow). Includes a preview fallback (solid
    tint) because `NSViewRepresentable` renders empty in Xcode previews.
  - `OmiGlassContainer { }` — `GlassEffectContainer` on macOS 26, passthrough below.
- **`OmiSpace.swift`** — closed 4pt grid (`xxs 4 … xxl 48`; `sm = 12` matches the
  app's dominant padding).
- **`OmiMotion.swift`** — `hover/nav/overlay/springy`; durations match existing inline literals.
- **`OmiColors.swift`** (extended) — two adaptive sheen tokens: `glassSheen`, `glassEdgeHi`.

## Applied so far (reference call-sites)
| Surface | File | Call |
|---|---|---|
| Sidebar rail | `MainWindow/SidebarView.swift` | `.omiGlass(.sidebar, radius: 0)` |
| Neo upgrade banner | `MainWindow/DesktopHomeView.swift` (`NeoDesktopBanner`) | `.omiGlass(.chrome, radius: 0)` |
| Usage-limit popup | `UsageLimitPopupView.swift` | `.omiGlass(.popover, radius: 16)` |
| "Try asking" popup | `PostOnboardingPromptViews.swift` | `.omiGlass(.popover, radius: 28)` |
| Floating bar (dedup) | `FloatingControlBar/FloatingBackgroundModifier.swift` | shared `VisualEffectView`, bespoke dark look preserved |

The content container in `DesktopHomeView.mainContent` stays a **solid** gradient
— the legibility firewall: page content never renders on blur.

## Verify
1. `xcrun swift build -c debug --package-path /Users/realtobyfu/Documents/omi/desktop/Desktop`
2. `OMI_APP_NAME="omi-glass" ./run.sh` (seed auth via `./scripts/omi-auth-dump.sh && ./scripts/omi-auth-seed.sh com.omi.omi-glass`)
3. Toggle Settings → appearance; confirm sidebar/banner/overlays read in light AND dark.
4. Confirm the floating bar is still dark/unchanged.
