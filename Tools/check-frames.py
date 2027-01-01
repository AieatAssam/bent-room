#!/usr/bin/env python3
"""Reports one-frame flashes and flat frames in mp4 files.

Usage: Tools/check-frames.py <video.mp4> [more.mp4 ...]
Needs python3 and ffmpeg (ffprobe too). Exits 1 if any file has a flash or a flat frame.
"""
import subprocess
import sys
from fractions import Fraction

# Frames are decoded this small, greyscale. A flash covers the whole picture, so detail is not needed,
# and a small frame keeps a 30 second video to a few seconds of work.
WIDTH = 96
HEIGHT = 160

# A flash is a frame that differs from both neighbours while the neighbours agree. The score is the
# smaller of the two differences minus the difference between the neighbours, in mean grey levels
# (0 to 255). Fast, steady motion scores up to about 12 (the bent run, turning at 12.4 s). A single
# frame borrowed from elsewhere in a video scores about 39. Our choice: 25, between the two.
FLASH_SCORE = 25

# A frame is flat when its brightest and darkest pixels differ by no more than this. Two levels lets
# through the rounding the video encoder adds to a solid colour.
FLAT_SPREAD = 2


def decode(path):
    """Returns the frames as greyscale byte strings, and the frame rate."""
    rate = subprocess.run(["ffprobe", "-v", "error", "-select_streams", "v:0", "-show_entries",
                           "stream=r_frame_rate", "-of", "csv=p=0", path],
                          capture_output=True, text=True, check=True).stdout.strip()
    data = subprocess.run(["ffmpeg", "-v", "error", "-i", path, "-vf",
                           f"scale={WIDTH}:{HEIGHT}:flags=area,format=gray",
                           "-f", "rawvideo", "-"], capture_output=True, check=True).stdout
    size = WIDTH * HEIGHT
    return [data[i:i + size] for i in range(0, len(data), size)], Fraction(rate)


def mean_difference(a, b):
    return sum(abs(x - y) for x, y in zip(a, b)) / len(a)


def flash_score(before, frame, after):
    """How much one frame stands out from both neighbours, which agree with each other."""
    return min(mean_difference(before, frame), mean_difference(frame, after)) \
        - mean_difference(before, after)


def is_flat(frame):
    return max(frame) - min(frame) <= FLAT_SPREAD


def check(path):
    frames, rate = decode(path)
    seconds = lambda index: float(index / rate)
    worst, worst_index = 0.0, None
    for i in range(1, len(frames) - 1):
        score = flash_score(frames[i - 1], frames[i], frames[i + 1])
        if worst_index is None or score > worst:
            worst, worst_index = score, i
    flat = [seconds(i) for i, frame in enumerate(frames) if is_flat(frame)]
    flashed = worst_index is not None and worst >= FLASH_SCORE
    ok = not flashed and not flat
    when = f"at {seconds(worst_index):.3f} s" if worst_index is not None else ""
    line = f"{path}: {len(frames)} frames, largest flash score {worst:.1f} {when}, flat frames {len(flat)}"
    if flat:
        line += " (" + ", ".join(f"{t:.3f} s" for t in flat[:5]) + (", ..." if len(flat) > 5 else "") + ")"
    print(f"{line}, {'OK' if ok else 'FLASH'}")
    return ok


def main(paths):
    if not paths:
        sys.exit(__doc__.strip())
    results = [check(path) for path in paths]
    sys.exit(0 if all(results) else 1)


if __name__ == "__main__":
    main(sys.argv[1:])
