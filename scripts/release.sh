#!/usr/bin/env bash
set -euo pipefail

# End-to-end macOS distribution script for codeagents-quota-monitor:
#   1. Runs unit tests
#   2. Builds Universal (arm64 + x86_64) .app bundle
#   3. Signs with Developer ID Application + Hardened Runtime (if --sign is provided)
#   4. Packages drag-to-Applications .dmg and .zip archives
#   5. Submits to Apple Notary Service + staples tickets + verifies Gatekeeper (if --notary-profile is provided)
#   6. Generates SHA256SUMS.txt for GitHub Releases

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
EXECUTABLE_NAME="codeagents-quota-monitor"
DISPLAY_NAME="CodeAgents Quota Monitor"
VERSION="${VERSION:-0.3.3}"
BUILD_NUMBER="${BUILD_NUMBER:-1}"
REPO="${REPO:-d-ufrik/codeagents-quota-monitor}"
SIGNING_IDENTITY="${SIGNING_IDENTITY:-}"
NOTARY_PROFILE="${NOTARY_PROFILE:-}"
UNIVERSAL=1
SKIP_TESTS=0
PUBLISH=0

usage() {
  cat <<EOF
Usage: ./scripts/release.sh [options]

Options:
  --version <semver>          Release version (default: $VERSION)
  --build-number <int>        CFBundleVersion (default: $BUILD_NUMBER)
  --sign <identity>           Developer ID Application signing identity
                              (or set SIGNING_IDENTITY env var)
  --notary-profile <profile>  Keychain profile created via 'xcrun notarytool store-credentials'
                              (or set NOTARY_PROFILE env var)
  --native-only               Build only current CPU architecture instead of Universal
  --skip-tests                Skip running 'swift test'
  --publish                   Upload locally built artifacts directly to GitHub Releases via 'gh'
  -h, --help                  Show this help

Example (Full local build + GitHub Release publish):
  ./scripts/release.sh --version 0.3.3 --publish
EOF
}

while [[ $# -gt 0 ]]; do
  case "$1" in
    --version) VERSION="$2"; shift 2 ;;
    --build-number) BUILD_NUMBER="$2"; shift 2 ;;
    --sign) SIGNING_IDENTITY="$2"; shift 2 ;;
    --notary-profile) NOTARY_PROFILE="$2"; shift 2 ;;
    --native-only) UNIVERSAL=0; shift ;;
    --skip-tests) SKIP_TESTS=1; shift ;;
    --publish) PUBLISH=1; shift ;;
    -h|--help) usage; exit 0 ;;
    *) echo "Unknown option: $1" >&2; usage; exit 1 ;;
  esac
done

cd "$ROOT_DIR"

if [[ "$SKIP_TESTS" -eq 0 ]]; then
  echo "==> Running unit tests..."
  swift test ${SWIFT_BUILD_FLAGS:-}
fi

BUILD_ARGS=(--version "$VERSION" --build-number "$BUILD_NUMBER")
if [[ "$UNIVERSAL" -eq 1 ]]; then
  BUILD_ARGS+=(--universal)
  ARCH_SUFFIX="universal"
else
  ARCH_SUFFIX="$(uname -m)"
fi

if [[ -n "$SIGNING_IDENTITY" ]]; then
  BUILD_ARGS+=(--sign "$SIGNING_IDENTITY")
fi

echo "==> Building application bundle..."
"$ROOT_DIR/scripts/build-app.sh" "${BUILD_ARGS[@]}"

DIST_DIR="$ROOT_DIR/dist"
APP_BUNDLE="$DIST_DIR/$EXECUTABLE_NAME.app"
ARTIFACT_BASE="$EXECUTABLE_NAME-$VERSION-macos-$ARCH_SUFFIX"
ZIP_PATH="$DIST_DIR/$ARTIFACT_BASE.zip"
DMG_PATH="$DIST_DIR/$ARTIFACT_BASE.dmg"
DMG_STAGE="$DIST_DIR/.dmg-staging"

rm -f "$ZIP_PATH" "$DMG_PATH" "$DIST_DIR/SHA256SUMS.txt"

echo "==> Packaging ZIP archive..."
ditto -c -k --sequesterRsrc --keepParent "$APP_BUNDLE" "$ZIP_PATH"

