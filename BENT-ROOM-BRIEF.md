# Bent Room: Claude Code brief

An iPhone app you play by walking. The phone is a window into rooms joined in ways real rooms can't be. Three levels: a room that loops, a door that mirrors you, and a hyperbolic house where four right turns don't bring you home.

Free. No ads, purchases, accounts, analytics or network calls.

## 1. How to work

- **Orchestrator:** Fable plans, splits work, reviews and integrates. It writes little code itself.
- **Haiku:** default for all implementation, tests and assets, run as subagents.
- **Opus:** only when Haiku has failed the same task twice, or for the renderer if it stalls.
- Work through phases 1 to 4 without stopping for confirmation. Commit at each passing gate. Stop at the device gate in section 9.
- Prove every claim with a test, a rendered frame or a measurement. "Should work" is not done.
- Never report device behaviour (tracking, comfort, frame rate) as tested unless it ran on a phone.
- Slop check at each gate: no placeholder copy, dead code, stock gradients, unexplained constants or features not in this brief.

## 2. Stack

Swift 6, SwiftUI, ARKit, Metal. iOS 17+, iPhone, portrait. No LiDAR needed. No third-party dependencies. New GitHub repo, with CI building and testing on a macOS runner.

Use a custom Metal renderer. The visibility method in section 5 needs per-instance clipping.

## 3. The world

The physical play area is a grid of square cells. The virtual world is a graph of square rooms, each the same size as a physical cell. Walking stays 1:1; only the connections are strange.

```
neighbour(room, edge) -> (room', quarterTurns, mirrored)
state = (room, orientation, mirrored, physicalCell)
```

Edges are E, N, W, S. When the player crosses a doorway, update the state. Every room keeps its own flat coordinates, so no hyperbolic maths runs per frame.

| Level | Grid | Cell | Joined as |
|---|---|---|---|
| 1. Loop | 2x2 | 1.0 to 1.5 m | One room, each side joined to the opposite side (torus) |
| 2. Flip | 2x2 | 1.0 to 1.5 m | Same, but the E/W join also mirrors (Klein bottle) |
| 3. Bent | 3x3 | 0.9 to 1.5 m | Five rooms round every pillar ({4,5} tiling) |

**Level 3 must use 3x3.** On a 2x2 grid the player can only circle one pillar and reaches 5 rooms, ever. On 3x3 every room is reachable.

**Building level 3.** Generate the graph once at launch, in double precision, with 3x3 Lorentz matrices. Neighbour step for edge k: `R(k*90°) * T(d) * R(-k*90°)`, where `d = 2 * acosh(cos(π/5) / sin(π/4))`, about 1.0613. Two rooms are the same if their centres match to 0.001. The relative rotation gives `quarterTurns`. Build to distance 8. Doors are shut beyond distance 4, leaving 109 rooms to walk.

Describe it honestly: rooms are flat and the curvature is concentrated at the pillars. It is a hyperbolic tiling, not smooth hyperbolic space.

## 4. Required tests

These level 3 values come from a working simulation. Match them exactly.

| Test | Expected |
|---|---|
| New rooms at distance 0, 1, 2, 3, 4 | 1, 4, 12, 28, 64 |
| Any door, then straight back | Original room and orientation |
| Walk E, N, W, S round a pillar | Back in the same physical cell, but in a room next door to the start |
| Walk E, N, W, S, E | The starting room, turned a quarter turn |
| Repeat E, N, W, S | Room and orientation both first restored after 20 doors |
| Rooms reachable on a 2x2 grid | 5 |
| Fewest doors to any room at distance 1, 2, 3, 4, starting in the centre cell | At most 1, 5, 8, 11 |

For levels 1 and 2, a room's appearance depends only on its physical cell, never on the route taken. In level 2, one grid column is normal and the other mirrored. Walking E, N, W, S changes nothing in either level.

## 5. Rendering

In level 3, different rooms occupy the same physical space, in almost every view. Drawing rooms naively will show them through each other.

Work in plan view. Every doorway is a vertical opening, so what is visible through it is an angular wedge from the eye.

```
draw(room, wedge, depth):
    emit instance(room transform, wedge)
    if depth == limit: return
    for each doorway except the one we came through:
        w = intersect(wedge, angles to the doorway's two jambs)
        if w not empty: draw(neighbour, w, depth + 1)
```

- Clip each instance to its wedge with two vertical clip planes through the eye (`[[clip_distance]]`). Doorways need no stencil passes.
- The current room's wedge is the full circle, so it needs no clip planes.
- Depth limit 4, with fog hiding the cut-off.
- Mirrored rooms use a transform with negative determinant. Flip face culling for them.
- Switch rooms when the **camera position** crosses the doorway plane, not the phone body. Near plane 1 cm.

I checked this against brute-force ray walking in level 3: 60,000 rays at depth 6, no mismatches, at most 103 room instances per view. Repeat that check as a unit test, then compare rendered frames with a slow reference ray caster.

