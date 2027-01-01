# Project Handoff — `codeagents-quota-monitor`

> **Last Updated:** 2026-12-24  
> **Current Version:** `v0.5.5`  
> **Repository:** `https://github.com/d-ufrik/codeagents-quota-monitor` (MIT License, Open Source)  
> **Platform:** macOS 14.0+ (Sonoma+), Swift 6, SwiftUI + AppKit (`NSStatusItem` + `NSPopover`, `LSUIElement = true`)

This document is the single source of truth for any developer or AI agent taking over work on **`codeagents-quota-monitor`**. Update this file whenever you ship a release, change architecture, or add new project conventions.

---

## 1. Current State Snapshot

- **Latest release tag & `main`:** `v0.5.5`
- **Local installation:** `/Applications/codeagents-quota-monitor.app` (`v0.5.5`, Universal `arm64` + `x86_64`)
- **Manual-install fallback copy:** `~/Downloads/codeagents-quota-monitor.app` (`v0.5.5`)
- **Automated tests:** `32` tests across `7` Swift Testing suites (`swift test` — all passing)
- **Build & Release Pipeline (100% Local — NO GitHub Actions):**
  - **All** testing, Universal `.app` compilation, `.dmg`/`.zip` packaging, `SHA256SUMS.txt` generation, announcement poster rendering, `~/Downloads/` staging, and GitHub Release publishing are executed **locally** via `./scripts/release.sh --version <X.Y.Z> --publish`.
  - Remote GitHub Actions workflows (`.github/workflows/`) were intentionally removed — **never** add or run build/release workflows on GitHub runners.
- **Workspace note:** The active open-source git repo is `codeagents-quota-monitor/`. Any files in its parent prototype directory are legacy and superseded.

---

## 2. Release History Summary

