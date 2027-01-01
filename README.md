# Bent Room

An iPhone and iPad game you play by walking. The phone is a window into rooms that cannot exist:
a house that loops back on itself, one that turns you into your mirror image, and one where
five doors round a pillar bring you home instead of four.

The specification is [BENT-ROOM-BRIEF.md](BENT-ROOM-BRIEF.md). How the code is laid out is in
[ARCHITECTURE.md](ARCHITECTURE.md). What is proven, what is assumed and what still needs a
real phone is in [PROGRESS.md](PROGRESS.md).

## Safety

You walk in the real world while looking at a screen. Place the square only on clear, flat ground,
away from steps, roads and water. No level has yet been played on a device; until PROGRESS.md says
otherwise, treat every safety behaviour as unproven on a device.

## Build and test

The logic is a Swift package and needs no phone:

    swift test -c release -Xswiftc -enable-testing

On Linux the Metal, ARKit and SwiftUI files are compiled out and their tests are skipped.
On a Mac every test runs, including the Metal renderer against the reference ray caster.

To run on an iPhone (iOS 17 or later) open `BentRoom.xcodeproj` in Xcode, choose your own
signing team for the BentRoom target, and run on the phone. Do not commit the team ID.

## Tools

- `swift run -c release bentframes …` draws frames with the reference ray caster, no GPU needed.
- `Tools/record-runs.sh <simulator UDID>` records the scripted player finishing each level
  into `Media/runs/`.
- `Tools/check-frames.py <video.mp4>...` reports one-frame flashes and flat frames; `record-runs.sh` runs it on what it records.

## Licence

Apache 2.0. See [LICENSE](LICENSE).
