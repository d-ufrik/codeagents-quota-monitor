# Distribution Guide (Apple Developer ID Signing & Notarization)

This guide covers signing, notarizing, and distributing **codeagents-quota-monitor** as a Universal (`arm64` + `x86_64`) macOS `.dmg` and `.zip` using an **Apple Developer Program** account so users can download and open the app with zero Gatekeeper warnings.

---

## 1. One-Time Apple Developer Setup (Local Mac)

### A. Install Your Developer ID Application Certificate
1. Open **Xcode → Settings → Accounts** and sign in with your Apple Developer account.
2. Select your team → **Manage Certificates…** → click **+** → **Developer ID Application**.
   *(Alternatively, create and download a Developer ID Application certificate in [developer.apple.com/account/resources/certificates](https://developer.apple.com/account/resources/certificates) and double-click the `.cer` file to install it into your login Keychain.)*
3. Verify the signing identity name:
   ```bash
   security find-identity -v -p codesigning
   ```
   Copy the exact identity string, e.g.:
   ```text
   Developer ID Application: Your Name (TEAMID1234)
   ```

### B. Store Apple Notarization Credentials in Keychain
1. Create an **App-Specific Password** at [account.apple.com](https://account.apple.com) under **Sign-In and Security → App-Specific Passwords**.
2. Store a named `notarytool` profile once in your macOS Keychain:
   ```bash
   xcrun notarytool store-credentials "codeagents-notary" \
     --apple-id "you@example.com" \
     --team-id "TEAMID1234" \
     --password "xxxx-xxxx-xxxx-xxxx"
   ```

---

## 2. Build, Sign, Notarize & Package Locally

Run one command from the repository root:

```bash
./scripts/release.sh \
  --version 0.1.0 \
  --sign "Developer ID Application: Your Name (TEAMID1234)" \
  --notary-profile "codeagents-notary"
```

What `./scripts/release.sh` does automatically:
1. Executes `swift test` to ensure all parser, resilience, and icon tests pass.
2. Compiles a **Universal binary** (`arm64` + `x86_64`) via `swift build -c release` + `lipo`.
3. Bundles `codeagents-quota-monitor.app` with `Resources/AppIcon.icns`, `Info.plist`, and `Resources/Entitlements.plist`.
4. Signs with **Developer ID Application**, **Hardened Runtime** (`--options runtime`), and a secure Apple timestamp (`--timestamp`), then verifies with `codesign --verify --deep --strict`.
5. Creates `dist/codeagents-quota-monitor-0.1.0-macos-universal.zip` and submits it to Apple's Notary Service (`xcrun notarytool submit --wait`), staples the ticket to the `.app`, and re-packs the `.zip`.
6. Builds a drag-to-Applications disk image (`dist/codeagents-quota-monitor-0.1.0-macos-universal.dmg`), signs it, notarizes it, staples the ticket to the `.dmg`, and verifies Gatekeeper acceptance via `spctl`.
7. Generates `dist/SHA256SUMS.txt` for upload to GitHub Releases.
8. Copies the latest `codeagents-quota-monitor.app` into `~/Downloads/codeagents-quota-monitor.app` as a ready manual-install fallback.

---

## 3. Automated Signed & Notarized GitHub Releases

The included workflow [`.github/workflows/release.yml`](../.github/workflows/release.yml) automatically builds, signs, notarizes, and attaches the Universal `.dmg`, `.zip`, and `SHA256SUMS.txt` whenever you push a version tag (e.g., `git tag v0.1.0 && git push origin v0.1.0`).

### Required Repository Secrets
Export your `Developer ID Application` certificate + private key from Keychain Access as a password-protected `.p12`, base64-encode it (`base64 -i dev_id.p12 | pbcopy`), and add these secrets in **GitHub → Settings → Secrets and variables → Actions**:

| Secret | Description |
| :--- | :--- |
| `DEVELOPER_ID_CERT_P12_BASE64` | Base64-encoded `.p12` containing your `Developer ID Application` certificate + private key |
| `DEVELOPER_ID_CERT_PASSWORD` | Password used when exporting the `.p12` file |
| `DEVELOPER_ID_IDENTITY` | Exact identity string, e.g. `Developer ID Application: Your Name (TEAMID1234)` |
| `APPLE_ID` | Your Apple Developer account email |
| `APPLE_TEAM_ID` | 10-character Apple Developer Team ID |
| `APPLE_APP_SPECIFIC_PASSWORD` | App-specific password for `notarytool` |

---

## 4. Why Non-Sandboxed Hardened Runtime?

`codeagents-quota-monitor` enables macOS **Hardened Runtime** (required for Apple Developer ID notarization) while setting `com.apple.security.app-sandbox` to `false` in `Resources/Entitlements.plist`. This allows the distributed app to invoke your locally installed `agy`, `codex`, and `claude` binaries and read their official CLI/JSON-RPC outputs — which Mac App Store sandboxing prohibits.
