#!/bin/bash
set -euo pipefail

# Packages Lucentra as a native macOS .app bundle, ZIP archive, DMG installer, and SHA256SUMS.txt.
# Works seamlessly WITHOUT an Apple Developer account (ad-hoc signed) or WITH a Developer ID / local Keychain cert.

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
APP_NAME="Lucentra"
BUNDLE_ID="com.kobenguyent.Lucentra"
VERSION="1.0.0"
BUILD_NUMBER="1"
GITHUB_REPO="${GITHUB_REPO:-kobenguyent/Lucentra}"
ARCH_MODE="native"
OUTPUT_DIR="$ROOT_DIR/build"

while [[ $# -gt 0 ]]; do
  case "$1" in
    --version) VERSION="${2#v}"; shift 2 ;;
    --build-number|--build) BUILD_NUMBER="$2"; shift 2 ;;
    --github-repo) GITHUB_REPO="$2"; shift 2 ;;
    --arch) ARCH_MODE="$2"; shift 2 ;;
    --output-dir) OUTPUT_DIR="$2"; shift 2 ;;
    *) echo "Unknown argument: $1" >&2; exit 1 ;;
  esac
done

mkdir -p "$OUTPUT_DIR"
APP_BUNDLE="$OUTPUT_DIR/${APP_NAME}.app"
CONTENTS_DIR="$APP_BUNDLE/Contents"
MACOS_DIR="$CONTENTS_DIR/MacOS"
RESOURCES_DIR="$CONTENTS_DIR/Resources"

echo "==> Packaging ${APP_NAME} v${VERSION} (build ${BUILD_NUMBER}) [${ARCH_MODE}]"

# 1. Build Release Binary
cd "$ROOT_DIR"
if [[ "$ARCH_MODE" == "universal" ]]; then
  echo "==> Building Universal Binary (arm64 + x86_64)..."
  swift build -c release --arch arm64
  swift build -c release --arch x86_64
  ARM_BIN="$(swift build -c release --arch arm64 --show-bin-path)/${APP_NAME}"
  X86_BIN="$(swift build -c release --arch x86_64 --show-bin-path)/${APP_NAME}"
  BUILT_BIN="$OUTPUT_DIR/${APP_NAME}-universal-bin"
  lipo -create "$ARM_BIN" "$X86_BIN" -output "$BUILT_BIN"
  ARCH_LABEL="universal"
else
  HOST_ARCH="$(uname -m)"
  echo "==> Building Native Release Binary (${HOST_ARCH})..."
  swift build -c release
  BUILT_BIN="$(swift build -c release --show-bin-path)/${APP_NAME}"
  ARCH_LABEL="$HOST_ARCH"
fi

# 2. Generate App Icon (.icns)
ICON_WORK_DIR="$OUTPUT_DIR/.icon-work"
rm -rf "$ICON_WORK_DIR"
mkdir -p "$ICON_WORK_DIR"
swift "$ROOT_DIR/scripts/generate-icon.swift" "$ICON_WORK_DIR"
ICON_ICNS="$ICON_WORK_DIR/AppIcon.icns"
iconutil -c icns "$ICON_WORK_DIR/AppIcon.iconset" -o "$ICON_ICNS"

# 3. Assemble Lucentra.app Bundle
rm -rf "$APP_BUNDLE"
mkdir -p "$MACOS_DIR" "$RESOURCES_DIR"
cp "$BUILT_BIN" "$MACOS_DIR/${APP_NAME}"
chmod +x "$MACOS_DIR/${APP_NAME}"
cp "$ICON_ICNS" "$RESOURCES_DIR/AppIcon.icns"

if [[ "$ARCH_MODE" == "universal" ]]; then
  rm -f "$BUILT_BIN"
fi
rm -rf "$ICON_WORK_DIR"

