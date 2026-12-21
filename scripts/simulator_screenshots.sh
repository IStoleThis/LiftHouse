#!/bin/bash
# Builds LiftHouse for the iOS Simulator, launches it (fresh install, then with demo data)
# and captures a screenshot of each screen. Fails if the app crashes on launch.
# Usage: scripts/simulator_screenshots.sh [output-dir]   (run after `xcodegen generate`)
set -euo pipefail

OUT=${1:-screenshots}
BUNDLE=io.github.istolethis.lifthouse
mkdir -p "$OUT"

UDID=$(xcrun simctl list devices available -j | python3 scripts/pick_simulator.py)
echo "Using simulator $UDID"
xcrun simctl boot "$UDID" 2>/dev/null || true
xcrun simctl bootstatus "$UDID" -b

xcodebuild \
  -project LiftHouse.xcodeproj \
  -scheme LiftHouse \
  -configuration Debug \
  -destination "id=$UDID" \
  -derivedDataPath build-sim \
  CODE_SIGNING_ALLOWED=YES CODE_SIGNING_REQUIRED=NO CODE_SIGN_IDENTITY=- \
  build 2>&1 | tee sim-build.log | xcbeautify --renderer github-actions

APP=build-sim/Build/Products/Debug-iphonesimulator/LiftHouse.app
xcrun simctl status_bar "$UDID" override --time "9:41" --batteryState charged --batteryLevel 100 \
  --cellularBars 4 --wifiBars 3 || true
xcrun simctl install "$UDID" "$APP"

shot() {
  local name=$1
  shift
  xcrun simctl launch "$UDID" "$BUNDLE" "$@" >/dev/null
  sleep 8
  if ! xcrun simctl spawn "$UDID" launchctl list | grep -q "$BUNDLE"; then
    echo "::error::LiftHouse is not running after launching '$name' (crash on launch?)"
    find ~/Library/Logs/DiagnosticReports -name 'LiftHouse*' -mmin -10 -print -exec head -80 {} \; || true
    exit 1
  fi
  xcrun simctl io "$UDID" screenshot "$OUT/$name.png"
  xcrun simctl terminate "$UDID" "$BUNDLE" || true
  sleep 2
}

shot onboarding
shot today -demo -tab 0
shot workout -demo -tab 0 -workout
shot program -demo -tab 1
shot meals -demo -tab 2
shot groceries -demo -tab 3
shot me -demo -tab 4
ls -l "$OUT"