| Version | Date | Key Changes |
| :--- | :--- | :--- |
| **`v0.1.0`** | 2026-12-19 | Initial native macOS SwiftUI menu bar app (`NSStatusItem` + `NSPopover`), official local CLI providers (`agy`, `codex`, `claude`), Single Icon & Per-Agent menu bar modes (active accounts only), hover rollover tooltips, `≤10%` red alert capsule, Universal `.app`/`.dmg`/`.zip` build & release scripts, `install.sh` YOLO installer, and self-contained HTML announcement poster. |
| **`v0.2.0`** | 2026-12-20 | Added `.cliMissing(detectedApp:)` companion desktop app detection (`Antigravity.app`, `ChatGPT.app`/`Codex.app`, `Claude.app`) with official CLI setup links, `Setup` status pill when 0 active CLIs exist, and transparent secure GitHub Releases auto-updater (`UpdateService.swift`: HTTPS allowlist, `CryptoKit` SHA-256 verification, `codesign`/TeamID validation, atomic swap & relaunch). |
| **`v0.2.1`** | 2026-12-20 | Fixed frozen launch-time `Date()` bug in `QuotaPopoverView` using `TimelineView(.periodic(from: .now, by: 15))` so relative countdowns (`in Xh Ym · HH:MM`) and `"Updated Xm ago"` always match wall-clock time. |
| **`v0.3.0`** | 2026-12-20 | Smart `0%` depleted behavior (returns menu bar to live multi-agent bars with empty red outline on the depleted slot so other active agents remain visible), 1-click **Dismiss** on `1%–10%` red alerts, per-bucket & global **Notify when ready** toggles, emerald green `✓ Ready` reset capsule + popover banner, and expanded Preferences preview modes (`Live`, `≤10%`, `0%`, `Ready`). |
| **`v0.3.1`** | 2026-12-20 | Green `✓ Ready` menu bar capsule clears immediately on the first click (returning to live bars while showing the green summary once inside the opened popover and clearing on `popoverDidClose`) and auto-expires after **15 minutes** if never clicked. |
| **`v0.3.2`** | 2026-12-21 | Added `QuotaRefreshReconciler` stale-while-error retention (keeps last known good active bars + cached email across up to 2 consecutive transient CLI/network timeouts and auto-retries in **15 seconds**), plus hardened `AntigravityProvider` so transient `agy login --status` timeouts or non-`SUCCESS` JSON never silently hide Antigravity as `.inactive`. |
| **`v0.3.3`** | 2026-12-24 | Parsed full Codex `rateLimitResetCredits.credits` metadata (`title`, `expiresAt`) into `BonusCreditInfo`, added a clickable **`(i)`** info button + hover tooltip + expandable inline guide beside Codex's `1 free reset credit` badge with expiration date, `/usage` → **Redeem reset** instructions, and direct `Open Usage Settings ↗` link. |
| **`v0.3.4`** | 2026-12-24 | Added `nextUpdateAt` tracking in `QuotaStore` and `QuotaFormatting.updatedStatusString(...)` so the popover footer shows `Updated Xm ago · next update at: HH:mm` (including 15s fast retries). |
| **`v0.4.0`** | 2026-12-28 | Added `EarlyResetDetector` + `QuotaBucketObservation` to detect surprise mid-day full quota resets before scheduled expiration (teal sparkle menu bar capsule `✦ CDX 5h Reset!`, `Surprise Quota Reset!` banner showing `prev% → new%`, tooltip, click-once/15m auto-clear, and Preferences toggle). |
| **`v0.5.0`** | 2026-12-29 | Added `LocalQuotaAPIServer` (`127.0.0.1:47821`, `Network.framework`, configurable port) serving cached JSON (`/health`, `/quotas`, `/quotas/{agent}`), `AgentSkillInstaller` managing `~/.agents/skills/agent-quotas/` (`SKILL.md`, `config.env`, single `scripts/get-quota.sh`), one-time popover prompt, always-available Settings install/reinstall/sync controls, and automatic `PORT` sync to `config.env`. |
| **`v0.5.1`** | 2026-12-29 | Enriched local API JSON with full agent data (`account`, `statusDetail`, `fetchedAt`, group `subtitle`, bucket `windowDurationMinutes`/`isDepleted`/`severity`/`resetInSeconds`/`resetDescription`, and complete `bonusInfo` free reset credit object) and expanded `agent-quotas` `SKILL.md` with full Antigravity & Codex JSON examples and field reference. |
| **`v0.5.2`** | 2026-12-29 | Redesigned `SettingsInlineView` into 4 clean grouped cards with **Agent Skill & Local API** at the top and all toggles, segmented pickers, and port controls strictly right-aligned. |
| **`v0.5.3`** | 2026-12-29 | Added atomic `quotas.json` mirror inside `~/.agents/skills/agent-quotas/` and automatic fallback in `scripts/get-quota.sh` so sandboxed agents (like Codex CLI) always get live quota JSON even when `127.0.0.1` TCP loopback is blocked. |
| **`v0.5.4`** | 2026-12-31 | Fixed ~100% idle CPU spin in `NSStatusItem._updateReplicants` by pre-rasterizing menu bar icons to a cached 2x Retina `NSBitmapImageRep` and deduplicating `button.image`, `button.toolTip`, and `effectiveAppearance` updates. |
| **`v0.5.5`** | 2026-12-31 | Flipped `Single Icon` mode to `Top=5h / Bottom=7d` (one column per active agent) so it matches `Per-Agent` mode and the popover card layout 1-to-1. |

---

## 3. Codebase Map

