#!/bin/sh
# Records the scripted player finishing each level in the simulator, as Media/runs/<level>.mp4.
# Usage: Tools/record-runs.sh <simulator UDID> [output folder]
# Needs Xcode, ffmpeg, and a booted simulator that nothing else is using.
set -eu
device=$1
out=${2:-Media/runs}
export DEVELOPER_DIR="${DEVELOPER_DIR:-/Applications/Xcode.app/Contents/Developer}"
bundle=net.aieat.bentroom
raw=.build/recordings
mkdir -p "$out" "$raw"

xcodebuild -project BentRoom.xcodeproj -scheme BentRoom -configuration Release -quiet \
    -destination 'generic/platform=iOS Simulator' -derivedDataPath .build/DerivedData build
xcrun simctl install "$device" .build/DerivedData/Build/Products/Release-iphonesimulator/BentRoom.app
xcrun simctl status_bar "$device" override --time 9:41 --batteryState charged --batteryLevel 100

# Seconds to record: each walk's length, from ScriptedWalkTests, and three more for launching.
for run in loop:9 flip:16 bent:26; do
    level=${run%:*}
    xcrun simctl terminate "$device" "$bundle" 2>/dev/null || true
    xcrun simctl io "$device" recordVideo --codec h264 --force "$raw/$level.mov" &
    recorder=$!
    sleep 1
    xcrun simctl launch "$device" "$bundle" -scriptedWalk "$level"
    sleep "${run#*:}"
    # An interrupt makes simctl finish the file. Any other signal leaves it unreadable.
    kill -INT "$recorder"
    wait "$recorder" || true
    ffmpeg -v error -y -i "$raw/$level.mov" -vf "scale=540:-2,fps=30" -c:v libx264 -crf 26 \
        -pix_fmt yuv420p -movflags +faststart -an "$out/$level.mp4"
done
xcrun simctl status_bar "$device" clear
rm -r "$raw"
