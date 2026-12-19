# Changelog

All notable changes to `codeagents-quota-monitor` will be documented in this file.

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
