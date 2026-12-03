#!/bin/bash
# 프로젝트를 만들고 Release로 빌드한다. 결과: build/Build/Products/Release/M3BulletJournal.app
set -euo pipefail
cd "$(dirname "$0")/.."

command -v xcodegen >/dev/null || { echo "xcodegen이 필요합니다: brew install xcodegen"; exit 1; }

xcodegen generate --quiet
xcodebuild \
  -project M3BulletJournal.xcodeproj \
  -scheme M3BulletJournal \
  -destination "platform=macOS,arch=$(uname -m)" \
  -configuration "${CONFIGURATION:-Release}" \
  -derivedDataPath build \
  -quiet \
  build

echo "빌드 완료: build/Build/Products/${CONFIGURATION:-Release}/M3BulletJournal.app"
