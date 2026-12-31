// Renders one frame with the slow reference ray caster and writes it as a PPM image.
//
// Usage: bentframes <loop|flip|bent> <cellX> <cellY> <eyeX> <eyeY> <eyeHeight> <yawDegrees> <pitchDegrees> <width> <height> <out.ppm>
// The eye position is in metres from the centre of the player's cell; yaw 0 looks east, 90 north.
//
// Or: bentframes walk <loop|flip|bent> <seconds> <width> <height> <out.ppm>
// renders what the scripted player sees that many seconds into its run of the level.

import Foundation
import BentWorld
import BentRender
import BentAR
import BentLevels

let arguments = CommandLine.arguments

/// Eye height of the scripted player, in metres: a phone held at chest height.
let scriptedEyeHeight: Float = 1.45

if arguments.count == 7, arguments[1] == "walk" {
    let level: LevelKind = arguments[2] == "loop" ? .loop : arguments[2] == "flip" ? .flip : .bent
    let area = PlayArea(grid: PlayGrid(columns: level.gridSide, rows: level.gridSide), cellSize: level == .bent ? 1.0 : 1.2)
    let script = ScriptedPlayer.script(for: level, area: area)
    let frames = ScriptRunner.run(script, level: level, area: area)
    let seconds = Double(arguments[3]) ?? 0
    let index = min(script.count - 1, script.firstIndex { $0.time >= seconds } ?? script.count - 1)
    let step = script[index]
    let frame = frames[index]
    let session = GameSession(level: level, area: area, mode: .story)
    let local = step.position - area.centre(of: frame.safety.state.cell)
    let yaw = Float(atan2(step.heading.y, step.heading.x))
    let width = Int(arguments[4]) ?? 360
    let height = Int(arguments[5]) ?? 640
    let input = SceneInput(graph: session.graph, state: frame.safety.state, grid: area.grid, layout: area.layout,
                           looks: session.looks, props: frame.props,
                           cameraToScene: .translation(SIMD3(Float(local.x), scriptedEyeHeight, Float(-local.y)))
                               * .rotationY(yaw - .pi / 2),
                           projection: .perspective(verticalFieldOfView: 60 * .pi / 180,
                                                    aspect: Float(width) / Float(height), near: 0.01, far: 30))
    let caster = ReferenceCaster(meshes: StandardMeshes(layout: area.layout), graph: session.graph,
                                 depthLimit: input.depthLimit)
    try caster.render(SceneBuilder.scene(input), width: width, height: height)
        .ppmData().write(to: URL(fileURLWithPath: arguments[6]))
    print("t=\(step.time) objective=\(frame.objective) completed=\(frame.completed) cell=\(frame.safety.state.cell)")
    exit(0)
}
guard arguments.count == 12 else {
    FileHandle.standardError.write(Data("usage: bentframes <loop|flip|bent> cellX cellY eyeX eyeY eyeHeight yaw pitch width height out.ppm\n".utf8))
    exit(2)
}

let graph: any RoomGraph
let looks: [RoomLook]
let grid: PlayGrid
switch arguments[1] {
case "loop":
    graph = TorusGraph(); looks = [Looks.loop]; grid = PlayGrid(columns: 2, rows: 2)
case "flip":
    graph = KleinGraph(); looks = [Looks.flip]; grid = PlayGrid(columns: 2, rows: 2)
default:
    let bent = HyperbolicGraph()
    graph = bent; looks = Looks.bent(roomCount: bent.roomCount); grid = PlayGrid(columns: 3, rows: 3)
}

func number(_ index: Int) -> Float { Float(arguments[index]) ?? 0 }
let layout = RoomLayout(roomSize: 1.2)
let width = Int(arguments[9]) ?? 256
let height = Int(arguments[10]) ?? 256
// Yaw 0 must look east (+x); a camera looks down −z, which a quarter turn clockwise brings to +x.
let cameraToScene = Mat4.translation(SIMD3(number(4), number(6), -number(5)))
    * .rotationY((number(7) - 90) * .pi / 180)
    * .rotationX(number(8) * .pi / 180)
let input = SceneInput(graph: graph,
                       state: PlayerState(room: graph.start, cell: GridCell(x: Int(arguments[2]) ?? 0, y: Int(arguments[3]) ?? 0)),
                       grid: grid, layout: layout, looks: looks,
                       cameraToScene: cameraToScene,
                       projection: .perspective(verticalFieldOfView: 60 * .pi / 180, aspect: Float(width) / Float(height),
                                                near: 0.01, far: 30))
let scene = SceneBuilder.scene(input)
let caster = ReferenceCaster(meshes: StandardMeshes(layout: layout), graph: graph, depthLimit: input.depthLimit)
let image = caster.render(scene, width: width, height: height)
try image.ppmData().write(to: URL(fileURLWithPath: arguments[11]))
print("\(scene.items.count) items, \(Set(scene.items.map { "\($0.room.index) \($0.placement)" }).count) room instances")
