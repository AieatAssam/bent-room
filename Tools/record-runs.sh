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

# Longer than the longest walk (about 24 s) and a slow launch. The end is cut off below.
recording_seconds=32
# How long the end card stays in the clip.
end_card_seconds=3

for level in loop flip bent; do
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
    sleep "$recording_seconds"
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
    # The walk is over when the picture stops changing for good.
    stopped=$(ffmpeg -i "$raw/$level.mov" -vf "freezedetect=noise=0.001:duration=$end_card_seconds" -an -f null - 2>&1 |
        sed -n 's/.*freeze_start: //p' | tail -1)
    [ -n "$stopped" ] || { echo "record-runs: $level was still moving when the recording ended" >&2; exit 1; }
    length=$(python3 -c "print(f'{$stopped + $end_card_seconds - $start:.3f}')")
    ffmpeg -v error -y -ss "$start" -i "$raw/$level.mov" -t "$length" -vf "scale=540:-2,fps=30" \
        -c:v libx264 -crf 26 -pix_fmt yuv420p -movflags +faststart -an "$out/$level.mp4"
done
xcrun simctl status_bar "$device" clear
rm -r "$raw"
python3 "$(dirname "$0")/check-frames.py" "$out/loop.mp4" "$out/flip.mp4" "$out/bent.mp4"