cat > "$CONTENTS_DIR/Info.plist" <<EOF
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>CFBundleDevelopmentRegion</key>
    <string>en</string>
    <key>CFBundleDisplayName</key>
    <string>${APP_NAME}</string>
    <key>CFBundleExecutable</key>
    <string>${APP_NAME}</string>
    <key>CFBundleIconFile</key>
    <string>AppIcon</string>
    <key>CFBundleIdentifier</key>
    <string>${BUNDLE_ID}</string>
    <key>CFBundleInfoDictionaryVersion</key>
    <string>6.0</string>
    <key>CFBundleName</key>
    <string>${APP_NAME}</string>
    <key>CFBundlePackageType</key>
    <string>APPL</string>
    <key>CFBundleShortVersionString</key>
    <string>${VERSION}</string>
    <key>CFBundleVersion</key>
    <string>${BUILD_NUMBER}</string>
    <key>LSApplicationCategoryType</key>
    <string>public.app-category.photography</string>
    <key>LSMinimumSystemVersion</key>
    <string>14.0</string>
    <key>LucentraGitHubRepo</key>
    <string>${GITHUB_REPO}</string>
    <key>NSHighResolutionCapable</key>
    <true/>
    <key>NSHumanReadableCopyright</key>
    <string>Copyright © 2026 Lucentra Studio Contributors. MIT License.</string>
    <key>NSPrincipalClass</key>
    <string>NSApplication</string>
    <key>NSSupportsAutomaticGraphicsSwitching</key>
    <true/>
    <key>CFBundleDocumentTypes</key>
    <array>
        <dict>
            <key>CFBundleTypeName</key>
            <string>Photo Image</string>
            <key>CFBundleTypeRole</key>
            <string>Editor</string>
            <key>LSHandlerRank</key>
            <string>Alternate</string>
            <key>LSItemContentTypes</key>
            <array>
                <string>public.image</string>
                <string>public.jpeg</string>
                <string>public.png</string>
                <string>public.heic</string>
                <string>public.heif</string>
                <string>public.tiff</string>
                <string>org.webmproject.webp</string>
                <string>com.compuserve.gif</string>
                <string>com.microsoft.bmp</string>
                <string>public.camera-raw-image</string>
            </array>
        </dict>
        <dict>
            <key>CFBundleTypeName</key>
            <string>Movie Video</string>
            <key>CFBundleTypeRole</key>
            <string>Editor</string>
            <key>LSHandlerRank</key>
            <string>Alternate</string>
            <key>LSItemContentTypes</key>
            <array>
                <string>public.movie</string>
                <string>public.mpeg-4</string>
                <string>com.apple.quicktime-movie</string>
                <string>com.apple.m4v-video</string>
                <string>public.video</string>
            </array>
        </dict>
        <dict>
            <key>CFBundleTypeName</key>
            <string>Lucentra Studio Project</string>
            <key>CFBundleTypeExtensions</key>
            <array>
                <string>lucentra</string>
            </array>
            <key>CFBundleTypeRole</key>
            <string>Editor</string>
            <key>LSHandlerRank</key>
            <string>Owner</string>
        </dict>
    </array>
</dict>
</plist>
EOF

# 4. Code Signing (Developer ID / Local Dev Cert when provided, otherwise ad-hoc sign for Apple Silicon & local testing)
if [[ -n "${CODESIGN_IDENTITY:-}" ]]; then
  echo "==> Signing with certificate identity: ${CODESIGN_IDENTITY}"
  if [[ "$CODESIGN_IDENTITY" == *"Developer ID"* ]]; then
    codesign --force --deep --options runtime --timestamp --sign "$CODESIGN_IDENTITY" "$APP_BUNDLE"
  else
    codesign --force --deep --sign "$CODESIGN_IDENTITY" "$APP_BUNDLE"
  fi
else
  echo "==> Applying ad-hoc signature (no Apple Developer account required)..."
  codesign --force --deep --sign - "$APP_BUNDLE"
fi
xattr -cr "$APP_BUNDLE" 2>/dev/null || true
codesign --verify --deep --strict "$APP_BUNDLE"

# 5. Create ZIP archive (preferred for fast in-app auto-updates)
ZIP_NAME="${APP_NAME}-v${VERSION}-macos-${ARCH_LABEL}.zip"
ZIP_PATH="$OUTPUT_DIR/$ZIP_NAME"
rm -f "$ZIP_PATH"
echo "==> Creating ZIP archive: ${ZIP_NAME}"
ditto -c -k --sequesterRsrc --keepParent "$APP_BUNDLE" "$ZIP_PATH"

# 6. Create DMG disk image with /Applications drag-and-drop symlink
DMG_NAME="${APP_NAME}-v${VERSION}-macos-${ARCH_LABEL}.dmg"
DMG_PATH="$OUTPUT_DIR/$DMG_NAME"
DMG_STAGING="$OUTPUT_DIR/.dmg-staging"
rm -rf "$DMG_STAGING" "$DMG_PATH"
mkdir -p "$DMG_STAGING"
ditto "$APP_BUNDLE" "$DMG_STAGING/${APP_NAME}.app"
ln -s /Applications "$DMG_STAGING/Applications"
echo "==> Creating DMG installer: ${DMG_NAME}"
hdiutil create \
  -volname "${APP_NAME} ${VERSION}" \
  -srcfolder "$DMG_STAGING" \
  -ov \
  -format UDZO \
  "$DMG_PATH" >/dev/null
rm -rf "$DMG_STAGING"

# 7. Generate SHA256SUMS.txt (verified by Lucentra in-app Auto-Update cryptographic verifier)
SUMS_PATH="$OUTPUT_DIR/SHA256SUMS.txt"
(
  cd "$OUTPUT_DIR"
  shasum -a 256 "$ZIP_NAME" "$DMG_NAME" > "$SUMS_PATH"
)

echo "==> Packaging complete!"
echo "    App Bundle : $APP_BUNDLE"
echo "    ZIP Archive: $ZIP_PATH"
echo "    DMG Image  : $DMG_PATH"
echo "    Checksums  : $SUMS_PATH"