```text
codeagents-quota-monitor/
├── AGENTS.md                                  # Quick agent entrypoint & mandatory rules
├── HANDOFF.md                                 # This handoff document (update every release)
├── Package.swift                              # Swift 6 package (QuotaMonitorCore + app + tests)
├── README.md                                  # Public GitHub README (Install & Quick Start before Highlights)
├── CHANGELOG.md                               # Keep-a-Changelog release history
├── install.sh                                 # Public curl | sh YOLO installer
├── Resources/
│   ├── AppIcon.icns                           # Custom macOS app icon
│   └── Entitlements.plist                     # Hardened Runtime entitlements
├── scripts/
│   ├── build-app.sh                           # Builds native or --universal .app bundle
│   ├── release.sh                             # Full test + build + sign + dmg/zip + notarize + SHA256SUMS
│   └── generate-announcement.py               # Self-contained HTML poster generator (zero external deps)
├── docs/
│   ├── ARCHITECTURE.md                        # System architecture & data flow
│   ├── BUILDING.md                            # Local build & Login Items guide
│   ├── DISTRIBUTION.md                        # Apple Developer ID signing & notarization guide
│   ├── MENU_BAR_ICONS.md                      # Single Icon, Per-Agent, alert, 0%, and Ready semantics
│   ├── ADDING_PROVIDERS.md                    # Guide for adding new local coding agent providers
│   ├── announcement.html                      # Generated self-contained HTML release poster
│   └── images/                                # Sanitized Retina PNGs (never include real user emails)
├── Sources/
│   ├── QuotaMonitorCore/                      # Pure testable library (Sendable, macOS 14+)
│   │   ├── Models/QuotaModels.swift           # AgentKind, QuotaBucket, BonusCreditInfo, QuotaReadyItem, AggregatedQuotaSummary
│   │   ├── Providers/
│   │   │   ├── CommandRunner.swift            # Async subprocess runner + JSON-RPC stdio client + JSONExtractor
│   │   │   ├── AntigravityProvider.swift      # `agy usage --json` + `agy login --status` + onboarding tier
│   │   │   ├── CodexProvider.swift            # `codex app-server --stdio` JSON-RPC + reset credits metadata
│   │   │   └── ClaudeProvider.swift           # `claude auth status`
│   │   ├── Services/
│   │   │   ├── QuotaAggregator.swift          # Concurrent TaskGroup fan-out + QuotaRefreshReconciler
│   │   │   ├── QuotaFormatting.swift          # Percentages, reset countdowns, menuBarTooltip
│   │   │   └── UpdateService.swift            # Secure GitHub Releases checker/verifier/installer
│   │   └── Rendering/
│   │       └── MenuBarIconRenderer.swift      # CoreGraphics Retina renderer (bars, red alert, green Ready)
│   └── CodeAgentsQuotaMonitorApp/             # Thin native macOS SwiftUI + AppKit shell
│       ├── CodeAgentsQuotaMonitorApp.swift    # Entrypoint + --render-docs-assets / --render-previews CLI flags
│       ├── StatusBarController.swift          # NSStatusItem + NSPopover + NSPopoverDelegate + Observation tracking
│       ├── QuotaStore.swift                   # @MainActor @Observable state, timers, dismiss/watch/ready, updater
│       ├── PreviewSnapshotRenderer.swift      # Headless SwiftUI ImageRenderer PNG generator
│       └── Views/
│           ├── MenuBarLabelView.swift         # Accessibility helper wrapper
│           ├── QuotaPopoverView.swift         # TimelineView(15s), banners (update/ready/critical/depleted), cards
│           ├── AgentCardView.swift            # Agent card + expandable (i) bonus credit guide
│           ├── QuotaBucketRowView.swift       # Timeframe row + LOW/DEPLETED badge + bell watch toggle
│           └── SettingsInlineView.swift       # Inline Preferences + Auto-Updater + Preview Mode picker
└── Tests/QuotaMonitorCoreTests/               # 6 Swift Testing suites (28 tests)
    ├── AntigravityParserTests.swift
    ├── CodexParserTests.swift
    ├── ClaudeParserTests.swift
    ├── ProviderResilienceTests.swift
    ├── QuotaAlertAndIconTests.swift
    └── UpdateServiceTests.swift
```

---

## 4. Mandatory Rules & Release Checklist

Every contributor or agent shipping changes **MUST** follow all of these rules:

