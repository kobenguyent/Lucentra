#!/bin/bash
set -euo pipefail

# Lucentra Local MacBook Pro Installer — No Apple Developer Account Required!
# Builds a native release binary, packages Lucentra.app with icon & document associations,
# applies ad-hoc signature (or optional local Keychain cert "Lucentra Local Dev"),
# clears quarantine attributes, registers with LaunchServices, installs to /Applications (or ~/Applications),
# and launches Lucentra ready for testing.

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
APP_NAME="Lucentra"
INSTALL_DIR="/Applications"
VERSION=""
BUILD_NUMBER="1"
GITHUB_REPO="${GITHUB_REPO:-kobenguyent/Lucentra}"
LAUNCH_AFTER="true"

while [[ $# -gt 0 ]]; do
  case "$1" in
    --user) INSTALL_DIR="$HOME/Applications"; shift ;;
    --install-dir) INSTALL_DIR="$2"; shift 2 ;;
    --version) VERSION="${2#v}"; shift 2 ;;
    --build|--build-number) BUILD_NUMBER="$2"; shift 2 ;;
    --github-repo) GITHUB_REPO="$2"; shift 2 ;;
    --no-launch) LAUNCH_AFTER="false"; shift ;;
    *) echo "Unknown argument: $1" >&2; exit 1 ;;
  esac
done

# Derive version from latest git tag if not supplied
if [[ -z "$VERSION" ]]; then
  if git -C "$ROOT_DIR" describe --tags --abbrev=0 >/dev/null 2>&1; then
    VERSION="$(git -C "$ROOT_DIR" describe --tags --abbrev=0 | sed 's/^v//')"
  else
    VERSION="1.0.0"
  fi
fi

# Auto-detect optional local self-signed Keychain cert named "Lucentra Local Dev"
if [[ -z "${CODESIGN_IDENTITY:-}" ]]; then
  if security find-identity -v -p codesigning 2>/dev/null | grep -q '"Lucentra Local Dev"'; then
    echo "==> Found local Keychain signing certificate 'Lucentra Local Dev'; using it."
    export CODESIGN_IDENTITY="Lucentra Local Dev"
  fi
fi

chmod +x "$ROOT_DIR/scripts/package-app.sh"
"$ROOT_DIR/scripts/package-app.sh" \
  --version "$VERSION" \
  --build-number "$BUILD_NUMBER" \
  --github-repo "$GITHUB_REPO" \
  --arch native

SRC_APP="$ROOT_DIR/build/${APP_NAME}.app"

# Fallback to ~/Applications automatically if /Applications is not writable
if [[ ! -d "$INSTALL_DIR" ]]; then
  mkdir -p "$INSTALL_DIR"
fi
if [[ ! -w "$INSTALL_DIR" ]]; then
  echo "==> ${INSTALL_DIR} is not writable without sudo; falling back to ${HOME}/Applications"
  INSTALL_DIR="$HOME/Applications"
  mkdir -p "$INSTALL_DIR"
fi

DEST_APP="${INSTALL_DIR}/${APP_NAME}.app"

# Close any currently running Lucentra instance cleanly before replacing
if pgrep -x "$APP_NAME" >/dev/null 2>&1; then
  echo "==> Closing running ${APP_NAME} instance before updating..."
  osascript -e "tell application \"${APP_NAME}\" to quit" >/dev/null 2>&1 || true
  sleep 1
  pkill -x "$APP_NAME" >/dev/null 2>&1 || true
fi

echo "==> Installing ${APP_NAME}.app -> ${DEST_APP}"
rm -rf "$DEST_APP"
ditto "$SRC_APP" "$DEST_APP"
xattr -cr "$DEST_APP" 2>/dev/null || true
codesign --verify --deep --strict "$DEST_APP"

# Register with LaunchServices so Finder "Open With -> Lucentra" works immediately
LSREG="/System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister"
if [[ -x "$LSREG" ]]; then
  "$LSREG" -f "$DEST_APP" >/dev/null 2>&1 || true
fi

echo "==> Installed ${APP_NAME} v${VERSION} successfully at ${DEST_APP}"

if [[ "$LAUNCH_AFTER" == "true" ]]; then
  echo "==> Launching ${APP_NAME}..."
  open -n "$DEST_APP"
fi
