# AGENTS.md — Instructions for AI Coding Agents

Read [`HANDOFF.md`](./HANDOFF.md) first before making changes. It contains the current release version, full architecture map, release history, known macOS/SwiftUI gotchas, and backlog.

## Quick Rules

1. **Always run tests** before committing:
   ```bash
   CLANG_MODULE_CACHE_PATH=/tmp/clang-module-cache SWIFT_DRIVER_CACHE_PATH=/tmp/swift-cache swift test --disable-sandbox
   ```
2. **Keep versions synchronized** across all 5 files (`UpdateService.swift`, `scripts/build-app.sh`, `scripts/release.sh`, `.github/workflows/release.yml`, `scripts/generate-announcement.py`), update `CHANGELOG.md`, and regenerate `docs/announcement.html`.
3. **Privacy check**: Never commit personal emails or machine-specific home paths into this public repository. Use sanitized placeholders (`alex.dev@example.com`, `builder@example.dev`).
4. **Visually verify UI changes**: Re-render and inspect PNG screenshots via `--render-docs-assets docs/images`. Use `.buttonStyle(.plain)` for custom SwiftUI buttons.
5. **Deploy & stage fallback**: On every release, copy the built `.app` to `~/Downloads/codeagents-quota-monitor.app` and install/relaunch `/Applications/codeagents-quota-monitor.app`.
6. **Mandatory handoff updates**: Update [`HANDOFF.md`](./HANDOFF.md) whenever shipping a release, changing architecture, or adding conventions so the next agent can pick up immediately.
