#!/bin/bash
# build/ 폴더에 CursorGlow.app과 릴리스용 CursorGlow.zip을 만든다.
set -euo pipefail
cd "$(dirname "$0")"

APP="build/CursorGlow.app"
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp Info.plist "$APP/Contents/Info.plist"
cp Icon/AppIcon.icns "$APP/Contents/Resources/AppIcon.icns"
cp LICENSE "$APP/Contents/Resources/LICENSE.txt"

swiftc -O -parse-as-library -swift-version 6 -default-isolation MainActor \
    -target "$(uname -m)-apple-macosx13.0" \
    ./*.swift -o "$APP/Contents/MacOS/CursorGlow"

codesign --force --sign - "$APP"

# ditto는 압축해도 서명과 파일 속성을 보존한다.
ZIP="build/CursorGlow.zip"
rm -f "$ZIP"
ditto -c -k --keepParent "$APP" "$ZIP"
echo "완료: $APP, $ZIP"
