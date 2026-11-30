#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
APP_NAME="Google Messages"
EXEC_NAME="GoogleMessages"
BUILD_DIR="$ROOT_DIR/build"
APP_BUNDLE="$BUILD_DIR/$APP_NAME.app"
CONTENTS_DIR="$APP_BUNDLE/Contents"
MACOS_DIR="$CONTENTS_DIR/MacOS"
RESOURCES_DIR="$CONTENTS_DIR/Resources"
ICONSET_DIR="$BUILD_DIR/AppIcon.iconset"

ARCH="$(uname -m)"
TARGET="${ARCH}-apple-macosx13.0"

echo "Building $APP_NAME.app ($TARGET)..."

rm -rf "$APP_BUNDLE" "$ICONSET_DIR"
mkdir -p "$MACOS_DIR" "$RESOURCES_DIR"

# Compile Swift sources
swiftc \
  -O \
  -target "$TARGET" \
  -framework Cocoa \
  -framework WebKit \
  -framework UserNotifications \
  "$ROOT_DIR/Sources/main.swift" \
  "$ROOT_DIR/Sources/WebBridge.swift" \
  "$ROOT_DIR/Sources/AppDelegate.swift" \
  -o "$MACOS_DIR/$EXEC_NAME"

# Copy Info.plist
cp "$ROOT_DIR/Resources/Info.plist" "$CONTENTS_DIR/Info.plist"

# Generate AppIcon.icns
swift "$ROOT_DIR/Scripts/make_icon.swift" "$RESOURCES_DIR/AppIcon.icns"

# Ad-hoc code sign so macOS retains notification & media permissions
codesign --force --deep --sign - "$APP_BUNDLE"

echo "Built: $APP_BUNDLE"

if [[ "${1:-}" == "--install" ]]; then
  INSTALL_DIR="$HOME/Applications"
  mkdir -p "$INSTALL_DIR"
  rm -rf "$INSTALL_DIR/$APP_NAME.app"
  cp -R "$APP_BUNDLE" "$INSTALL_DIR/$APP_NAME.app"
  echo "Installed to: $INSTALL_DIR/$APP_NAME.app"
fi