1. **100% Local Builds & Releases (NO GitHub Actions)**:
   - **Never** run or create GitHub Actions workflows for tests, builds, or releases. Everything runs locally via `./scripts/release.sh --version <X.Y.Z> --publish` (which tests, builds Universal `.app`, packages `.dmg`/`.zip` + `SHA256SUMS.txt`, stages `~/Downloads/codeagents-quota-monitor.app`, and uploads directly via `gh release create`).
2. **Semantic Versioning (`major.minor.patch`)**:
   - Bump according to change scope (`0.3.x` for fixes/small enhancements, `0.x.0` for major features).
   - Keep the version in sync across **all 4 locations**:
     1. `Sources/QuotaMonitorCore/Services/UpdateService.swift` (`fallbackVersion`)
     2. `scripts/build-app.sh` (`VERSION:-...`)
     3. `scripts/release.sh` (`VERSION:-...`)
     4. `scripts/generate-announcement.py` (`--version` default)
   - Update `CHANGELOG.md` and regenerate `docs/announcement.html` via:
     ```bash
     python3 scripts/generate-announcement.py --version <VERSION> --repo d-ufrik/codeagents-quota-monitor
     ```
2. **Privacy Gate (Open Source)**:
   - **Never** commit personal email addresses or local home directory paths (`/Users/<name>`) into the repository, tests, or `docs/images/`. Always use sanitized placeholders (`alex.dev@example.com`, `builder@example.dev`) and grep before committing.
3. **Visual Verification for UI Changes**:
   - Render updated Retina previews via `./.build/debug/codeagents-quota-monitor --render-docs-assets docs/images` and visually inspect every modified PNG before committing.
   - Always use `.buttonStyle(.plain)` (never `.borderless`) for custom SwiftUI buttons so `ImageRenderer` never draws yellow `⊘` artifacts.
4. **Menu Bar & Popover UX Invariants**:
   - Inactive/signed-out/uninstalled agents **never** appear in the menu bar icon and `showInactiveAgents` defaults to `false`.
   - Keep `README.md`'s `## Install & Quick Start` section immediately before `## Highlights`.
   - Keep the `curl ... | sh` YOLO installer command in `README.md` only — the HTML announcement poster advertises the `.app` download without copyable shell commands.
5. **Mandatory Local Staging (`~/Downloads/`) & Deployment**:
   - On every release, place the latest built `codeagents-quota-monitor.app` in **`~/Downloads/codeagents-quota-monitor.app`** (manual fallback if auto-update ever fails), install into `/Applications/codeagents-quota-monitor.app`, relaunch it, and verify `CFBundleShortVersionString`.
6. **Mandatory Aether Flash Validation & Performance Bug Audit**:
   - Before shipping **any** code change or release, **always delegate validation/verification to Aether Flash** (`aether-flash-delegate` skill) to audit the diff for:
     - **macOS `NSStatusItem` / AppKit CPU spins**: Never pass lazy `NSImage(size:flipped:drawingHandler:)` objects to `NSStatusItem.button.image` — always pre-rasterize to a cached `NSBitmapImageRep` (`cacheMode = .always`). Deduplicate `button.image`, `button.toolTip`, and `effectiveAppearance` KVO assignments so no-op updates never trigger replicant snapshot loops.
     - **Timer / observation loops**: Ensure timers, `withObservationTracking` blocks, and `TimelineView` schedules never self-trigger or run faster than needed.
     - **Subprocess / memory / concurrency bugs**: Check timeouts, task cancellation, `Sendable` safety, and proper cleanup of processes and `NWListener`/file handles.
7. **Mandatory Handoff Documentation**:
   - Update **`HANDOFF.md`** (and `docs/ARCHITECTURE.md` if modules/flows changed) whenever shipping a release or significant architectural change.

---

## 5. Essential Commands

### Test & Build (Sandbox-Safe SwiftPM)
```bash
CLANG_MODULE_CACHE_PATH=/tmp/clang-module-cache \
SWIFT_DRIVER_CACHE_PATH=/tmp/swift-cache \
swift test --disable-sandbox
```

