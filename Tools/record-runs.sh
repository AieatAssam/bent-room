#!/bin/sh
# Records the scripted player finishing each level in the simulator, as Media/runs/<level>.mp4.
# Usage: Tools/record-runs.sh <simulator UDID> [output folder]
# Needs Xcode, ffmpeg, python3, and a booted simulator that nothing else is using.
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

# Each walk's length in seconds, measured from PlayEngineTests' scripted run. The end card shows at the
# walk's last move, 2.5 s before the walk ends (ScriptedWalk.holdAtEnd), so a clip that runs 0.5 s past
# the walk ends 3 s after the end card appears.
for run in loop:6.04 flip:12.79 bent:23.16; do
    level=${run%:*}
    walk=${run#*:}
    xcrun simctl terminate "$device" "$bundle" 2>/dev/null || true
    xcrun simctl io "$device" recordVideo --codec h264 --force "$raw/$level.mov" > "$raw/$level.log" 2>&1 &
    recorder=$!
    started=0
    for _ in $(seq 1 100); do
        if grep -q "Recording started" "$raw/$level.log" 2>/dev/null; then
            started=1
            break
        fi
        sleep 0.1
    done
    if [ "$started" -eq 0 ]; then
        echo "record-runs: the recorder did not start for $level" >&2
        exit 1
    fi
    xcrun simctl launch "$device" "$bundle" -scriptedWalk "$level" > /dev/null
    # The walk, plus a margin for the launch to draw and the recorder to stop.
    sleep "$(python3 -c "print($walk + 4)")"
    # An interrupt makes simctl finish the file. Any other signal leaves it unreadable.
    kill -INT "$recorder"
    wait "$recorder" || true
    # The first drawn frame: the launch screen is bright, and the app fades in over it, so the cut is the
    # first frame after the bright launch screen that is darker than the paper. Times come from the file
    # itself, so a slow launch moves the cut with it.
    start=$(python3 -c '
import subprocess, sys
text = subprocess.run(["ffmpeg", "-v", "error", "-i", sys.argv[1], "-vf",
    "crop=iw*0.6:ih*0.6:iw*0.2:ih*0.2,signalstats,metadata=print:key=lavfi.signalstats.YAVG:file=-",
    "-an", "-f", "null", "-"], capture_output=True, text=True).stdout
frames, time = [], None
for line in text.splitlines():
    if line.startswith("frame:"):
        time = float(line.split("pts_time:")[1])
    elif line.startswith("lavfi.signalstats.YAVG=") and time is not None:
        frames.append((time, float(line.split("=")[1])))
bright = next((i for i, (_, y) in enumerate(frames) if y >= 225), None)
if bright is None:
    sys.exit("no launch screen in the recording")
dark = next((t for t, y in frames[bright:] if y < 200), None)
if dark is None:
    sys.exit("the app never drew")
print(f"{dark:.3f}")
' "$raw/$level.mov")
    length=$(python3 -c "print(f'{$walk + 0.5:.3f}')")
    available=$(ffprobe -v error -show_entries format=duration -of csv=p=0 "$raw/$level.mov")
    python3 -c "import sys; sys.exit(0 if $available >= $start + $length else 1)" || {
        echo "record-runs: $level ended before its walk did" >&2
        exit 1
    }
    ffmpeg -v error -y -ss "$start" -i "$raw/$level.mov" -t "$length" -vf "scale=540:-2,fps=30" \
        -c:v libx264 -crf 26 -pix_fmt yuv420p -movflags +faststart -an "$out/$level.mp4"
done
xcrun simctl status_bar "$device" clear
rm -r "$raw"
