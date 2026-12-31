# AGENTS.md — Instructions for AI Coding Agents

Read [`HANDOFF.md`](./HANDOFF.md) first before making changes. It contains the current release version, full architecture map, release history, known macOS/SwiftUI gotchas, and backlog.

## Quick Rules

1. **100% Local Builds & Releases (NO GitHub Actions)**: Never run or add GitHub Actions workflows. Run all tests, builds, `.dmg`/`.zip`/`SHA256SUMS.txt` packaging, `~/Downloads/` staging, and GitHub Release uploads locally via `./scripts/release.sh --version <X.Y.Z> --publish`.
2. **Always run tests** before committing:
   ```bash
   CLANG_MODULE_CACHE_PATH=/tmp/clang-module-cache SWIFT_DRIVER_CACHE_PATH=/tmp/swift-cache swift test --disable-sandbox
   ```
3. **Keep versions synchronized** across all 4 files (`UpdateService.swift`, `scripts/build-app.sh`, `scripts/release.sh`, `scripts/generate-announcement.py`), update `CHANGELOG.md`, and regenerate `docs/announcement.html`.
4. **Privacy check**: Never commit personal emails or machine-specific home paths into this public repository. Use sanitized placeholders (`alex.dev@example.com`, `builder@example.dev`).
5. **Visually verify UI changes**: Re-render and inspect PNG screenshots via `--render-docs-assets docs/images`. Use `.buttonStyle(.plain)` for custom SwiftUI buttons.
6. **Deploy & stage fallback**: On every release, copy the built `.app` to `~/Downloads/codeagents-quota-monitor.app` and install/relaunch `/Applications/codeagents-quota-monitor.app`.
7. **Mandatory Aether Flash Code Validation & CPU-Bug Audit**: Before shipping any code change, always delegate code validation/verification to **Aether Flash** (`aether-flash-delegate` skill) to inspect for this and other bug classes — specifically `NSStatusItem` replicant CPU spins (never use lazy `NSImage(drawingHandler:)` in `NSStatusItem`; always pre-rasterize to `NSBitmapImageRep` and deduplicate `button.image`, `button.toolTip`, and KVO writes), tight timers/observation loops, leaked subprocesses/tasks, and concurrency issues.
8. **Mandatory handoff updates**: Update [`HANDOFF.md`](./HANDOFF.md) whenever shipping a release, changing architecture, or adding conventions so the next agent can pick up immediately.
