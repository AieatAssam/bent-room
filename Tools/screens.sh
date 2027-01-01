#!/bin/bash
# Photographs every screen of the Debug app on each simulator, at one Dynamic Type size.
#
# Usage: Tools/screens.sh <out dir> <content size or "large"> <UDID>...
#
# The app is .build/DerivedData/Build/Products/Debug-iphonesimulator/BentRoom.app. When it is missing, this
# script builds it first with:
#   DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer xcodebuild -project BentRoom.xcodeproj \
#     -scheme BentRoom -configuration Debug -destination 'generic/platform=iOS Simulator' \
#     -derivedDataPath .build/DerivedData build
# Each simulator's pictures go to <out dir>/<device name with dashes>/<case>.png. The cases are the
# ScreenGallery names; SCREENS="a b c" overrides them, and
# EXTRA_ARGUMENTS="-guideOff" shows the levels with the way hidden. The simulators are left running, and the content
# size is set back to large at the end.
set -euo pipefail

# How long each screen is given to draw after it launches, in seconds. Bent builds its rooms first: with several
# simulators running, endBent and playFourTurns need about 8.
SETTLE_SECONDS=${SETTLE_SECONDS:-2.5}
ALL_CASES="firstRun tour1 tour2 tour3 tour4 levels levelsFinished cameraDenied cameraUnsupported setupPlace setupConfirm setupTrackingLost setupMoved playPlaced playStart playFindLantern playLanternAgain playPassing endLoop playNotice playRecheck playRelocalising playPickUpKey playKey playPassMirror playMirrorDoor playRetryLock playLeave playCircle0 playCircle1 playDifferentPillar playCircle3 playFourTurns playFiveDoors playFindBeacon playReturnHome endBent wander mirrorHands mirrorHandsAgain"

if [ "$#" -lt 3 ]; then
  sed -n '2,13p' "$0" >&2
  exit 2
fi

ROOT=$(cd "$(dirname "$0")/.." && pwd)
OUT=$1
SIZE=$2
shift 2
APP="$ROOT/.build/DerivedData/Build/Products/Debug-iphonesimulator/BentRoom.app"
CASES=${SCREENS:-$ALL_CASES}

if [ ! -d "$APP" ]; then
  (cd "$ROOT" && DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer xcodebuild -project BentRoom.xcodeproj \
    -scheme BentRoom -configuration Debug -destination 'generic/platform=iOS Simulator' \
    -derivedDataPath .build/DerivedData build > "$ROOT/.build/screens-build.log" 2>&1)
fi
BUNDLE=$(/usr/libexec/PlistBuddy -c 'Print :CFBundleIdentifier' "$APP/Info.plist")

# Shoots every case on one simulator. Runs in the background, one per simulator.
shoot_device() {
  local udid=$1
  local name
  name=$(xcrun simctl list devices | grep -F "($udid)" | head -1 | sed -E 's/^ *//; s/ \(.*//' | tr ' ' '-')
  xcrun simctl bootstatus "$udid" -b > /dev/null
  xcrun simctl install "$udid" "$APP"
  xcrun simctl ui "$udid" content_size "$SIZE"
  xcrun simctl status_bar "$udid" override --time 9:41
  mkdir -p "$OUT/$name"
  local case
  for case in $CASES; do
    xcrun simctl launch --terminate-running-process "$udid" "$BUNDLE" -screen "$case" ${EXTRA_ARGUMENTS:-} > /dev/null
    sleep "$SETTLE_SECONDS"
    xcrun simctl io "$udid" screenshot --type=png "$OUT/$name/$case.png" > /dev/null 2>&1
  done
  xcrun simctl ui "$udid" content_size large
  xcrun simctl status_bar "$udid" clear
}

pids=""
for udid in "$@"; do
  shoot_device "$udid" &
  pids="$pids $!"
done
status=0
for pid in $pids; do
  wait "$pid" || status=1
done
exit $status
