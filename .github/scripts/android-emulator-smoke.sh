#!/usr/bin/env bash
set -euo pipefail

mkdir -p test-output
adb devices -l
adb wait-for-device

# sys.boot_completed can become 1 before PackageManager and ActivityManager
# have finished registering their binder services. Do not restart ADB while
# Android is still bringing those services online.
services_ready=0
for attempt in $(seq 1 90); do
  package_service="$(adb shell service check package 2>/dev/null | tr -d '\r' || true)"
  activity_service="$(adb shell service check activity 2>/dev/null | tr -d '\r' || true)"
  if [[ "$package_service" == *"found"* ]] &&
     [[ "$activity_service" == *"found"* ]] &&
     adb shell cmd package list packages >/dev/null 2>&1; then
    services_ready=1
    break
  fi
  echo "Waiting for Android PackageManager/ActivityManager (attempt ${attempt}/90)."
  sleep 2
done

if [[ "$services_ready" -ne 1 ]]; then
  echo "Android framework services did not become ready."
  adb shell getprop sys.boot_completed || true
  adb shell service list || true
  adb logcat -d -t 3000 > test-output/boot-logcat.txt || true
  exit 1
fi

installed=0
for attempt in 1 2 3 4 5; do
  # TCG-based hosted emulators can report boot-complete and then briefly lose
  # system_server binder services under load. Re-check framework health before
  # every install rather than treating the first successful probe as permanent.
  services_ready=0
  for probe in $(seq 1 30); do
    package_service="$(adb shell service check package 2>/dev/null | tr -d '\r' || true)"
    activity_service="$(adb shell service check activity 2>/dev/null | tr -d '\r' || true)"
    if [[ "$package_service" == *"found"* ]] &&
       [[ "$activity_service" == *"found"* ]] &&
       adb shell cmd package list packages >/dev/null 2>&1; then
      services_ready=1
      break
    fi
    echo "Android framework services unavailable before install (probe ${probe}/30)."
    sleep 2
  done

  if [[ "$services_ready" -ne 1 ]]; then
    echo "Framework services did not recover before install attempt ${attempt}/5."
    adb shell getprop sys.boot_completed || true
    adb shell service check package || true
    adb shell service check activity || true
    adb logcat -d -t 3000 > "test-output/install-attempt-${attempt}-logcat.txt" || true
    sleep $((attempt * 5))
    continue
  fi

  if [[ "$attempt" -le 3 ]]; then
    install_args=(-r)
  else
    # Avoid adb's streaming install path as a fallback on unstable transports.
    install_args=(--no-streaming -r)
  fi
  if adb install "${install_args[@]}" artifacts/app-debug.apk; then
    installed=1
    break
  fi
  echo "APK installation failed (attempt ${attempt}/5); preserving emulator and collecting diagnostics."
  adb shell service check package || true
  adb shell service check activity || true
  adb logcat -d -t 3000 > "test-output/install-attempt-${attempt}-logcat.txt" || true
  sleep $((attempt * 8))
done

if [[ "$installed" -ne 1 ]]; then
  echo "Could not install LikeDo APK after five attempts."
  adb shell getprop sys.boot_completed || true
  adb shell service list || true
  adb logcat -d -t 5000 > test-output/install-logcat.txt || true
  exit 1
fi

adb logcat -c || echo "::warning::Could not clear Android log buffer; filtering crash evidence by app process."
adb shell am force-stop com.example.likedo
adb shell am start -n com.example.likedo/.MainActivity
sleep 25
if ! adb shell pidof com.example.likedo >/dev/null; then
  echo "LikeDo process is not running after launch; collecting crash diagnostics."
  adb shell dumpsys activity activities > test-output/launch-activities.txt || true
  adb shell dumpsys package com.example.likedo > test-output/launch-package.txt || true
  adb logcat -d -t 8000 > test-output/launch-logcat-full.txt || true
  adb logcat -d -t 8000 -s AndroidRuntime:E flutter:I flutter:E ActivityTaskManager:E > test-output/launch-logcat-filtered.txt || true
  grep -n -E "FATAL EXCEPTION|Process: com.example.likedo|Fatal signal|SIGABRT|Unable to start" test-output/launch-logcat-full.txt > test-output/launch-crash-summary.txt || true
  exit 1
fi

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
