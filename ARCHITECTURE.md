# Architecture

Everything that does not need a phone is plain Swift in package targets, so it builds
and tests with `swift test` on macOS and Linux. Files that need Metal, ARKit, AVFoundation
or SwiftUI are wrapped in `#if canImport(...)` and are thin shells over the tested logic.

| Target | Folder | Holds |
|---|---|---|
| BentWorld | BentRoom/World | Room graphs, D4 symmetries, player state, room dimensions. No ARKit or Metal. |
| BentRender | BentRoom/Render | Plan-view visibility, room geometry, scene building, reference ray caster, Metal renderer. |
| BentAR | BentRoom/AR | Play area, setup flow, safety monitor, ARKit session. |
| BentLevels | BentRoom/Levels | Loop, Flip, Bent, Mirror Hands as state machines, and the scripted player. |
| BentAudio | BentRoom/Audio | Procedural sound. |
| BentUI | BentRoom/UI | SwiftUI screens. |

Outside the package targets: `App/` is the app's entry point, built by `BentRoom.xcodeproj`;
`Tools/bentframes` draws frames with the reference caster and `Tools/record-runs.sh` records
the scripted runs; `Media/runs/` holds those recordings. `Tools/screens.sh` photographs every screen on any
simulator, and `Media/screens/` holds six of them. `Tools/make-icon.swift` draws the app icon. The reference caster and the scripted
player live in the library targets, not in `Tools/` as the brief's section 10 lays out, because
the tests and the app's scripted mode both use them.

## Coordinates

- Plan view (`Vec2`, Double): x east, y north, metres. Each room has its own plan
  coordinates with the origin at its centre.
- 3D (`SIMD3<Float>`): plan `(x, y)` at height `h` is `(x, h, -y)`. y is up, the floor is
  at 0. This is right-handed, like ARKit. A mirrored room has a model matrix with
  negative determinant.
- A `Placement` puts a room in the plan coordinates of the room the player stands in.
  The renderer works in that frame; the camera is converted into it once per frame.

## Drawing a frame

1. `Visibility.visibleRooms` walks doorways from the eye and returns room instances,
   each with a wedge of directions (brief, section 5).
2. `SceneBuilder` turns instances into a `FrameScene`: a list of `DrawItem`s (mesh key,
   model matrix, optional wedge clip, mirrored flag, palette) plus camera and fog.
3. Two renderers consume the same `FrameScene` and the same meshes:
   - `MetalRenderer` (GPU, `[[clip_distance]]` for the wedge planes, flipped culling
     for mirrored items).
   - `ReferenceCaster` (CPU, slow): walks each pixel's ray room by room through doorway
     openings and intersects triangles. It never uses wedges, so it checks them.
   Frames from both are compared in tests on macOS, at one sample a pixel. The app draws with four.

## Geometry and shading

Rooms are built from "card pieces": boxes, optionally turned about the vertical axis.
A mesh vertex carries a position, a baked light value and a material index. The baked
light (one strong light per room through the skylight, plus soft ambient shadow) is
computed on the CPU when the mesh is built, by casting rays against the boxes. The
final colour is `palette[material] * light`, then fog by distance from the eye. There
are no textures and no per-pixel lighting, so both renderers agree.

Room structure meshes are shared between rooms that have the same large object.
A room's look (palette, object, sign) is derived from its ID and never changes.
