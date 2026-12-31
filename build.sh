#!/bin/bash
# Xcode 프로젝트를 Release로 빌드해 build/ 폴더에 CursorGlow.app과 릴리스용 CursorGlow.zip을 만든다.
set -euo pipefail
cd "$(dirname "$0")"

APP="build/CursorGlow.app"
ZIP="build/CursorGlow.zip"
DERIVED="build/xcode"
rm -rf "$APP" "$ZIP"

# 빌드하는 맥의 아키텍처용으로만 만든다.
# 배포용이므로 디버거 연결 권한(get-task-allow)과, 빌드한 맥의 경로가 담긴 디버그 기호를 뺀다.
xcodebuild -quiet -project CursorGlow.xcodeproj -scheme CursorGlow -configuration Release \
    -destination "platform=macOS,arch=$(uname -m)" -derivedDataPath "$DERIVED" \
    ARCHS="$(uname -m)" CODE_SIGN_INJECT_BASE_ENTITLEMENTS=NO DEPLOYMENT_POSTPROCESSING=YES build

# 같은 앱이 두 곳에 남지 않도록 복사하지 않고 옮긴다.
mv "$DERIVED/Build/Products/Release/CursorGlow.app" "$APP"
codesign --verify --strict "$APP"

# ditto는 압축해도 서명과 파일 속성을 보존한다.
ditto -c -k --keepParent "$APP" "$ZIP"
echo "완료: $APP, $ZIP"
