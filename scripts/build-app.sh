#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
EXECUTABLE_NAME="codeagents-quota-monitor"
DISPLAY_NAME="CodeAgents Quota Monitor"
BUNDLE_ID="${BUNDLE_ID:-io.github.d-ufrik.codeagents-quota-monitor}"
VERSION="${VERSION:-0.2.0}"
BUILD_NUMBER="${BUILD_NUMBER:-1}"
UNIVERSAL=0
SIGNING_IDENTITY="${SIGNING_IDENTITY:-}"

usage() {
  cat <<EOF
Usage: ./scripts/build-app.sh [options]

Options:
  --universal                 Build Universal binary (arm64 + x86_64)
  --version <semver>          App version (default: $VERSION)
  --build-number <int>        CFBundleVersion (default: $BUILD_NUMBER)
  --bundle-id <id>            CFBundleIdentifier (default: $BUNDLE_ID)
  --sign <identity>           Developer ID Application identity (defaults to ad-hoc "-")
  -h, --help                  Show this help
EOF
}

while [[ $# -gt 0 ]]; do
  case "$1" in
    --universal) UNIVERSAL=1; shift ;;
    --version) VERSION="$2"; shift 2 ;;
    --build-number) BUILD_NUMBER="$2"; shift 2 ;;
    --bundle-id) BUNDLE_ID="$2"; shift 2 ;;
    --sign) SIGNING_IDENTITY="$2"; shift 2 ;;
    -h|--help) usage; exit 0 ;;
    *) echo "Unknown option: $1" >&2; usage; exit 1 ;;
  esac
done

DIST_DIR="$ROOT_DIR/dist"
APP_BUNDLE="$DIST_DIR/$EXECUTABLE_NAME.app"
ENTITLEMENTS="$ROOT_DIR/Resources/Entitlements.plist"
APP_ICON="$ROOT_DIR/Resources/AppIcon.icns"

cd "$ROOT_DIR"
rm -rf "$APP_BUNDLE"
mkdir -p "$APP_BUNDLE/Contents/MacOS" "$APP_BUNDLE/Contents/Resources"

if [[ "$UNIVERSAL" -eq 1 ]]; then
  echo "Building $EXECUTABLE_NAME v$VERSION (Universal: arm64 + x86_64)..."
  swift build -c release --arch arm64 ${SWIFT_BUILD_FLAGS:-}
  swift build -c release --arch x86_64 ${SWIFT_BUILD_FLAGS:-}

  ARM_BIN="$(swift build -c release --arch arm64 ${SWIFT_BUILD_FLAGS:-} --show-bin-path)/$EXECUTABLE_NAME"
  X86_BIN="$(swift build -c release --arch x86_64 ${SWIFT_BUILD_FLAGS:-} --show-bin-path)/$EXECUTABLE_NAME"

  lipo -create "$ARM_BIN" "$X86_BIN" -output "$APP_BUNDLE/Contents/MacOS/$EXECUTABLE_NAME"
else
  echo "Building $EXECUTABLE_NAME v$VERSION (native arch)..."
  swift build -c release ${SWIFT_BUILD_FLAGS:-}
  BIN_PATH="$(swift build -c release ${SWIFT_BUILD_FLAGS:-} --show-bin-path)/$EXECUTABLE_NAME"
  cp "$BIN_PATH" "$APP_BUNDLE/Contents/MacOS/$EXECUTABLE_NAME"
fi

chmod +x "$APP_BUNDLE/Contents/MacOS/$EXECUTABLE_NAME"

ICON_PLIST_ENTRY=""
if [[ -f "$APP_ICON" ]]; then
  cp "$APP_ICON" "$APP_BUNDLE/Contents/Resources/AppIcon.icns"
  ICON_PLIST_ENTRY="    <key>CFBundleIconFile</key>
    <string>AppIcon</string>"
fi

cat > "$APP_BUNDLE/Contents/Info.plist" <<EOF
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>CFBundleDevelopmentRegion</key>
    <string>en</string>
    <key>CFBundleExecutable</key>
    <string>$EXECUTABLE_NAME</string>
    <key>CFBundleIdentifier</key>
    <string>$BUNDLE_ID</string>
    <key>CFBundleInfoDictionaryVersion</key>
    <string>6.0</string>
    <key>CFBundleName</key>
    <string>$EXECUTABLE_NAME</string>
    <key>CFBundleDisplayName</key>
    <string>$DISPLAY_NAME</string>
    <key>CFBundlePackageType</key>
    <string>APPL</string>
    <key>CFBundleShortVersionString</key>
    <string>$VERSION</string>
    <key>CFBundleVersion</key>
    <string>$BUILD_NUMBER</string>
$ICON_PLIST_ENTRY
    <key>LSApplicationCategoryType</key>
    <string>public.app-category.developer-tools</string>
    <key>LSMinimumSystemVersion</key>
    <string>14.0</string>
    <key>LSUIElement</key>
    <true/>
    <key>NSHighResolutionCapable</key>
    <true/>
    <key>NSHumanReadableCopyright</key>
    <string>MIT License · CodeAgents Quota Monitor Contributors</string>
</dict>
</plist>
EOF

if [[ -n "$SIGNING_IDENTITY" ]]; then
  echo "Signing with Developer ID: $SIGNING_IDENTITY (Hardened Runtime + Timestamp)..."
  codesign \
    --force \
    --deep \
    --options runtime \
    --timestamp \
    --entitlements "$ENTITLEMENTS" \
    --sign "$SIGNING_IDENTITY" \
    "$APP_BUNDLE"
  codesign --verify --deep --strict --verbose=2 "$APP_BUNDLE"
else
  echo "Ad-hoc signing for local development (pass --sign \"Developer ID Application: ...\" for distribution)..."
  codesign --force --deep --sign - "$APP_BUNDLE" >/dev/null 2>&1 || true
fi

echo "Built macOS menu bar app bundle at: $APP_BUNDLE"
file "$APP_BUNDLE/Contents/MacOS/$EXECUTABLE_NAME"
