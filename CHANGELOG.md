# Changelog

All notable changes to `codeagents-quota-monitor` will be documented in this file.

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
