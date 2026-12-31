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

### Phase 2: Renderer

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
- The app builds for the iOS Simulator and, unsigned, for iPhone (Xcode 27.3, Release, no warnings).
- Every frame of the recorded runs was compared with the one before and after it. That check found a
  one-frame blank in Bent, where a sample landed exactly on a doorway line. See "Recorded runs" below.

### Phase 3: AR and safety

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
- `PlayEngineTests`, `PlayModelTests` and `AppModelTests` check what the player sees when a rule fires:
  - Touching the screen shows the real room, also for a finger held through "Next level".
  - The rooms are hidden when tracking is lost, for 1 s after it returns, and when no pose has arrived
    for 0.25 s.
  - An arrow points the way back after a wall or outside the area.
- `SetupGuideTests`: a jump in position during the walk, on the grid question or on the "too small" card
  starts the measuring again.
- One-off check, not in the suite: the real play screen in a Mac window, with mouse events. Holding an empty
  area, the end card's text, its paper or the space around it hid the rooms, and letting go brought them
  back. Only the buttons kept their touches. No finger has touched it on a phone or in the simulator.
- One-off check, not in the suite: a random walk of 216,000 frames over the three levels, with tracking
  loss, jumps, running, touches and taps. No frame showed more of the rooms than the rules allow, and no
  room changed on a frame that could not be trusted.

### Phase 4: Levels, screens and sound

- `ScriptedRunTests`: a scripted player finishes each level through the safety monitor with no pause
  or notice: Loop in 2.1 s and 1 door, Flip in 6.2 s and 1 door, Bent in 14.5 s and 11 doors.
- `FlipLevelTests`: the key fits only where the room is mirrored relative to where it was picked up.
- `BentLevelTests`: chalk counts 1 to 5, four turns do not bring you home and five do, the thread
  rewinds, and the compass points along a shortest route.
- `MirrorHands` drops back to the normal view once the player moves more than 0.3 m.
- Sound: 16 tests check the tones, their levels and that a missing audio device never disturbs play.
  Nobody has listened to the sounds in play.
- `UITests` run each level through the same code the app uses, from setup to the end card, and check that
  progress is saved.
- Building a level's rooms took 10 ms (Loop, Flip) and 17 ms (Bent) in the simulator on a Mac.

#### Recorded runs

`Tools/record-runs.sh` records the scripted player in the iOS Simulator (iPhone 17e, Release build, Metal).
H.264, 540 pixels wide, no sound:

| Video | Length | Size | What it shows |
|---|---|---|---|
| `Media/runs/loop.mp4` | 6.5 s | 0.17 MB | The lantern is put down and met again by walking straight on. The player's own figure stands ahead. |
| `Media/runs/flip.mp4` | 13.6 s | 0.72 MB | The key is refused, the room is mirrored by a door, and the key fits. The figure's phone changes hands. |
| `Media/runs/bent.mp4` | 23.6 s | 1.62 MB | Four doors and not home, five and home, then the beacon and the way back by the hint arrow. |

- Each run ends on its end card. No frame of the videos is a flash: none differs much from two neighbours
  that agree. The videos have 30 frames a second and the app draws 60, so the proof for doorways is the
  Metal test, not the videos. The first Bent recording had one: the view went blank for one frame when a sample landed
  exactly on a doorway line. `Visibility.eyeMargin` fixes it, and `MetalRendererCrossingTests` now draws
  with the eye exactly on the line (without the fix, 95 of 255 mean difference against a limit of 0.42).
- Signs on the floor, wall colours and the beacon are easy to tell apart. Less good: hanging objects and
  signs above doors are mostly out of the picture with the phone tipped 20 degrees down. In Flip the
  player stands so close to the key and the lock that a pillar fills the picture.
- The view turns grey near the edge of the play area. That is the boundary fade, working.

#### Reviews

A reviewer who had not seen the code judged every screen from pictures, and two reviewers tried to break
the code. Most findings were fixed. Two were left on purpose, and the rest are open.

Left on purpose:
- The dark bars across some openings were read as "do not pass". That is what they mean: they are the
  railings on the sides that leave the play area.
- The player's own figure fills much of Loop. The brief asks for the figure, so its menu line now says
  "The figure ahead is you". Judge it on the phone.

Open:
- "Walk round one pillar" does not say which pillar or which way. Any pillar inside the space works, in
  either direction, but a newcomer may not see that. The count of doors is the only guide.
- "Pick up key" and "Try key" also appear when the key or the lock is close but out of the picture.
- Bent's menu line speaks of "four right turns", and the message in the level of "four doors".
- After the key is refused, the advice goes after a few seconds and the task still says "Try it in the
  green lock".
- No test would notice if no sound were ever scheduled, if the hint arrow on the screen pointed the wrong
  way (only its angle is tested), or if the held key's picture ignored the screen's scale.

## Assumed

- Level 2 mirrors north and south when crossing an east or west door (the Klein bottle gluing). The brief says "mirrors" without naming the axis.
- The depth limit is 5 doorways, not the brief's 4 (owner asked to confirm).

- Rooms are 2.8 m tall and the large object hangs from the ceiling, no lower than 1.80 m. Rooms are
  only 0.9 to 1.5 m wide with a door in every wall, so anything large on the floor would stand where
  the player walks.
- Level 3's beacon is the room three doors from home that takes the fewest doors to walk to.
- Walking speed for the "Slow down" rule is averaged over 0.5 s. The brief gives the limit but not the window.
- **Floor height.** Until ARKit finds the floor, it is taken to be 1.4 m below the phone at the moment the
  player taps "I'm at a corner". A plane found before "It's clear" replaces the guess. After that the floor
  does not move.
- After lost tracking, the notice stays and the rooms stay hidden for 1 s. After a jump of 30 cm or more
  play then goes on in the same place, as the brief says, so the play area may be off by that much.

## Needs a real phone

Nothing has run on a phone. The simulator has no camera and no tracking: a grey picture stands for the
camera there, with a 60 degree vertical field of view. A phone uses ARKit's own projection.

The brief's checklist:

- [ ] Crossing a doorway feels seamless
- [ ] Drift after 10 minutes of walking is under 15 cm
- [ ] 60 fps, and the phone is not uncomfortably hot after 10 minutes. The view is 5 doorways deep, not 4,
      so more is drawn.
- [ ] Boundary fade appears early enough to stop
- [ ] No nausea after 10 minutes
- [ ] Someone who hasn't seen it finishes level 1 without help

Also never tested, in the order to look at them:

- [ ] The camera picture is upright and fills the screen, and the rooms move with it
- [ ] The grid lies on the real floor and matches the space you walked. If it floats or sinks, the floor
      height above is wrong
- [ ] Touch and hold shows the real room at once, also on the end card
- [ ] Mirror Hands flips left and right, not up and down
- [ ] Is your own figure through the door too dominant?
- [ ] Are the hanging objects and signs above doors seen at all, with the phone held naturally? In the
      recordings they are mostly above the picture
- [ ] Sounds are clear on the phone's speaker, and play goes on in silent mode
- [ ] A phone call or switching apps in mid-game returns safely
- [ ] VoiceOver reads the buttons
