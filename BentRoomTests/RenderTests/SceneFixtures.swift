import BentRender
import BentWorld
import XCTest

/// The three levels as the renderer sees them: the graph, the looks, the play area and its room size.
struct LevelSetup {
    let name: String
    let graph: any RoomGraph
    let looks: [RoomLook]
    let grid: PlayGrid
    let layout: RoomLayout

    /// The play areas of the scripted levels: Loop and Flip use 1.2 m cells, Bent 1.0 m (as `ScriptedPlayer` does).
    static func all() -> [LevelSetup] {
        let bent = HyperbolicGraph()
        return [
            LevelSetup(name: "loop", graph: TorusGraph(), looks: [Looks.loop], grid: PlayGrid(columns: 2, rows: 2),
                       layout: RoomLayout(roomSize: 1.2)),
            LevelSetup(name: "flip", graph: KleinGraph(), looks: [Looks.flip], grid: PlayGrid(columns: 2, rows: 2),
                       layout: RoomLayout(roomSize: 1.2)),
            LevelSetup(name: "bent", graph: bent, looks: Looks.bent(roomCount: bent.roomCount),
                       grid: PlayGrid(columns: 3, rows: 3), layout: RoomLayout(roomSize: 1.0)),
        ]
    }

    /// Every mesh the scenes of this level use, built once, so that a test can render many frames.
    /// Room meshes come from `rooms` when given, and from the game's own meshes otherwise.
    func meshSource(rooms: ((ObjectKind) -> Mesh)? = nil) -> CasterTestMeshes {
        let standard = StandardMeshes(layout: layout)
        var meshes: [MeshKey: Mesh] = [:]
        for key in [StandardMeshes.doorKey, StandardMeshes.railingKey] {
            meshes[key] = standard.mesh(for: key)
        }
        // Each room object and glyph is built once, however many rooms use it.
        for look in looks {
            let room = StandardMeshes.roomKey(look.object)
            if meshes[room] == nil { meshes[room] = rooms?(look.object) ?? standard.mesh(for: room) }
            let sign = StandardMeshes.signKey(look.glyph)
            if meshes[sign] == nil { meshes[sign] = standard.mesh(for: sign) }
        }
        return CasterTestMeshes(meshes: meshes)
    }
}

/// Field-of-view and pose constants shared by the random-view tests.
enum RandomView {
    /// The vertical field of view of every test camera: 60 degrees, as the scripted camera uses.
    static let verticalFieldOfView: Float = 60 * .pi / 180
    /// Eye height range, in metres: a phone held at chest to eye height.
    static let eyeHeight: ClosedRange<Float> = 1.2...1.6
    /// How far from a room's centre the eye may stand, as a fraction of the half room. Kept inside the room.
    static let eyeReach = 0.9
    /// The steepest pitch the random cameras use: exactly the culling limit, so both sides of it are covered.
    static let pitchLimit = SceneBuilder.cullingPitchLimit
}

/// A random view of one level: a room, a cell, a pose (turn and mirror), an eye position inside the room,
/// a heading, a pitch within the culling limit and an aspect ratio. Seeded, so runs repeat.
func randomInput(_ setup: LevelSetup, using rng: inout SplitMix64, cullsOutsideView: Bool = true) -> SceneInput {
    let room = RoomID(Int.random(in: 0..<setup.graph.roomCount, using: &rng))
    let cell = setup.grid.cells.randomElement(using: &rng)!
    let pose = D4(quarterTurns: Int.random(in: 0..<4, using: &rng), mirrored: Bool.random(using: &rng))
    let reach = setup.layout.halfRoom * RandomView.eyeReach
    let eye = SIMD3<Float>(Float(Double.random(in: -reach...reach, using: &rng)),
                           Float.random(in: RandomView.eyeHeight, using: &rng),
                           -Float(Double.random(in: -reach...reach, using: &rng)))
    let heading = Float.random(in: 0..<(2 * Float.pi), using: &rng)
    let pitch = Float.random(in: -Float(RandomView.pitchLimit)...Float(RandomView.pitchLimit), using: &rng)
    let aspect = Float.random(in: 0.5...1.6, using: &rng)
    return SceneInput(graph: setup.graph, state: PlayerState(room: room, pose: pose, cell: cell),
                      grid: setup.grid, layout: setup.layout, looks: setup.looks,
                      cameraToScene: .translation(eye) * .rotationY(heading) * .rotationX(pitch),
                      projection: .perspective(verticalFieldOfView: RandomView.verticalFieldOfView, aspect: aspect,
                                               near: 0.01, far: 30),
                      cullsOutsideView: cullsOutsideView)
}

/// How two frames of the same size differ, measured as the reference-caster tests measure them.
struct PictureDifference {
    /// Mean absolute difference per colour channel, on the 0 to 255 scale.
    let meanAbsolute: Double
    /// Fraction of pixels where some channel differs by more than `channel`.
    let fractionOver: Double

    /// The thresholds the Metal tests use between the two renderers: the worst of them measured 0.02 and 0.0002.
    static let meanAbsoluteTolerance = 0.1
    static let fractionOverTolerance = 0.001
    static let channel = 8

    init(_ a: CasterImage, _ b: CasterImage) {
        precondition(a.pixels.count == b.pixels.count)
        var total = 0
        var over = 0
        for index in stride(from: 0, to: a.pixels.count, by: 4) {
            var worst = 0
            for offset in 0..<3 {
                let difference = abs(Int(a.pixels[index + offset]) - Int(b.pixels[index + offset]))
                total += difference
                worst = max(worst, difference)
            }
            if worst > PictureDifference.channel { over += 1 }
        }
        let pixels = a.pixels.count / 4
        meanAbsolute = Double(total) / Double(pixels * 3)
        fractionOver = Double(over) / Double(pixels)
    }

    var isWithinTolerance: Bool {
        meanAbsolute <= PictureDifference.meanAbsoluteTolerance && fractionOver <= PictureDifference.fractionOverTolerance
    }
}
