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

## Assumed

- Level 2 mirrors north and south when crossing an east or west door (the Klein bottle gluing). The brief says "mirrors" without naming the axis.

## Needs a real phone

Nothing has run on a phone yet. Tracking, comfort and frame rate are untested.
