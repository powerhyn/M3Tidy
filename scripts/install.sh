#!/bin/bash
# 빌드한 앱을 /Applications에 설치하고 실행한다.
set -euo pipefail
cd "$(dirname "$0")/.."

APP="build/Build/Products/Release/M3BulletJournal.app"
DEST="/Applications/M3BulletJournal.app"

[ -d "$APP" ] || ./scripts/build.sh

# 실행 중이면 종료
pkill -x M3BulletJournal 2>/dev/null && sleep 1 || true

rm -rf "$DEST"
cp -R "$APP" "$DEST"
echo "설치 완료: $DEST"
open "$DEST"
