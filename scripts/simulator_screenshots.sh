#!/bin/bash
# Builds LiftHouse for the iOS Simulator, launches it (fresh install, then with demo data)
# and captures a screenshot of each screen. Fails if the app crashes on launch.
# Usage: scripts/simulator_screenshots.sh [output-dir]   (run after `xcodegen generate`)
set -euo pipefail

OUT=${1:-screenshots}
BUNDLE=io.github.istolethis.lifthouse
mkdir -p "$OUT"

if ! UDID=$(xcrun simctl list devices available -j | python3 scripts/pick_simulator.py); then
  echo "::warning::No iPhone simulator available; skipping screenshots"
  exit 0
fi
echo "Using simulator $UDID"
xcrun simctl boot "$UDID" 2>/dev/null || true
if ! xcrun simctl bootstatus "$UDID" -b; then
  echo "::warning::Simulator didn't boot; skipping screenshots"
  exit 0
fi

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

# Succeeds once the app has drawn something below the status bar.
drawn() {
  local tiny
  tiny=$(mktemp -d)/tiny.bmp
  sips -s format bmp -z 60 30 "$1" --out "$tiny" >/dev/null
  python3 scripts/is_drawn.py "$tiny"
}

shot() {
  local name=$1
  shift
  xcrun simctl launch "$UDID" "$BUNDLE" "$@" >/dev/null
  sleep 8
  # The Intel runner can take much longer than that to draw the first screen, so look before moving on.
  local running
  for _ in 1 2 3 4 5 6 7 8; do
    # Capture first: `grep -q` exiting early would break the pipe and look like a failure.
    running=$(xcrun simctl spawn "$UDID" launchctl list 2>/dev/null || true)
    if ! grep -q "$BUNDLE" <<<"$running"; then
      echo "::error::LiftHouse is not running after launching '$name' (crash on launch?)"
      find ~/Library/Logs/DiagnosticReports -name 'LiftHouse*' -mmin -10 -print -exec head -80 {} \; || true
      exit 1
    fi
    xcrun simctl io "$UDID" screenshot "$OUT/$name.png"
    if drawn "$OUT/$name.png"; then break; fi
    echo "'$name' is still blank, waiting"
    sleep 5
  done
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
shot switch-workout -demo -tab 1 -sheet workout
shot switch-rest-day -demo -tab 1 -sheet rest
shot switch-meal -demo -tab 2 -sheet meal
shot recipe-editor -demo -tab 2 -sheet recipe
shot ingredients -demo -tab 2 -sheet ingredients
ls -l "$OUT"
