# Architecture Overview

`codeagents-quota-monitor` is structured as a two-target Swift 6 Package so all CLI parsing, reconciliation, alert/ready state logic, secure update verification, and CoreGraphics icon rendering live in a pure testable library (`QuotaMonitorCore`), while the macOS menu bar UI lives in a thin SwiftUI + AppKit shell (`CodeAgentsQuotaMonitorApp`).

## Directory Structure

```text
codeagents-quota-monitor/
├── Package.swift
├── HANDOFF.md                           # Living agent/maintainer handoff & release checklist
├── AGENTS.md                            # Agent quick-start entrypoint
├── scripts/
│   ├── build-app.sh                     # Native or --universal .app bundle & Info.plist generator
│   ├── release.sh                       # End-to-end signed/notarized .dmg + .zip + SHA256SUMS.txt
│   └── generate-announcement.py         # Self-contained HTML release poster generator
├── Sources/
│   ├── QuotaMonitorCore/                # Platform-clean core library (unit tested)
│   │   ├── Models/
│   │   │   └── QuotaModels.swift        # Domain models, BonusCreditInfo, QuotaReadyItem, AggregatedQuotaSummary
│   │   ├── Providers/
│   │   │   ├── CommandRunner.swift      # Async subprocess & JSON-RPC stdio transport + JSONExtractor
│   │   │   ├── AntigravityProvider.swift
│   │   │   ├── CodexProvider.swift
│   │   │   └── ClaudeProvider.swift
│   │   ├── Services/
│   │   │   ├── QuotaAggregator.swift    # Concurrent TaskGroup fan-out + QuotaRefreshReconciler
│   │   │   ├── QuotaFormatting.swift    # Percentage, reset countdowns, and menu bar rollover tooltips
│   │   │   └── UpdateService.swift      # HTTPS-allowlisted, SHA-256 & codesign-verified GitHub auto-updater
│   │   └── Rendering/
│   │       └── MenuBarIconRenderer.swift # Retina CoreGraphics menu bar renderer (bars, red alert, green Ready)
│   └── CodeAgentsQuotaMonitorApp/       # Native macOS SwiftUI + AppKit menu bar application
│       ├── CodeAgentsQuotaMonitorApp.swift
│       ├── StatusBarController.swift    # NSStatusItem + NSPopover + NSPopoverDelegate + Observation tracking
│       ├── QuotaStore.swift             # @MainActor @Observable state, timers, dismiss/watch/ready, updater
│       ├── PreviewSnapshotRenderer.swift # Headless ImageRenderer PNG generator
│       └── Views/
│           ├── MenuBarLabelView.swift
│           ├── QuotaPopoverView.swift   # TimelineView(15s), update/ready/critical/depleted banners, agent list
│           ├── AgentCardView.swift      # Agent card + expandable (i) bonus reset credit guide
│           ├── QuotaBucketRowView.swift # 5h/Weekly row + LOW/DEPLETED badge + bell watch toggle
│           └── SettingsInlineView.swift # Inline Preferences, auto-updater controls, Preview Mode picker
└── Tests/
    └── QuotaMonitorCoreTests/           # 6 Swift Testing suites (28 tests)
```

## Data Flow

```text
  [Periodic Timer / Wake / 15s Fast Retry / Manual Refresh]
                         │
                         ▼
              QuotaStore.refresh() (@MainActor)
                         │
                         ▼
            QuotaAggregator.fetchAll() (TaskGroup)
              ├── AntigravityProvider  ──▶ `agy usage --json` + `agy login --status`
              ├── CodexProvider        ──▶ `codex app-server --stdio` (JSON-RPC)
              └── ClaudeProvider       ──▶ `claude auth status`
                         │
                         ▼
         QuotaRefreshReconciler.reconcile(...)
           (retains last good active snapshot on transient errors, triggers 15s retry)
                         │
                         ▼
         QuotaStore.reconcileAlertAndReadyState(...)
           (tracks 0% depletion, watch toggles, recovery → green Ready notifications, 15m expiry)
                         │
                         ▼
           AggregatedQuotaSummary.compute(...)
              ├── Per-agent 5h & 7d stats (agentStats)
              ├── Active critical (1–10%), depleted (0%), and Ready notifications
              └── MenuBarPresentationMode (.bars / .criticalCapsule / .readyCapsule)
                         │
               ┌─────────┴─────────┐
               ▼                   ▼
       StatusBarController   QuotaPopoverView
     (MenuBarIconRenderer   (TimelineView 15s +
      + rollover tooltip)    AgentCardView)
```

## Design Principles

1. **Official Local Interfaces Only**: The app never reads private auth tokens, keychains, or undocumented browser cookies. It delegates authentication and API communication exclusively to the user's already-authenticated local CLIs.
2. **Strict Concurrency (Swift 6)**: All domain models, providers, and reconcilers conform to `Sendable`. Blocking subprocess I/O executes on background dispatch queues with hard timeouts and non-blocking `poll()` loops so the SwiftUI main actor never stalls.
3. **Resilient Parsing & Stale-While-Error Recovery**: `JSONExtractor` strips accidental CLI spinners or trailing terminal noise before JSON decoding. Companion desktop apps without CLIs report `.cliMissing(detectedApp:)` with official CLI setup links, and `QuotaRefreshReconciler` preserves the last known good active bars across transient CLI/network timeouts while automatically retrying after 15 seconds.
4. **Native macOS Menu Bar Fidelity & Zero-Idle-CPU Rendering**: `StatusBarController` hosts an `NSStatusItem` + `NSPopover` so native hover tooltips work reliably. `MenuBarIconRenderer` pre-rasterizes crisp 2x Retina icons to cached `NSBitmapImageRep` instances (`cacheMode = .always`, never lazy `drawingHandler` images) and `StatusBarController` deduplicates `button.image`, `button.toolTip`, and `effectiveAppearance` writes via `IconRenderKey` to prevent macOS `NSStatusItem._updateReplicants` CPU spin loops (`isTemplate = true` when healthy; `isTemplate = false` for amber/red bar highlights, dismissible red alert capsules, click-once / 15-minute emerald green `Ready` capsules, and teal sparkle `Reset!` capsules).
5. **Transparent, Verified Updates**: `GitHubUpdateService` restricts downloads to official HTTPS GitHub hosts, verifies `CryptoKit` SHA-256 digests against `SHA256SUMS.txt`, validates `codesign` & Apple `TeamIdentifier`, and performs an atomic swap and relaunch.