Doorways are 0.7 of the cell width, centred. Pillars stand at every grid corner and hide the point where curvature lives.

## 6. Levels

**1. Loop.** Put down a lantern. Walk away from it in a straight line until you find it. Look through a door and you see yourself from behind: draw a simple figure at the player's live position in every copy of the room except their own.

**2. Flip.** Pick up a key that is the mirror image of the lock. It cannot fit, however you turn it. Walk through the mirroring door and the room is reversed, signs and all, but the key in your hand is not. Now it fits. The figure ahead of you holds its phone in the other hand.

Bonus, **Mirror Hands**: the live camera feed, flipped. Stand still and try to write your name. Flipping the camera also reverses apparent motion, so this mode is stationary only. If the player walks, restore the normal view.

**3. Bent.** First, circle one pillar. Chalk marks count the doors: four turns and home isn't there, five and it is. Then find a beacon three rooms away and get back. A thread marks the route walked; a compass that points along the shortest way home is the hint.

No timers, lives or scores. Finishing level 3 unlocks free wandering in all three.

## 7. Safety and tracking

The player is walking while looking at a virtual room. This section outranks everything else.

- **Setup:** stand at one corner, then walk the edge of the clear space. Show the grid on the live camera view before starting. Ask the player to confirm there are no steps, furniture, pets or children in it.
- **Boundary:** within 40 cm of the edge, fade to the live camera. Outside it, live camera only.
- **Peek:** touch and hold anywhere to see the real room.
- **Boundary doorways:** openings that lead outside the play area show a waist-high railing. You can see through but not go through.
- **Walls aren't real:** if the player passes through a wall or pillar, fade out and show the way back. Do not change rooms. Continue once they return to the cell they left.
- **Tracking:** if ARKit reports limited tracking, or position jumps more than 30 cm in a frame, show the live camera and pause. Never let a jump count as a doorway crossing.
- **Pace:** faster than 1.2 m/s, show the live camera and "Slow down".
- First-run note: stop if you feel dizzy. Do not play near stairs, roads or water.

Minimum clear space is 2 x 2 m for levels 1 and 2, and 2.7 x 2.7 m for level 3. If the space is too small, say so and offer the levels that fit.

## 8. Look and sound

Rooms should feel like a built paper model: thick card walls, crisp cut edges, soft baked shadows, one strong light per room. All geometry is procedural.

- Each room needs an obvious identity: a wall colour, one large object and a sign. Players must recognise a room they have seen before.
- Signs and objects must be asymmetric, or level 2 has no effect.
- In level 3, derive a room's look from its ID so it never changes between visits.
- Colour is never the only cue. Pair it with shape.
- Sound: footsteps, a door tone that shifts with each crossing, a low note at each pillar. Playable on mute.
- Words on screen: as few as possible, plain English.

## 9. Phases and gates

1. **World.** Graphs, state machine, all section 4 tests.
   *Gate:* every test passes.
2. **Renderer.** Wedge traversal, clipping, mirrored rooms. Add a simulator walk mode driven by a scripted camera path.
   *Gate:* visibility test has no mismatches; rendered frames match the reference; no flash or gap when crossing a doorway in either direction.
3. **AR and safety.** Setup, play area, everything in section 7. Drive it with recorded or synthetic poses.
   *Gate:* each section 7 rule has a test that triggers it.
4. **Levels.** All three plus Mirror Hands, art, sound, first run.
   *Gate:* a scripted player finishes each level in the simulator. Save a video of each run.

**Device gate: stop here.** Hand over an installable build and this checklist for me:

- [ ] Crossing a doorway feels seamless
- [ ] Drift after 10 minutes of walking is under 15 cm
- [ ] 60 fps, and the phone is not uncomfortably hot after 10 minutes
- [ ] Boundary fade appears early enough to stop
- [ ] No nausea after 10 minutes
- [ ] Someone who hasn't seen it finishes level 1 without help

5. **Release.** Fix what the checklist finds, then icon, privacy manifest, store page. Check the name "Bent Room" is free.

## 10. Structure

```
BentRoom/
  World/      graphs, state machine (no ARKit or Metal imports)
  Render/     wedge traversal, shaders, room geometry
  AR/         session, play area, safety
  Levels/     Loop, Flip, Bent, MirrorHands
  Audio/
  UI/
BentRoomTests/
Tools/        reference ray caster, scripted walker
```

## Kick-off prompt

> Read BENT-ROOM-BRIEF.md in full. You are the orchestrator described in section 1. Create the repo, then work through phases 1 to 4, delegating to subagents and passing each gate before moving on. Do not stop for confirmation until the device gate. If a test in section 4 disagrees with your code, assume your code is wrong. Keep PROGRESS.md current with what is proven, what is assumed, and what needs a real phone.
