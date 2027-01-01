# Changelog

All notable changes to `codeagents-quota-monitor` will be documented in this file.

## [0.5.5] - 2026-12-31

### Fixed
- **Consistent `Single Icon` Axis Orientation**: Flipped `Single Icon` mode from `Left=5h / Right=7d` (rows = agents) to **`Top=5h / Bottom=7d` (columns = active agents)** so it matches **Per-Agent** mode and the popover card layout 1-to-1.

## [0.5.4] - 2026-12-31

### Fixed
- **Eliminated ~100% Idle CPU Usage (`NSStatusItem` Replicant Loop)**: Profiling the live app revealed macOS `NSStatusItem._updateReplicants` repeatedly re-executing the lazy CoreGraphics `NSImage` drawing handler. `MenuBarIconRenderer` now pre-rasterizes icons once to a cached 2x Retina `NSBitmapImageRep` (`cacheMode = .always`), and `StatusBarController` deduplicates `button.image`, `button.toolTip`, and `effectiveAppearance` updates so the app uses near-0% CPU when idle.

## [0.5.3] - 2026-12-29

### Fixed
- **Sandboxed Agent Support (`quotas.json` Fallback)**: Agents running inside network-restricted sandboxes (such as Codex CLI) can't reach `127.0.0.1` over TCP. `LocalQuotaAPIServer` now atomically mirrors the exact quota JSON snapshot to `~/.agents/skills/agent-quotas/quotas.json` on every refresh, and `scripts/get-quota.sh` tries the live HTTP API first and seamlessly falls back to `quotas.json` when loopback is blocked.

## [0.5.2] - 2026-12-29

### Improved
- **Redesigned Preferences Layout**: Organized Preferences into 4 clean, scannable cards with **Agent Skill & Local API** placed right at the top, **all toggles strictly right-aligned**, unified right-edge alignment for segmented pickers and port controls, and tighter, calmer copy.

## [0.5.1] - 2026-12-29

