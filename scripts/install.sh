#!/bin/bash
# 빌드한 앱을 /Applications에 설치하고 실행한다.
set -euo pipefail
cd "$(dirname "$0")/.."

APP="build/Build/Products/Release/M3BulletJournal.app"
DEST="/Applications/M3BulletJournal.app"

# 예전 빌드를 그대로 설치하지 않도록 항상 빌드한다(바뀐 게 없으면 금방 끝난다).
./scripts/build.sh

# 실행 중이면 종료
pkill -x M3BulletJournal 2>/dev/null && sleep 1 || true

rm -rf "$DEST"
cp -R "$APP" "$DEST"
echo "설치 완료: $DEST"
open "$DEST"
