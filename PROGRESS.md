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
- `SceneBuilderTests.testFogHidesTheDepthCutOff`: with the brief's depth limit of 4, the nearest place
  where drawing stops was measured at 2.41 rooms from the eye (4,000 seeded views), so fog is solid
  by 2.3 rooms. Fog is measured in plan view. This makes rooms beyond the second one faint; raising
  the depth limit to 5 would move the cut-off to 3.06 rooms. Left at 4 as the brief says.
- `ReferenceCasterTests` (8 tests): the CPU ray caster walks rays room by room and never uses wedges.
  It shows only the room a ray really walks into when two rooms share the same place.
- Reference frames of the scripted runs (`swift run -c release bentframes walk bent 10 300 533 out.ppm`)
  were looked at by eye on Linux: the player's figure is seen from behind through the door in level 1,
  signs and hanging objects read clearly, the beacon is visible in level 3. These are CPU reference
  frames, not the Metal renderer.

### Phase 3: AR and safety (in progress)

- `SafetyMonitorTests` (18 tests) trigger each of these section 7 rules with synthetic poses:
  boundary fade, outside the area, peek, railing at boundary doorways, walls and pillars aren't
  real, shut doors, tracking loss, position jumps never counting as crossings, and pace.
- `BoundarySampleTests`: a sample exactly on a doorway line still counts as a crossing. This was a
  real bug found by the scripted player.
- `SetupFlowTests`, `SpaceFitterTests`, `LevelFittingTests`: corner then edge walk, grid confirmation
  before play, minimum clear space of 2 x 2 m and 2.7 x 2.7 m, and offering the levels that fit.

### Phase 4: Levels (in progress)

- `ScriptedRunTests`: a scripted player finishes each level through the safety monitor with no pause
  or notice: Loop in 2.0 s and 1 door, Flip in 5.8 s and 1 door, Bent in 14.5 s and 11 doors.
- `FlipLevelTests`: the key fits only where the room is mirrored relative to where it was picked up.
- `BentLevelTests`: chalk counts 1 to 5, four turns do not bring you home and five do, the thread
  rewinds, and the compass points along a shortest route.
- `MirrorHands` drops back to the normal view once the player moves more than 0.3 m.

## Assumed

- Level 2 mirrors north and south when crossing an east or west door (the Klein bottle gluing). The brief says "mirrors" without naming the axis.

- Rooms are 2.8 m tall and the large object hangs from the ceiling, no lower than 1.95 m. Rooms are
  only 0.9 to 1.5 m wide with a door in every wall, so anything large on the floor would stand where
  the player walks.
- Level 3's beacon is the room three doors from home that takes the fewest doors to walk to.
- Walking speed for the "Slow down" rule is averaged over 0.5 s. The brief gives the limit but not the window.

## Needs a real phone

Nothing has run on a phone yet. Tracking, comfort and frame rate are untested.