### Improved
- **Complete Agent Quota JSON Payload**: Enriched the local HTTP API (`/quotas` and `/quotas/{agent}`) to return every detail shown in the app — full `account` object (`email`, `accountType`, `planBadge`, `detailNote`), `statusDetail`, `fetchedAt`, per-group `subtitle` (models sharing each pool, e.g., Antigravity's Gemini vs Claude/GPT pools), per-bucket `windowLabel`, `windowDurationMinutes`, `isDepleted`, `severity`, `resetInSeconds`, `resetDescription`, and the complete `bonusInfo` free reset credit object (`label`, `title`, `summary`, `howToUse`, `expiresAt`, `actionURL`, `actionLabel`).
- **Expanded `agent-quotas` `SKILL.md` Output Reference**: Documented complete annotated JSON examples for both Antigravity (`agy`, showing both Gemini and Claude/GPT pools) and Codex (`codex`, showing full free reset credit metadata) plus a field-by-field reference table.

## [0.5.0] - 2026-12-29

### Added
- **Fast Local Loopback Quota API (`127.0.0.1:47821`)**: Zero-dependency `Network.framework` HTTP server (`LocalQuotaAPIServer`) serving cached in-memory quota JSON in sub-millisecond time (`GET /health`, `GET /quotas`, `GET /quotas/{agent}` with aliases `agy`/`antigravity`, `codex`/`cdx`, `claude`/`claude-code`). Toggle on/off and configure the port directly in **Preferences**.
- **`agent-quotas` Coding Agent Skill (`~/.agents/skills/agent-quotas/`)**: Installs a clean, single-script skill (`SKILL.md`, `config.env`, and `scripts/get-quota.sh`) allowing any coding agent to query its own remaining quotas with one argument (e.g., `get-quota.sh codex`, `get-quota.sh agy`, `get-quota.sh claude`).
- **One-Time Prompt, Missing-Skill Detection & Automatic Port Sync**: Offers a one-time **Install agent-quotas Skill** banner in the main popover (and always in **Preferences**), automatically detects when the skill is missing or deleted so it can be reinstalled, and automatically updates `PORT=` in `~/.agents/skills/agent-quotas/config.env` whenever you change the port in Settings.

## [0.4.0] - 2026-12-28

### Added
- **Surprise Early Quota Reset Monitor (`✦ Reset!`)**: Automatically detects when a provider grants an unscheduled full quota reset before its scheduled expiration (e.g., jumping ≥ 20% back to ≥ 90% with ≥ 10 minutes left on the previous reset clock). Surfaces a distinct teal sparkle capsule in the menu bar (`✦ CDX 5h Reset!`, clears on first click or after 15 minutes), a **`Surprise Quota Reset!`** banner in the popover showing `prev% → new%`, tooltip support, and a Preferences toggle (**Notify on surprise early quota resets**, enabled by default).

## [0.3.4] - 2026-12-24

### Added
- **Next Scheduled Update Time in Footer**: The popover footer now displays when the next automatic refresh will run right beside the last-updated label (e.g., `Updated 2m ago · next update at: 19:13`), including 15-second fast retries after transient CLI errors.

## [0.3.3] - 2026-12-24

### Added
- **Codex Free Reset Credit Info (`(i)`) & Expiration Details**: Added a clickable **`(i)`** info button beside Codex's **free reset credit** badge (with hover tooltip and expandable inline guide) explaining what the credit does, its exact title and expiration date from `codex app-server` (`Full reset (Weekly + 5 hr)` · `Expires <Date>`), how to redeem it (`/usage` → **Redeem reset** in Codex CLI), and a 1-click **Open Usage Settings ↗** link straight to `chatgpt.com/codex/settings/usage`.

## [0.3.2] - 2026-12-21

### Fixed
- **Stale-While-Error Retention & 15s Auto-Retry**: A single transient CLI or backend timeout (such as `agy usage --json` stalling on `context deadline exceeded`) no longer wipes out an agent's bars from the menu bar or popover. The monitor now retains the last known good active snapshot across up to 2 consecutive transient errors and automatically retries after **15 seconds** instead of waiting for the full refresh interval.
- **No Silent Hiding on `agy login --status` Timeout**: `AntigravityProvider` now uses valid `agy usage --json` data even if `agy login --status` transiently fails or times out (preserving the cached account email), and only classifies Antigravity as `.inactive` when the CLI explicitly reports being signed out.
- **Non-`SUCCESS` JSON Error Handling**: Non-`SUCCESS` responses from `agy usage --json` are now treated as retryable `.error` states rather than silently hiding the agent as `.inactive`.

## [0.3.1] - 2026-12-20

### Fixed
- **One-Click & 15-Minute Auto-Dismiss for `Ready` Capsule**: The emerald green `✓ Ready` menu bar capsule no longer stays pinned until you manually click **Got it**. Clicking the menu bar icon once immediately restores the normal live multi-agent bars icon (while displaying the green **Quota Ready Again** summary once inside the opened popover and clearing it on close), and unclicked `Ready` notifications automatically expire after **15 minutes**.

## [0.3.0] - 2026-12-20

### Added
- **Smart `0%` Depleted Menu Bar Behavior**: When an agent hits `0%`, the red warning capsule no longer stays stuck forever hiding your other active agents. The menu bar automatically returns to live multi-agent bars (`Single Icon` or `Per-Agent`), rendering the depleted `0%` slot as a clear empty red outline while your other active agents continue updating in real time.
- **Dismissible Critical Alerts (`1%–10%`)**: Added a 1-click **Dismiss** button on the red low-quota banner so you can clear the taskbar alert capsule immediately and return to live bars (dismissals reset automatically once the quota recovers).
- **"Notify When Ready" Reset Capsule (`✓ Ready`)**: Added per-bucket **Notify / Watching (`🔔`)** toggle buttons on low/depleted rows and banners, plus a **Notify in menu bar when depleted quota resets** preference (enabled by default). When a watched or depleted quota resets and becomes usable again, the menu bar switches to an emerald green capsule (`✓ CDX 5h Ready`) paired with a dismissible green **Quota Ready Again** banner in the popover.
- Expanded Preferences **Alert Icon Preview Mode** to preview `Live`, `≤10%`, `0%`, and `Ready` states directly in the menu bar.

## [0.2.1] - 2026-12-20

### Fixed
- **Live Reset Countdowns & Updated-Ago Clock**: Replaced the launch-time captured `Date()` in `QuotaPopoverView` with a live `TimelineView(.periodic(from: .now, by: 15))` clock so relative countdowns (e.g., `in 2h 10m · 21:42`) and `"Updated Xm ago"` always stay strictly consistent with the current wall-clock time even after the menu bar app runs for hours or days.

## [0.2.0] - 2026-12-20

### Added
- **Transparent In-App Auto-Updater**: Added **Check for updates automatically** and **Check for Updates Now** in Preferences plus a 1-click update banner in the popover. Downloads releases directly over HTTPS from GitHub Releases, verifies **SHA-256** checksums via `CryptoKit` against `SHA256SUMS.txt`, checks `codesign` & Apple `TeamIdentifier` consistency, and atomically swaps and relaunches the app.
- **Smart Desktop App Detection & Official CLI Guidance**: Detects installed companion desktop apps (`Antigravity.app`, `ChatGPT.app` / `Codex.app`, `Claude.app`) when the required local CLI (`agy`, `codex`, `claude`) is missing, explaining why the CLI is needed and linking directly to the official installation docs.
- **Accurate Setup Status Pill**: Displays a calm **Setup** badge when zero active agent CLIs are detected instead of `Healthy`.
- Added unit tests for desktop app detection (`io.local` scenario) and secure updater verification (`SemanticVersion`, HTTPS host allowlist, SHA-256 tamper rejection).

## [0.1.0] - 2026-12-19

### Added
- Native SwiftUI macOS menu bar application (`MenuBarExtra`, macOS 14+, Swift 6).
- Local official CLI providers for:
  - **Antigravity (`agy`)** via `agy usage --json` and `agy login --status`.
  - **Codex (`codex`)** via `codex app-server --stdio` JSON-RPC (`account/read`, `account/rateLimits/read`, `config/read`).
  - **Claude Code (`claude`)** via `claude auth status` with graceful inactive-account handling.
- **Two selectable menu bar icon modes** in Preferences:
  - **Single Icon (`3×2` matrix)**: One compact icon visually encoding all 3 agents (rows) and both `5h` (left) and `7d` (right) quotas simultaneously.
  - **All Agents (3)**: Dedicated labeled `A`, `C`, `L` columns side-by-side with individual `5h` and `7d` bars.
- Dynamic menu bar icon transitions: monochrome template gauges (>25%), per-agent amber highlight (11–25%), and vivid red alert capsule identifying agent + window + percentage (≤10%).
- Built-in inline Preferences panel with refresh interval, alert threshold, inactive agent toggle, menu bar style selector, and Alert Icon Preview Mode.
- Headless Retina preview renderer (`--render-docs-assets` and `--render-previews`) and unit test suite.
