#!/bin/bash
# iOS 앱을 시뮬레이터용으로 빌드한다(서명 없음). 결과: ios/build/Build/Products/Debug-iphonesimulator/M3BulletJournal.app
# 실제 아이폰에 설치하려면 Xcode로 ios/M3BulletJournaliOS.xcodeproj 를 열고 기기를 골라 실행한다(개인 팀 서명).
set -euo pipefail
cd "$(dirname "$0")/../ios"

command -v xcodegen >/dev/null || { echo "xcodegen이 필요합니다: brew install xcodegen"; exit 1; }

xcodegen generate --quiet
xcodebuild \
  -project M3BulletJournaliOS.xcodeproj \
  -scheme M3BulletJournaliOS \
  -configuration "${CONFIGURATION:-Debug}" \
  -sdk iphonesimulator \
  -destination 'generic/platform=iOS Simulator' \
  -derivedDataPath build \
  CODE_SIGNING_ALLOWED=NO \
  -quiet \
  build

echo "빌드 완료: ios/build/Build/Products/${CONFIGURATION:-Debug}-iphonesimulator/M3BulletJournal.app"
