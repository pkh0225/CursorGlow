#!/bin/bash
# CursorGlow.app을 build/ 폴더에 만든다.
set -euo pipefail
cd "$(dirname "$0")"

APP="build/CursorGlow.app"
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp Info.plist "$APP/Contents/Info.plist"
cp Icon/AppIcon.icns "$APP/Contents/Resources/AppIcon.icns"

swiftc -O -parse-as-library -swift-version 6 -default-isolation MainActor \
    -target "$(uname -m)-apple-macosx13.0" \
    ./*.swift -o "$APP/Contents/MacOS/CursorGlow"

codesign --force --sign - "$APP"
echo "완료: $APP"
