# codeagents-quota-monitor

[![macOS 14+](https://img.shields.io/badge/macOS-14%2B-000000?logo=apple&logoColor=white)](https://www.apple.com/macos/)
[![Swift 6](https://img.shields.io/badge/Swift-6.0-F05138?logo=swift&logoColor=white)](https://swift.org/)
[![SwiftUI](https://img.shields.io/badge/UI-SwiftUI-007AFF)](https://developer.apple.com/xcode/swiftui/)
[![License: MIT](https://img.shields.io/badge/License-MIT-22C55E.svg)](./LICENSE)

A lightweight, native **macOS SwiftUI menu bar utility** that monitors local coding agent quotas in real time — without storing API keys, running cloud relays, or scraping web sessions.

`codeagents-quota-monitor` queries the official local CLIs installed on your Mac (**Antigravity**, **Codex**, and **Claude Code**), displays every agent's **5-hour / Daily rolling limit**, **Weekly (7-day) cap**, and **account type / plan**, and dynamically changes the macOS menu bar icon whenever any active quota approaches **≤ 10% remaining**.

<p align="center">
  <img src="docs/images/popover-overview.png" alt="codeagents-quota-monitor Dark Mode Popover" width="420" />
</p>

---

## Install & Quick Start

### Direct Download (`.app`)

Download the prebuilt **Universal macOS `.app`** (Apple Silicon + Intel, macOS 14+):

- **Direct `.dmg` Installer (drag `.app` to Applications):** [Download `codeagents-quota-monitor.app` (.dmg)](https://github.com/d-ufrik/codeagents-quota-monitor/releases/latest/download/codeagents-quota-monitor-macos-universal.dmg)
- **Direct `.zip` Archive (extract `.app` directly):** [Download `codeagents-quota-monitor.app` (.zip)](https://github.com/d-ufrik/codeagents-quota-monitor/releases/latest/download/codeagents-quota-monitor-macos-universal.zip)
- **All Releases & Checksums:** [GitHub Releases](https://github.com/d-ufrik/codeagents-quota-monitor/releases)

Open the `.dmg` (or unzip the `.zip`), move `codeagents-quota-monitor.app` into `/Applications`, and launch it — the quota gauge appears immediately in your macOS menu bar.

### YOLO One-Line Install

```bash
curl -fsSL https://raw.githubusercontent.com/d-ufrik/codeagents-quota-monitor/main/install.sh | sh
```

The installer downloads the latest Universal `.zip` from GitHub Releases, verifies its SHA-256 checksum, installs `codeagents-quota-monitor.app` into `/Applications`, and launches it in your menu bar (falling back to a local Swift build if `--from-source` is passed).

---

## Highlights

- **Two Selectable Menu Bar Icon Modes** (active accounts only — signed-out agents never clutter your taskbar):
  - **Single Icon**: Fits inside one compact 30pt icon — left column shows `5h` bars, right column shows `7d` weekly bars, with one row per active agent.
  - **Per-Agent**: Dedicated labeled side-by-side columns (`A`, `C`, `L`) with individual `5h` (top) and `7d` (bottom) gauges for each active agent.
- **Smart ≤ 10% Alerts, Live `0%` Bars & Green `Ready` Reset Notifications**:
  - When an active quota reaches **1%–10% remaining** (configurable to 10%, 15%, or 20%), the menu bar switches to a dismissible red alert capsule (e.g., `⚠ AGY 5h 8%`).
  - Once a bucket hits **`0%` depleted**, the menu bar automatically returns to live multi-agent bars (highlighting the depleted slot as an empty red outline) so you keep seeing your other active agents in real time.
  - Toggle **Notify when ready (`🔔`)** on any low or depleted quota (enabled automatically for `0%` quotas in Preferences) to get a vivid emerald green **`✓ CDX 5h Ready`** capsule in the menu bar the moment that account resets and is usable again.
- **Clear Timeframe & Account Distinction**:
  - Distinct visual badges for **5h / Daily Rolling** (`clock.fill`, teal) vs **Weekly Cap** (`calendar`, indigo).
  - Account email, authentication method, plan tier, and active model surfaced on every agent card (`Google OAuth` / `Google AI`, `ChatGPT` / `Plus`, `Anthropic` / `Not Signed In`).
- **100% Local & Privacy-First**: Reads strictly from your locally authenticated CLIs (`agy`, `codex`, `claude`) over standard CLI/JSON-RPC interfaces. Zero telemetry, zero external servers, zero credential extraction.
- **Hover Quick-Summary Tooltip**: Rolling your cursor over the menu bar icon immediately shows a native macOS tooltip listing each agent, plan tier, and exact live `5h` and `7d` remaining percentages without even clicking.
- **Transparent In-App Auto-Updates**: Built-in **Check for updates automatically** and **Check for Updates Now** in Preferences — downloads updates directly from GitHub Releases over HTTPS, verifies `CryptoKit` SHA-256 checksums + code signatures, and atomically swaps and relaunches in one click.
- **Smart CLI Setup Detection**: Recognizes when `Antigravity.app`, `ChatGPT.app`, or `Claude.app` is installed without its companion CLI (`agy`, `codex`, `claude`) and links straight to the official CLI setup docs.
- **Native macOS Integration**: Built with Swift 6 & SwiftUI (`NSStatusItem` + `NSPopover`, `LSUIElement = true`), automatic Light & Dark Mode support, configurable polling interval, wake-from-sleep refresh, and built-in Alert Preview Mode.
- **Local Quota API & `agent-quotas` Skill**: Serves cached quotas on `127.0.0.1:47821` (configurable port in Preferences) with a 1-click installable `~/.agents/skills/agent-quotas/` skill (single script `scripts/get-quota.sh <agent>` + auto-synced `config.env`).

---

## Menu Bar Icon States

<p align="center">
  <img src="docs/images/menubar-states.png" alt="Menu Bar Icon States in Dark and Light Mode" width="760" />
</p>

| State | Trigger | Menu Bar Behavior |
| :--- | :--- | :--- |
| **Single Icon** | Default compact mode (> 25% healthy) | One battery-sized monochrome icon showing one column per active agent split into **Top (`5h`)** and **Bottom (`7d`)** remaining bars (matching Per-Agent mode & the popover). |
| **Per-Agent** | Expanded taskbar mode (> 25% healthy) | Dedicated labeled columns (`A`, `C`, `L`) side-by-side for active accounts only, with `5h` (top) and `7d` (bottom) bars. |
| **Warning** | Any active bucket 11%–25% remaining | In both modes, **only** the affected agent and timeframe bar highlights in amber with an indicator dot; healthy agents remain monochrome. |
| **Critical (1%–10%)** | Unacknowledged active bucket 1%–10% remaining | Transforms into a dismissible vivid red capsule showing the exact agent, timeframe, and percentage (e.g., `⚠ AGY 5h 8%`). |
| **Depleted (`0%`)** | Active bucket hits 0% remaining | Automatically returns to live multi-agent bars so your other active agents stay visible, while the depleted slot renders as an empty red outline + red indicator dot. |
| **Ready Again** | Watched low/depleted bucket resets | Transforms into a vivid emerald green capsule (e.g., `✓ CDX 5h Ready`) until clicked once or after 15 minutes, then returns automatically to live multi-agent bars. |

> **What do the bars represent?** Each bar shows **remaining capacity** (100% = full bar, 0% = depleted). For agents with multiple model groups (such as Antigravity's *Gemini Models* and *Claude and GPT models*), each agent's `5h` bar reflects the **tightest (lowest remaining) 5h limit** across its groups and its `7d` bar reflects the **tightest weekly limit** — so you always see the real bottleneck you are closest to hitting. See [`docs/MENU_BAR_ICONS.md`](./docs/MENU_BAR_ICONS.md) for full details.

---

## Supported Coding Agents

| Agent | Local Probe Mechanism | Account & Plan Metadata | Quota Windows |
| :--- | :--- | :--- | :--- |
| **Antigravity (`agy`)** | `agy usage --json` + `agy login --status` | Email, `Google OAuth`, `Google AI` / `Enterprise` | Per-model-group `5h` + `Weekly` remaining & reset times |
| **Codex (`codex`)** | `codex app-server --stdio` JSON-RPC (`account/read`, `account/rateLimits/read`, `config/read`) | Email, `ChatGPT` / `API Key`, plan (`Plus`, `Pro`, `Team`, etc.), active model & reasoning effort, reset credits | `5h` primary + `Weekly` secondary remaining & reset times |
| **Claude Code (`claude`)** | `claude auth status` | Email, `Claude OAuth` / `API Key`, subscription tier — gracefully displays inactive state when not signed in | Ready when signed in; inactive accounts never trigger false alerts |

---

## Screenshots

<table>
  <tr>
    <td align="center"><b>Light Mode</b></td>
    <td align="center"><b>Critical ≤ 10% Alert (Dismissible)</b></td>
  </tr>
  <tr>
    <td><img src="docs/images/popover-light.png" alt="Light Mode Popover" width="360" /></td>
    <td><img src="docs/images/popover-alert.png" alt="Critical Alert Popover" width="360" /></td>
  </tr>
  <tr>
    <td align="center"><b>Depleted 0% (Live Bars + Notify Toggle)</b></td>
    <td align="center"><b>Quota Ready Again Notification</b></td>
  </tr>
  <tr>
    <td><img src="docs/images/popover-depleted.png" alt="Depleted 0% Popover" width="360" /></td>
    <td><img src="docs/images/popover-ready.png" alt="Quota Ready Again Popover" width="360" /></td>
  </tr>
</table>

---

## Build from Source

**Prerequisites:** macOS 14.0+ (Sonoma or later), Xcode 16+ / Swift 6.0+, and one or more local agent CLIs (`agy`, `codex`, `claude`).

```bash
git clone https://github.com/d-ufrik/codeagents-quota-monitor.git
cd codeagents-quota-monitor

# Run unit tests
swift test

# Build the macOS .app bundle (dist/codeagents-quota-monitor.app)
./scripts/build-app.sh

# Launch in your macOS menu bar
open dist/codeagents-quota-monitor.app
```

To build a signed, notarized Universal `.dmg` + `.zip` with your own Apple Developer ID, see [**Distribution Guide**](./docs/DISTRIBUTION.md).

---

## Documentation

- [**Building & Installation Guide**](./docs/BUILDING.md) — SwiftPM builds, Xcode project usage, `.app` bundling, Login Items, and troubleshooting.
- [**Distribution Guide (Apple Developer ID & Notarization)**](./docs/DISTRIBUTION.md) — Local Universal (`arm64` + `x86_64`) builds, Hardened Runtime signing, `notarytool` stapling, `.dmg` packaging, and local GitHub Release publishing.
- [**Architecture Overview**](./docs/ARCHITECTURE.md) — Module layout, CLI/JSON-RPC integration contracts, concurrency model, and state management.
- [**Menu Bar Icons & Alert Rules**](./docs/MENU_BAR_ICONS.md) — Deep dive into Single Icon vs Per-Agent modes, hover tooltips, remaining vs used semantics, and alert thresholds.
- [**Adding a New Agent Provider**](./docs/ADDING_PROVIDERS.md) — Guide to implementing `AgentQuotaProvider` for additional local coding agents.
- [**Announcement Poster**](./docs/announcement.html) — Self-contained HTML launch poster generated locally via `scripts/generate-announcement.py`.
- [**Contributing**](./CONTRIBUTING.md) · [**Changelog**](./CHANGELOG.md)

---

## License

Released under the [MIT License](./LICENSE).
