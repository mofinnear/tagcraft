#!/usr/bin/env bash
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
SRCS=("$ROOT/Sources"/*.swift)
VERSION="${TAGCRAFT_VERSION:-1.1.1}"
MODE="install"
DIST_DIR="$ROOT/dist"

while [[ $# -gt 0 ]]; do
  case "$1" in
    --dist)
      MODE="dist"
      shift
      ;;
    --release)
      MODE="release"
      if [[ $# -gt 1 && "${2:-}" != --* ]]; then
        VERSION="$2"
        shift 2
      else
        shift
      fi
      ;;
    *)
      echo "Unknown option: $1" >&2
      exit 1
      ;;
  esac
done

BUILD_TMP="${BUILD_TMP:-$ROOT/.build/tagcraft}"
mkdir -p "$BUILD_TMP"

if [[ "$MODE" == "install" ]]; then
  APP_BUNDLE="${APP_BUNDLE:-/Applications/TagCraft.app}"
else
  mkdir -p "$DIST_DIR"
  APP_BUNDLE="$BUILD_TMP/TagCraft.app"
  rm -rf "$APP_BUNDLE"
fi

echo "[1/4] Compiling TagCraft v${VERSION} universal binary (arm64 + x86_64, minos 13.0)..."
swiftc -O -target arm64-apple-macos13.0 -parse-as-library \
  -framework SwiftUI -framework AppKit -framework CoreImage -framework ImageIO -framework UniformTypeIdentifiers \
  "${SRCS[@]}" -o "$BUILD_TMP/TagCraft-arm64"

swiftc -O -target x86_64-apple-macos13.0 -parse-as-library \
  -framework SwiftUI -framework AppKit -framework CoreImage -framework ImageIO -framework UniformTypeIdentifiers \
  "${SRCS[@]}" -o "$BUILD_TMP/TagCraft-x86_64"

lipo -create -output "$BUILD_TMP/TagCraft" "$BUILD_TMP/TagCraft-arm64" "$BUILD_TMP/TagCraft-x86_64"

echo "[2/4] Assembling $APP_BUNDLE ..."
mkdir -p "$APP_BUNDLE/Contents/MacOS" "$APP_BUNDLE/Contents/Resources"
cp "$BUILD_TMP/TagCraft" "$APP_BUNDLE/Contents/MacOS/TagCraft"
chmod +x "$APP_BUNDLE/Contents/MacOS/TagCraft"

if [[ -f "$ROOT/assets/TagCraft.icns" ]]; then
  cp "$ROOT/assets/TagCraft.icns" "$APP_BUNDLE/Contents/Resources/TagCraft.icns"
fi

cat > "$APP_BUNDLE/Contents/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>CFBundleDevelopmentRegion</key>
  <string>en</string>
  <key>CFBundleLocalizations</key>
  <array>
    <string>en</string>
    <string>zh-Hans</string>
    <string>zh-Hant</string>
    <string>ja</string>
    <string>ko</string>
  </array>
  <key>CFBundleDisplayName</key>
  <string>TagCraft</string>
  <key>CFBundleName</key>
  <string>TagCraft</string>
  <key>CFBundleExecutable</key>
  <string>TagCraft</string>
  <key>CFBundleIdentifier</key>
  <string>io.github.mofinnear.tagcraft</string>
  <key>CFBundleInfoDictionaryVersion</key>
  <string>6.0</string>
  <key>CFBundlePackageType</key>
  <string>APPL</string>
  <key>CFBundleShortVersionString</key>
  <string>${VERSION}</string>
  <key>CFBundleVersion</key>
  <string>${VERSION}</string>
  <key>CFBundleIconFile</key>
  <string>TagCraft</string>
  <key>LSApplicationCategoryType</key>
  <string>public.app-category.graphics-design</string>
  <key>LSMinimumSystemVersion</key>
  <string>13.0</string>
  <key>NSHighResolutionCapable</key>
  <true/>
  <key>NSHumanReadableCopyright</key>
  <string>MIT License — mofinnear &amp; TagCraft Contributors</string>
  <key>NSPrincipalClass</key>
  <string>NSApplication</string>
</dict>
</plist>
PLIST

plutil -lint "$APP_BUNDLE/Contents/Info.plist"

echo "[3/4] Ad-hoc signing & strictly verifying..."
xattr -cr "$APP_BUNDLE" 2>/dev/null || true
codesign --force --deep --sign - "$APP_BUNDLE"
codesign --verify --deep --strict "$APP_BUNDLE"
CS_INFO="$(codesign -dvv "$APP_BUNDLE" 2>&1)"
grep -q "Identifier=io.github.mofinnear.tagcraft" <<< "$CS_INFO"
grep -q "Info.plist entries=" <<< "$CS_INFO"

echo "[4/4] Running headless self-test..."
"$APP_BUNDLE/Contents/MacOS/TagCraft" --version
"$APP_BUNDLE/Contents/MacOS/TagCraft" --self-test
file "$APP_BUNDLE/Contents/MacOS/TagCraft"

if [[ "$MODE" == "install" ]]; then
  /System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister -f -R -trusted "$APP_BUNDLE" >/dev/null 2>&1 || true
  echo "[DONE] Installed $APP_BUNDLE"
else
  DMG_NAME="tagcraft-${VERSION}-macos-universal.dmg"
  DMG_PATH="$DIST_DIR/$DMG_NAME"
  STAGING="$BUILD_TMP/dmg-staging"
  rm -rf "$STAGING" "$DMG_PATH"
  mkdir -p "$STAGING"
  cp -R "$APP_BUNDLE" "$STAGING/TagCraft.app"
  ln -s /Applications "$STAGING/Applications"
  hdiutil create -volname "TagCraft ${VERSION}" -srcfolder "$STAGING" -ov -format UDZO "$DMG_PATH"
  (cd "$DIST_DIR" && shasum -a 256 "$DMG_NAME" > SHA256SUMS.txt)
  echo "[DONE] Packaged $DMG_PATH"
  cat "$DIST_DIR/SHA256SUMS.txt"
fi
