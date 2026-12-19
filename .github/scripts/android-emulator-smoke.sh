#!/usr/bin/env bash
set -euo pipefail

mkdir -p test-output
adb devices -l

installed=0
for attempt in 1 2 3; do
  adb wait-for-device
  booted="$(adb shell getprop sys.boot_completed 2>/dev/null | tr -d '\r')"
  if [[ "$booted" == "1" ]] && adb shell cmd package list packages >/dev/null 2>&1 && adb install -r artifacts/app-debug.apk; then
    installed=1
    break
  fi
  echo "APK installation failed or Package Manager is not ready (attempt ${attempt}/3); restarting ADB transport."
  adb reconnect device || true
  adb kill-server || true
  adb start-server || true
  sleep $((attempt * 10))
done

if [[ "$installed" -ne 1 ]]; then
  echo "Could not install LikeDo APK after three attempts."
  exit 1
fi

adb logcat -c || echo "::warning::Could not clear Android log buffer; filtering crash evidence by app process."
adb shell am force-stop com.example.likedo
adb shell am start -n com.example.likedo/.MainActivity
sleep 25
adb shell pidof com.example.likedo >/dev/null || { echo "LikeDo process is not running after launch."; exit 1; }

captured=0
for attempt in 1 2 3; do
  adb wait-for-device
  if adb -s emulator-5554 exec-out screencap -p > test-output/likedo-home.png && test -s test-output/likedo-home.png; then
    captured=1
    break
  fi
  echo "Screenshot capture failed (attempt ${attempt}/3); reconnecting ADB."
  adb reconnect device || true
  sleep $((attempt * 5))
done

if [[ "$captured" -ne 1 ]]; then
  echo "Could not capture Android emulator screenshot after three attempts."
  exit 1
fi

adb logcat -d -t 5000 -s AndroidRuntime:E > test-output/logcat.txt
if grep -q "Process: com.example.likedo, PID:" test-output/logcat.txt; then
  echo "LikeDo crashed during emulator launch."
  exit 1
fi
