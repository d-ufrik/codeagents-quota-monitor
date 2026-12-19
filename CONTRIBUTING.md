# Contributing to codeagents-quota-monitor

Contributions are welcome! Whether you are adding support for a new local coding agent, refining SwiftUI layout details, or improving CLI parser resilience, please follow these guidelines.

## Development Workflow

1. Fork the repository and create a feature branch:
   ```bash
   git checkout -b feat/my-improvement
   ```
2. Run the test suite after your changes:
   ```bash
   swift test
   ```
3. Build the release `.app` bundle to ensure packaging stays clean:
   ```bash
   ./scripts/build-app.sh
   ```
4. If your change affects the UI or menu bar icons, regenerate the sanitized documentation assets and inspect them:
   ```bash
   ./dist/codeagents-quota-monitor.app/Contents/MacOS/codeagents-quota-monitor \
     --render-docs-assets ./docs/images
   ```

## Privacy & Security Rules

- **Never commit real emails, account IDs, or API tokens** in fixtures, tests, or screenshots. Always use placeholder domains (`example.com`, `example.dev`).
- **Only query official local CLI commands or local RPC interfaces**. Do not read private macOS Keychain items or undocumented credential files.

## Pull Request Checklist

- [ ] `swift test` passes with zero warnings under Swift 6 concurrency checks.
- [ ] New CLI parsers include unit tests with realistic (anonymized) sample outputs.
- [ ] `./scripts/build-app.sh` succeeds cleanly.
- [ ] Documentation under `./docs` is updated if behavior or CLI support changed.
