#!/bin/bash
# 안드로이드 앱(APK)을 빌드한다. 결과: android/app/build/outputs/apk/debug/app-debug.apk
# 기기가 adb로 연결돼 있고 --install 을 주면 설치까지 한다.
set -euo pipefail
cd "$(dirname "$0")/../android"

export JAVA_HOME="${JAVA_HOME_21:-$(/usr/libexec/java_home -v 21)}"
export ANDROID_HOME="${ANDROID_HOME:-$HOME/Library/Android/sdk}"

./gradlew testDebugUnitTest assembleDebug --console=plain -q
APK="app/build/outputs/apk/debug/app-debug.apk"
echo "빌드 완료: android/$APK"

if [ "${1:-}" = "--install" ]; then
  "$ANDROID_HOME/platform-tools/adb" install -r "$APK"
  echo "설치 완료"
fi
