#!/bin/sh
set -eu

# CodeAgents Quota Monitor — macOS one-line installer
# Usage:
#   curl -fsSL https://raw.githubusercontent.com/d-ufrik/codeagents-quota-monitor/main/install.sh | sh
#
# Environment overrides:
#   REPO="d-ufrik/codeagents-quota-monitor"
#   VERSION="0.1.0"           (optional; defaults to latest GitHub release)
#   INSTALL_DIR="/Applications"
#   FROM_SOURCE="1"           (force building locally with Swift)
#   NO_LAUNCH="1"             (install without launching immediately)

REPO="${REPO:-d-ufrik/codeagents-quota-monitor}"
APP_NAME="codeagents-quota-monitor"
INSTALL_DIR="${INSTALL_DIR:-/Applications}"
VERSION="${VERSION:-}"
FROM_SOURCE="${FROM_SOURCE:-0}"
NO_LAUNCH="${NO_LAUNCH:-0}"

for arg in "$@"; do
  case "$arg" in
    --from-source) FROM_SOURCE=1 ;;
    --no-launch) NO_LAUNCH=1 ;;
    -h|--help)
      echo "Usage: curl -fsSL https://raw.githubusercontent.com/$REPO/main/install.sh | sh"
      echo "Options: --from-source  --no-launch"
      exit 0
      ;;
  esac
done

if [ "$(uname -s)" != "Darwin" ]; then
  echo "Error: $APP_NAME requires macOS 14.0 (Sonoma) or later." >&2
  exit 1
fi

MACOS_MAJOR="$(sw_vers -productVersion | awk -F. '{print $1}')"
if [ "${MACOS_MAJOR:-0}" -lt 14 ]; then
  echo "Error: macOS 14.0+ is required (detected $(sw_vers -productVersion))." >&2
  exit 1
fi

if [ ! -w "$INSTALL_DIR" ]; then
  INSTALL_DIR="$HOME/Applications"
  mkdir -p "$INSTALL_DIR"
fi

TMP_DIR="$(mktemp -d "${TMPDIR:-/tmp}/codeagents-quota-monitor.XXXXXX")"
cleanup() {
  rm -rf "$TMP_DIR"
}
trap cleanup EXIT INT TERM

install_app_bundle() {
  SRC_APP="$1"
  DEST_APP="$INSTALL_DIR/$APP_NAME.app"

  if pgrep -x "$APP_NAME" >/dev/null 2>&1; then
    echo "==> Stopping running $APP_NAME..."
    pkill -x "$APP_NAME" >/dev/null 2>&1 || true
    sleep 1
  fi

  echo "==> Installing to $DEST_APP..."
  rm -rf "$DEST_APP"
  cp -R "$SRC_APP" "$DEST_APP"

  if [ "$NO_LAUNCH" != "1" ]; then
    echo "==> Launching $APP_NAME in your menu bar..."
    open "$DEST_APP"
  fi

  echo ""
  echo "Installed $APP_NAME to $DEST_APP"
}

try_prebuilt_release() {
  API_URL="https://api.github.com/repos/$REPO/releases/latest"
  if [ -n "$VERSION" ]; then
    CLEAN_VER="${VERSION#v}"
    API_URL="https://api.github.com/repos/$REPO/releases/tags/v$CLEAN_VER"
  fi

  echo "==> Checking GitHub Releases ($REPO)..."
  RELEASE_JSON="$(curl -fsSL -H "Accept: application/vnd.github+json" "$API_URL" 2>/dev/null || true)"
  if [ -z "$RELEASE_JSON" ]; then
    return 1
  fi

  ZIP_URL="$(printf '%s\n' "$RELEASE_JSON" | grep -Eo 'https://[^"]+macos-universal\.zip' | head -n 1 || true)"
  SUMS_URL="$(printf '%s\n' "$RELEASE_JSON" | grep -Eo 'https://[^"]+SHA256SUMS\.txt' | head -n 1 || true)"

  if [ -z "$ZIP_URL" ]; then
    return 1
  fi

  ZIP_FILE="$TMP_DIR/release.zip"
  echo "==> Downloading $ZIP_URL..."
  curl -fL --progress-bar "$ZIP_URL" -o "$ZIP_FILE"

  if [ -n "$SUMS_URL" ]; then
    SUMS_FILE="$TMP_DIR/SHA256SUMS.txt"
    if curl -fsSL "$SUMS_URL" -o "$SUMS_FILE" 2>/dev/null; then
      EXPECTED="$(grep 'macos-universal\.zip' "$SUMS_FILE" | awk '{print $1}' | head -n 1 || true)"
      ACTUAL="$(shasum -a 256 "$ZIP_FILE" | awk '{print $1}')"
      if [ -n "$EXPECTED" ] && [ "$EXPECTED" != "$ACTUAL" ]; then
        echo "Error: SHA-256 verification failed!" >&2
        echo "  Expected: $EXPECTED" >&2
        echo "  Actual:   $ACTUAL" >&2
        exit 1
      fi
      echo "==> SHA-256 checksum verified."
    fi
  fi

  echo "==> Extracting application bundle..."
  ditto -x -k "$ZIP_FILE" "$TMP_DIR/extracted"
  APP_PATH="$(find "$TMP_DIR/extracted" -maxdepth 2 -name "$APP_NAME.app" -type d | head -n 1 || true)"
  if [ -z "$APP_PATH" ]; then
    return 1
  fi

  install_app_bundle "$APP_PATH"
  return 0
}

build_from_source() {
  if ! command -v git >/dev/null 2>&1 || ! command -v swift >/dev/null 2>&1; then
    echo "Error: Building from source requires git and Swift 6+ (run: xcode-select --install)." >&2
    exit 1
  fi

  echo "==> Cloning https://github.com/$REPO.git..."
  git clone --depth 1 "https://github.com/$REPO.git" "$TMP_DIR/src"

  echo "==> Building $APP_NAME from source..."
  (cd "$TMP_DIR/src" && chmod +x scripts/build-app.sh && ./scripts/build-app.sh)
  install_app_bundle "$TMP_DIR/src/dist/$APP_NAME.app"
}

if [ "$FROM_SOURCE" = "1" ]; then
  build_from_source
else
  if ! try_prebuilt_release; then
    echo "==> No prebuilt release archive found; falling back to local Swift build..."
    build_from_source
  fi
fi
