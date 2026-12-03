#!/bin/bash
# 빌드한 앱을 /Applications에 설치하고 실행한다.
set -euo pipefail
cd "$(dirname "$0")/.."

APP="build/Build/Products/Release/M3Tidy.app"
DEST="/Applications/M3Tidy.app"

# 예전 빌드를 그대로 설치하지 않도록 항상 빌드한다(바뀐 게 없으면 금방 끝난다).
./scripts/build.sh

# 실행 중이면 종료
pkill -x M3Tidy 2>/dev/null && sleep 1 || true

# 옛 이름(M3BulletJournal) 앱이 있으면 끄고 휴지통으로 옮긴다(데이터는 새 앱이 처음 실행할 때 가져온다).
OLD="/Applications/M3BulletJournal.app"
if [ -d "$OLD" ]; then
  pkill -x M3BulletJournal 2>/dev/null && sleep 1 || true
  mv "$OLD" "$HOME/.Trash/M3BulletJournal-$(date +%Y%m%d%H%M%S).app"
  echo "옛 앱을 휴지통으로 옮겼어요: $OLD"
fi

rm -rf "$DEST"
cp -R "$APP" "$DEST"
echo "설치 완료: $DEST"
open "$DEST"