### Render Sanitized Documentation Screenshots
```bash
CLANG_MODULE_CACHE_PATH=/tmp/clang-module-cache \
SWIFT_DRIVER_CACHE_PATH=/tmp/swift-cache \
swift build --disable-sandbox && \
./.build/debug/codeagents-quota-monitor --render-docs-assets docs/images
```

### Full Local Release & GitHub Publish (`.app` + `.dmg` + `.zip` + `SHA256SUMS.txt` + `~/Downloads/`)
```bash
CLANG_MODULE_CACHE_PATH=/tmp/clang-module-cache \
SWIFT_DRIVER_CACHE_PATH=/tmp/swift-cache \
SWIFT_BUILD_FLAGS=--disable-sandbox \
./scripts/release.sh --version 0.5.5 --publish
```

### Stage Fallback in `~/Downloads/` & Deploy Locally
```bash
rm -rf ~/Downloads/codeagents-quota-monitor.app && cp -R dist/codeagents-quota-monitor.app ~/Downloads/codeagents-quota-monitor.app
pkill -x codeagents-quota-monitor || true
rm -rf /Applications/codeagents-quota-monitor.app && cp -R dist/codeagents-quota-monitor.app /Applications/codeagents-quota-monitor.app
open /Applications/codeagents-quota-monitor.app
```

---

## 6. Known Technical Gotchas

- **Lazy `NSImage(drawingHandler:)` + `NSStatusItem` ~100% CPU bug (`v0.5.4`)**: On macOS 26, assigning a block-backed `NSImage(size:flipped:drawingHandler:)` to `NSStatusItem.button.image` and reassigning `button.image`/`button.toolTip` unconditionally caused `NSStatusItem._updateReplicants` → `_redrawReplicantSnapshot` to spin at **~99.7% CPU**. Always return a pre-rasterized 2x Retina `NSBitmapImageRep` (`cacheMode = .always`) from `MenuBarIconRenderer.render(...)` and deduplicate every `StatusBarController` property write with `IconRenderKey` / string equality.
- **Why `NSStatusItem` + `NSPopover` instead of SwiftUI `MenuBarExtra`**: `MenuBarExtra` ignores `.help(...)` hover tooltips and flattens colored menu bar text; `StatusBarController` gives exact native tooltips, Retina CoreGraphics `NSImage` template/non-template control, and `NSPopoverDelegate.popoverDidClose`.
- **Avoid nested `.popover(...)` inside `NSPopover`**: A nested SwiftUI popover inside a transient `NSPopover` often dismisses the parent popover or clips at screen edges. Use inline animated cards (like the `(i)` Codex credit guide in `AgentCardView.swift`).
- **Live relative timers**: `QuotaPopoverView` wraps its body in `TimelineView(.periodic(from: .now, by: 15))` so relative countdowns stay mathematically locked to wall-clock time across hours/days of uptime. Always pass `fixedNow` in headless screenshot previews.
- **Transient CLI timeouts**: `agy usage --json` occasionally hits backend `context deadline exceeded` stalls (~1% of polls). `QuotaRefreshReconciler` preserves the last known good `.active` snapshot across up to 2 transient errors and schedules a 15s fast retry.
- **No Apple Developer ID cert in local Keychain yet**: Local builds are ad-hoc signed; once a Developer ID cert and `notarytool` profile are added to the local macOS Keychain, pass `--sign` and `--notary-profile` to `./scripts/release.sh` for signed + notarized releases (`docs/DISTRIBUTION.md`).

---

## 7. Potential Next Enhancements (Backlog)

- Install Apple Developer ID certificate + `notarytool` profile in local Keychain for signed/notarized local releases (`docs/DISTRIBUTION.md`).
- Add an optional **Launch at Login** toggle (`SMAppService.mainApp`) in `SettingsInlineView.swift`.
- Expand `ClaudeProvider.swift` with rolling quota parsing once the `claude` CLI exposes structured usage endpoints.
- Support additional local coding agent providers using `docs/ADDING_PROVIDERS.md`.
