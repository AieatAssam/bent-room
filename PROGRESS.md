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

### Phase 3: AR and safety (in progress)

- `SafetyMonitorTests` (18 tests) trigger each of these section 7 rules with synthetic poses:
  boundary fade, outside the area, peek, railing at boundary doorways, walls and pillars aren't
  real, shut doors, tracking loss, position jumps never counting as crossings, and pace.

## Assumed

- Level 2 mirrors north and south when crossing an east or west door (the Klein bottle gluing). The brief says "mirrors" without naming the axis.

- Walking speed for the "Slow down" rule is averaged over 0.5 s. The brief gives the limit but not the window.

## Needs a real phone

Nothing has run on a phone yet. Tracking, comfort and frame rate are untested.
