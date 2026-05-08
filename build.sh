#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"

APP_NAME="SimpleMD"
BUNDLE_ID="com.kupermann.simplemd"
BUILD_DIR="build"
APP_BUNDLE="${BUILD_DIR}/${APP_NAME}.app"
BIN_PATH="${APP_BUNDLE}/Contents/MacOS/${APP_NAME}"
RES_PATH="${APP_BUNDLE}/Contents/Resources"
INSTALL_PATH="/Applications/${APP_NAME}.app"

echo ">>> Cleaning build dir"
rm -rf "${APP_BUNDLE}"
mkdir -p "${APP_BUNDLE}/Contents/MacOS"
mkdir -p "${RES_PATH}"

echo ">>> Compiling Swift sources"
SDK="$(xcrun --sdk macosx --show-sdk-path)"

# Order matters for type discovery in script-mode Swift; main.swift must be last.
swiftc \
  -sdk "${SDK}" \
  -target arm64-apple-macosx13.0 \
  -O \
  -framework AppKit \
  -framework WebKit \
  -framework ServiceManagement \
  -framework UniformTypeIdentifiers \
  -o "${BIN_PATH}" \
  src/Logger.swift \
  src/Markdown.swift \
  src/Format.swift \
  src/EditorTextView.swift \
  src/DocxWriter.swift \
  src/Window.swift \
  src/App.swift \
  src/SelfTest.swift \
  src/main.swift

echo ">>> Copying Info.plist"
cp src/Info.plist "${APP_BUNDLE}/Contents/Info.plist"

echo ">>> Codesign (ad-hoc)"
codesign --force --deep --sign - "${APP_BUNDLE}"

echo ">>> Built: ${APP_BUNDLE}"
ls -la "${APP_BUNDLE}/Contents/MacOS"
file "${BIN_PATH}"
