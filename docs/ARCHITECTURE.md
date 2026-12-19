# Architecture Overview

`codeagents-quota-monitor` is structured as a two-target Swift Package so all parsing, aggregation, alert rules, and CoreGraphics icon rendering live in a pure testable library (`QuotaMonitorCore`), while the macOS menu bar UI lives in a thin SwiftUI executable (`CodeAgentsQuotaMonitorApp`).

## Directory Structure

```text
codeagents-quota-monitor/
├── Package.swift
├── scripts/
│   └── build-app.sh                     # Release build + .app bundle & Info.plist generator
├── Sources/
│   ├── QuotaMonitorCore/                # Platform-clean core library (unit tested)
│   │   ├── Models/
│   │   │   └── QuotaModels.swift        # Normalized domain models & AggregatedQuotaSummary
│   │   ├── Providers/
│   │   │   ├── CommandRunner.swift      # Async subprocess & JSON-RPC stdio transport
│   │   │   ├── AntigravityProvider.swift
│   │   │   ├── CodexProvider.swift
│   │   │   └── ClaudeProvider.swift
│   │   ├── Services/
│   │   │   ├── QuotaAggregator.swift    # Concurrent TaskGroup fan-out across providers
│   │   │   └── QuotaFormatting.swift    # Percentage & relative/wall-clock reset formatting
│   │   └── Rendering/
│   │       └── MenuBarIconRenderer.swift # Retina CoreGraphics menu bar icon renderer
│   └── CodeAgentsQuotaMonitorApp/       # Native macOS SwiftUI MenuBarExtra application
│       ├── CodeAgentsQuotaMonitorApp.swift
│       ├── QuotaStore.swift             # @MainActor @Observable polling & preference store
│       ├── PreviewSnapshotRenderer.swift # Headless ImageRenderer PNG generator
│       └── Views/
│           ├── MenuBarLabelView.swift
│           ├── QuotaPopoverView.swift
│           ├── AgentCardView.swift
│           ├── QuotaBucketRowView.swift
│           └── SettingsInlineView.swift
└── Tests/
    └── QuotaMonitorCoreTests/           # Swift Testing suites
```

## Data Flow

```text
  [Periodic Timer / Wake / Manual Refresh]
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
         [AgentQuotaSnapshot] (normalized)
                     │
                     ▼
       AggregatedQuotaSummary.compute(...)
          ├── Per-agent 5h & 7d stats (agentStats)
          ├── Overall severity (healthy / warning / critical)
          └── Critical alert list (buckets <= threshold)
                     │
           ┌─────────┴─────────┐
           ▼                   ▼
   MenuBarLabelView     QuotaPopoverView
  (MenuBarIconRenderer)  (AgentCardView)
```

## Design Principles

1. **Official Local Interfaces Only**: The app never reads private auth tokens, keychains, or undocumented browser cookies. It delegates authentication and API communication exclusively to the user's already-authenticated local CLIs.
2. **Strict Concurrency (Swift 6)**: All domain models and providers conform to `Sendable`. Blocking subprocess I/O executes on background dispatch queues with hard timeouts and non-blocking `poll()` loops so the SwiftUI main actor never stalls.
3. **Resilient Parsing**: `JSONExtractor` strips accidental CLI spinners or trailing terminal escape characters before JSON decoding, and inactive/uninstalled agents degrade cleanly without affecting healthy providers or triggering false alerts.
4. **Guaranteed Color Fidelity in macOS Menu Bar**: Healthy icons render as native AppKit template images (`isTemplate = true`) so macOS automatically styles them for Light/Dark wallpapers; Warning and Critical (`≤ 10%`) icons render as explicit non-template CoreGraphics `NSImage` assets (`isTemplate = false`) so amber and crimson colors are never muted by `NSStatusItem`.
