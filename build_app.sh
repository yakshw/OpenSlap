#!/bin/bash
set -e

APP_NAME="OpenSlap"
APP_DIR="${APP_NAME}.app"
CONTENTS_DIR="${APP_DIR}/Contents"
MACOS_DIR="${CONTENTS_DIR}/MacOS"

echo "Cleaning up old build..."
rm -rf "${APP_DIR}"

echo "Creating App Bundle Directory Structure..."
mkdir -p "${MACOS_DIR}"
mkdir -p "${CONTENTS_DIR}/Resources"

echo "Copying App Icon..."
[ -f AppIcon.png ] && cp AppIcon.png "${CONTENTS_DIR}/Resources/"
[ -f AppIcon.icns ] && cp AppIcon.icns "${CONTENTS_DIR}/Resources/"

echo "Compiling Swift Application..."
swiftc OpenSlapApp.swift -o "${MACOS_DIR}/${APP_NAME}" -target arm64-apple-macos13.0 -parse-as-library

echo "Generating Info.plist..."
cat <<EOF > "${CONTENTS_DIR}/Info.plist"
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>CFBundleExecutable</key>
    <string>${APP_NAME}</string>
    <key>CFBundleIdentifier</key>
    <string>com.example.${APP_NAME}</string>
    <key>CFBundleName</key>
    <string>${APP_NAME}</string>
    <key>CFBundleIconFile</key>
    <string>AppIcon</string>
    <key>CFBundleShortVersionString</key>
    <string>1.0</string>
    <key>CFBundleVersion</key>
    <string>1</string>
    <key>MinimumOSVersion</key>
    <string>13.0</string>
    <key>LSUIElement</key>
    <true/>
</dict>
</plist>
EOF

echo "Build complete: ${APP_DIR} has been generated."
