# Building & Installation Guide

This guide explains how to install, build, test, and package **codeagents-quota-monitor** on macOS.

## Quick One-Line Install

```bash
curl -fsSL https://raw.githubusercontent.com/d-ufrik/codeagents-quota-monitor/main/install.sh | sh
```

Pass `--from-source` to force a local Swift build instead of downloading a GitHub Release archive:

```bash
curl -fsSL https://raw.githubusercontent.com/d-ufrik/codeagents-quota-monitor/main/install.sh | sh -s -- --from-source
```

## Requirements

| Requirement | Minimum Version |
| :--- | :--- |
| macOS | 14.0 (Sonoma) or newer |
| Swift Toolchain | Swift 6.0+ (`xcode-select --install` or Xcode 16+) |
| Architecture | Apple Silicon (`arm64`) or Intel (`x86_64`) |

Verify your Swift toolchain:

```bash
swift --version
```

---

## 1. Run Unit Tests

The core library (`QuotaMonitorCore`) is decoupled from SwiftUI so all CLI parsers, alert thresholds, and menu bar icon metrics can be unit-tested without live agent credentials:

```bash
swift test
```

---

## 2. Run Directly in Debug Mode

For quick iteration from the terminal:

```bash
swift run codeagents-quota-monitor
```

You can also open the package directly in Xcode:

```bash
open Package.swift
```

Select the `codeagents-quota-monitor` scheme and press **⌘R**.

---

## 3. Build the Standalone macOS `.app` Bundle

To create a release-optimized menu bar application (`LSUIElement = true`, no Dock icon):

```bash
chmod +x scripts/build-app.sh
./scripts/build-app.sh
```

This produces:

```text
dist/codeagents-quota-monitor.app
```

Launch it immediately:

```bash
open dist/codeagents-quota-monitor.app
```

### Install to `/Applications`

```bash
rm -rf /Applications/codeagents-quota-monitor.app
cp -R dist/codeagents-quota-monitor.app /Applications/
open /Applications/codeagents-quota-monitor.app
```

### Start Automatically at Login

1. Open **System Settings → General → Login Items & Extensions**.
2. Click **+** under **Open at Login**.
3. Select `/Applications/codeagents-quota-monitor.app`.

---

## 4. Generating Preview Screenshots

The binary includes built-in headless Retina 2x preview renderers:

- **Sanitized documentation assets** (anonymized demo emails, safe for GitHub commits):
  ```bash
  ./dist/codeagents-quota-monitor.app/Contents/MacOS/codeagents-quota-monitor \
    --render-docs-assets ./docs/images
  ```
- **Live local preview** (renders your real local agent quotas to a temporary directory):
  ```bash
  ./dist/codeagents-quota-monitor.app/Contents/MacOS/codeagents-quota-monitor \
    --render-previews /tmp/codeagents-quota-previews
  ```

---

## 5. Troubleshooting

### Agent shows `CLI not found locally`
macOS GUI apps launched via Finder or LaunchServices inherit a minimal `PATH` (`/usr/bin:/bin:/usr/sbin:/sbin`). `SystemCommandRunner` automatically searches common CLI installation directories:
- `~/.local/bin`
- `~/.gemini/antigravity/bin`
- `~/Library/Application Support/Antigravity/bin`
- `~/.codex/packages/standalone/current/bin`
- `/opt/homebrew/bin`
- `/usr/local/bin`
- `~/.npm-global/bin`

If your CLI lives in a custom directory (for example via `nvm` or `asdf`), create a symlink in `~/.local/bin/`:

```bash
ln -sf "$(which codex)" ~/.local/bin/codex
```

### Testing the ≤ 10% Alert State
Open the popover, click the **Preferences** button (`slider.horizontal.3`) in the top-right corner, and switch **Alert Icon Preview Mode** to **Test 5h ≤10%** or **Test Weekly ≤10%**. Switch back to **Live Data** when finished.