if [[ -n "$NOTARY_PROFILE" ]]; then
  if [[ -z "$SIGNING_IDENTITY" ]]; then
    echo "Error: --notary-profile requires --sign with a Developer ID Application certificate." >&2
    exit 1
  fi
  echo "==> Submitting .app archive to Apple Notary Service..."
  xcrun notarytool submit "$ZIP_PATH" --keychain-profile "$NOTARY_PROFILE" --wait

  echo "==> Stapling notarization ticket to .app..."
  xcrun stapler staple "$APP_BUNDLE"
  xcrun stapler validate "$APP_BUNDLE"

  # Re-pack ZIP so it contains the stapled .app bundle
  rm -f "$ZIP_PATH"
  ditto -c -k --sequesterRsrc --keepParent "$APP_BUNDLE" "$ZIP_PATH"
fi

echo "==> Packaging drag-to-Applications DMG..."
rm -rf "$DMG_STAGE"
mkdir -p "$DMG_STAGE"
cp -R "$APP_BUNDLE" "$DMG_STAGE/"
ln -s /Applications "$DMG_STAGE/Applications"

hdiutil create \
  -volname "$DISPLAY_NAME $VERSION" \
  -srcfolder "$DMG_STAGE" \
  -ov \
  -format UDZO \
  "$DMG_PATH"

rm -rf "$DMG_STAGE"

if [[ -n "$SIGNING_IDENTITY" ]]; then
  echo "==> Signing DMG..."
  codesign --force --timestamp --sign "$SIGNING_IDENTITY" "$DMG_PATH"
fi

if [[ -n "$NOTARY_PROFILE" ]]; then
  echo "==> Submitting DMG to Apple Notary Service..."
  xcrun notarytool submit "$DMG_PATH" --keychain-profile "$NOTARY_PROFILE" --wait

  echo "==> Stapling notarization ticket to DMG..."
  xcrun stapler staple "$DMG_PATH"
  xcrun stapler validate "$DMG_PATH"

  echo "==> Verifying Gatekeeper acceptance..."
  spctl -a -t exec -vv "$APP_BUNDLE"
  spctl -a -t open --context context:primary-signature -vv "$DMG_PATH"
fi

echo "==> Creating stable latest-download aliases..."
LATEST_DMG="$DIST_DIR/$EXECUTABLE_NAME-macos-$ARCH_SUFFIX.dmg"
LATEST_ZIP="$DIST_DIR/$EXECUTABLE_NAME-macos-$ARCH_SUFFIX.zip"
cp "$DMG_PATH" "$LATEST_DMG"
cp "$ZIP_PATH" "$LATEST_ZIP"

echo "==> Generating release announcement poster..."
ANNOUNCEMENT_PATH="$DIST_DIR/$EXECUTABLE_NAME-$VERSION-announcement.html"
python3 "$ROOT_DIR/scripts/generate-announcement.py" \
  --version "$VERSION" \
  --repo "$REPO" \
  --output "$ANNOUNCEMENT_PATH"

echo "==> Generating SHA-256 checksums..."
(cd "$DIST_DIR" && shasum -a 256 "$(basename "$DMG_PATH")" "$(basename "$ZIP_PATH")" "$(basename "$ANNOUNCEMENT_PATH")" > SHA256SUMS.txt)

if [[ -d "$HOME/Downloads" && -w "$HOME/Downloads" ]]; then
  echo "==> Copying latest app bundle to $HOME/Downloads/$EXECUTABLE_NAME.app..."
  rm -rf "$HOME/Downloads/$EXECUTABLE_NAME.app"
  cp -R "$APP_BUNDLE" "$HOME/Downloads/$EXECUTABLE_NAME.app"
fi

echo ""
echo "Release artifacts ready in $DIST_DIR:"
ls -lh "$DMG_PATH" "$ZIP_PATH" "$ANNOUNCEMENT_PATH" "$DIST_DIR/SHA256SUMS.txt"
cat "$DIST_DIR/SHA256SUMS.txt"

if [[ "$PUBLISH" -eq 1 ]]; then
  TAG="v$VERSION"
  echo ""
  echo "==> Publishing $TAG directly to GitHub Releases ($REPO) from local artifacts..."
  if gh release view "$TAG" --repo "$REPO" >/dev/null 2>&1; then
    gh release upload "$TAG" --repo "$REPO" --clobber \
      "$DMG_PATH" \
      "$ZIP_PATH" \
      "$LATEST_DMG" \
      "$LATEST_ZIP" \
      "$ANNOUNCEMENT_PATH" \
      "$DIST_DIR/SHA256SUMS.txt"
  else
    gh release create "$TAG" --repo "$REPO" \
      --title "$DISPLAY_NAME $TAG" \
      --generate-notes \
      "$DMG_PATH" \
      "$ZIP_PATH" \
      "$LATEST_DMG" \
      "$LATEST_ZIP" \
      "$ANNOUNCEMENT_PATH" \
      "$DIST_DIR/SHA256SUMS.txt"
  fi
  echo "Published GitHub Release $TAG cleanly from local build."
fi
