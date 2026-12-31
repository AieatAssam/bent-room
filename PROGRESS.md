# Progress

What is proven, what is assumed, and what still needs a real phone. Updated at every gate.

## Proven

### Phase 1: World (gate passed)

`swift test` runs 23 tests in `BentRoomTests/WorldTests` with no failures (Swift 6.2.3, Linux x86_64).
Every value in section 4 of the brief is asserted exactly as written:

| Brief, section 4 | Test |
|---|---|
| New rooms at distance 0 to 4 are 1, 4, 12, 28, 64 | `testNewRoomsAtDistancesZeroToFourAre1_4_12_28_64`, `testWalkableRoomCountIs109` |
| Any door, then straight back | `testConsistencyLawForEveryWalkableRoomAndOpenEdge`, `testAnyDoorThenStraightBackRestoresStateFromManyStates` |
| E, N, W, S round a pillar | `testWalkingEastNorthWestSouthRoundAPillarEndsNextDoorInSameCell` |
| E, N, W, S, E | `testWalkingEastNorthWestSouthEastReturnsToStartRoomTurnedAQuarterTurn` |
| Repeat E, N, W, S: restored after 20 doors | `testRepeatingTheLoopRestoresRoomAndPoseAfterFiveLoopsOnly` |
| 5 rooms reachable on a 2x2 grid | `testBentRoomsReachableOnTwoByTwoGridFromAnyCellIsFive` |
| Fewest doors from the centre cell at most 1, 5, 8, 11 | `testFewestDoorsFromCentreReachAllRoomsWithinBounds` |
| Levels 1 and 2: appearance depends only on the cell; one column mirrored; E, N, W, S changes nothing | `LoopAndFlipTests` |

### Phase 2: Renderer (in progress)

- Wedge traversal against brute-force ray walking, level 3, depth 6: 60,000 rays, 0 mismatches
  (`VisibilityTests`). The largest view had 55 room instances; the brief's bound is 103.
  The harness was checked by breaking the mirrored jamb order, which produced 29,278 mismatches.
- The same check passes for levels 1 and 2 (10,000 rays each, depth 4), which covers mirrored rooms.
- A shut door hides everything behind it.
- Depth limit raised from the brief's 4 to 5 after simulator recordings showed rooms washing out.
  The cut-off was measured at 2.41 rooms from the eye (limit 4) and 3.06 rooms (limit 5), over 4,000
  seeded views (`SceneBuilderTests.testFogHidesTheDepthCutOff`). Fog now runs from 2.0 to 2.9 rooms,
  in plan view.
- `ReferenceCasterTests` (8 tests): the CPU ray caster walks rays room by room and never uses wedges.
  It shows only the room a ray really walks into when two rooms share the same place.
- Reference frames of the scripted runs (`swift run -c release bentframes walk bent 10 300 533 out.ppm`)
  were looked at by eye on Linux: the player's figure is seen from behind through the door in level 1,
  signs and hanging objects read clearly, the beacon is visible in level 3. These are CPU reference
  frames, not the Metal renderer.

- `MetalRendererTests` and `MetalRendererCrossingTests` (16 tests, macOS, Apple GPU, optimised build)
  render the same `FrameScene` with Metal and with the reference caster and compare the pictures.
  Limits: mean difference 0.1 of 255 per channel, and 0.1% of pixels more than 8 of 255 apart.
  - Ten views across the three levels at 256x256: at most 0.018 mean and 0.020% of pixels.
  - Broken on purpose, the comparison fails: 1.2 mean and 7.5% of pixels without wedge clipping,
    14.3 mean and 35% with the mirrored flags inverted.
  - Doorway crossings in all three levels, both ways, looking through, along and back: Metal's picture
    changes by the same amount as the reference's when the eye moves 1 mm across the plane (within
    0.02 mean and 0.03% of pixels), so there is no flash or gap. Not applying the crossing gives 16.2
    mean and 63% of pixels.
  - Eyes nearer to a doorway plane than 0.1 mm are not compared: that is the caster's own allowance at
    room boundaries. At exactly 0.1 mm it drew one row of pixels wrongly in one view, and Metal did not.
- The app target builds for the iOS Simulator in Debug and Release (Xcode 27.3). It shows only a title so far.

### Phase 3: AR and safety (in progress)

- `SafetyMonitorTests` (18 tests) trigger each of these section 7 rules with synthetic poses:
  boundary fade, outside the area, peek, railing at boundary doorways, walls and pillars aren't
  real, shut doors, tracking loss, position jumps never counting as crossings, and pace.
- `BoundarySampleTests`: a sample exactly on a doorway line still counts as a crossing. This was a
  real bug found by the scripted player.
- `SetupFlowTests`, `SpaceFitterTests`, `LevelFittingTests`: corner then edge walk, grid confirmation
  before play, minimum clear space of 2 x 2 m and 2.7 x 2.7 m, and offering the levels that fit.

- `BentRoomTests/ARTests/Pose` (10 tests): the scripted pose source delivers every pose once and in
  order, ARKit's sensor axes turn into an upright portrait camera, and a scripted walk goes through the
  safety monitor. `ARSessionDriver` compiles for iOS and has never run against a camera.

### Phase 4: Levels (in progress)

- `ScriptedRunTests`: a scripted player finishes each level through the safety monitor with no pause
  or notice: Loop in 2.1 s and 1 door, Flip in 6.2 s and 1 door, Bent in 14.5 s and 11 doors.
- `FlipLevelTests`: the key fits only where the room is mirrored relative to where it was picked up.
- `BentLevelTests`: chalk counts 1 to 5, four turns do not bring you home and five do, the thread
  rewinds, and the compass points along a shortest route.
- `MirrorHands` drops back to the normal view once the player moves more than 0.3 m.

## Assumed

- Level 2 mirrors north and south when crossing an east or west door (the Klein bottle gluing). The brief says "mirrors" without naming the axis.
- The depth limit is 5 doorways, not the brief's 4 (owner asked to confirm).

- Rooms are 2.8 m tall and the large object hangs from the ceiling, no lower than 1.80 m. Rooms are
  only 0.9 to 1.5 m wide with a door in every wall, so anything large on the floor would stand where
  the player walks.
- Level 3's beacon is the room three doors from home that takes the fewest doors to walk to.
- Walking speed for the "Slow down" rule is averaged over 0.5 s. The brief gives the limit but not the window.

## Needs a real phone

Nothing has run on a phone yet. Tracking, comfort and frame rate are untested.
- Frame rate with the view depth at 5 doorways (the brief says 4): more room instances are drawn per frame.
