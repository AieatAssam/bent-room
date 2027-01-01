#if canImport(Metal)

import BentWorld
@testable import BentRender
import Metal
import XCTest

/// The 4x path, which the app draws with. The strict colour comparisons with the reference caster stay
/// at 1x. These tests check that 4x only smooths card edges, and that no crack shows the clear colour.
final class MetalRendererMultisampleTests: XCTestCase {
    private let size = MetalScenes.frameSize
    private var device: MTLDevice!

    override func setUp() async throws {
        device = try makeMetalDevice()
    }

    private func render(_ scene: FrameScene, sampleCount: Int) throws -> CasterImage {
        let renderer = try MetalRenderer(device: device, meshes: SharedMeshes.shared, sampleCount: sampleCount)
        return try renderer.renderOffscreen(scene, width: size, height: size)
    }

    /// The views the strict tests use: a loop doorway, a mirrored door, a mirrored pose, and a wide bent view.
    private func views() -> [(name: String, input: SceneInput)] {
        let loop = TorusGraph()
        let klein = KleinGraph()
        let bent = HyperbolicGraph()
        func make(_ graph: any RoomGraph, state: PlayerState, grid: PlayGrid, looks: [RoomLook],
                  eye: Vec2, heading: Double) -> SceneInput {
            MetalScenes.input(graph: graph, state: state, grid: grid, looks: looks,
                              eye: eye, heading: MetalScenes.heading(degrees: heading))
        }
        return [
            ("loop-doorway", make(loop, state: PlayerState(room: loop.start, cell: GridCell(x: 0, y: 0)),
                                  grid: MetalScenes.grid2x2, looks: [Looks.loop], eye: Vec2(-0.3, 0.1), heading: 0)),
            ("flip-mirrored-doorway",
             make(klein, state: PlayerState(room: klein.start, cell: GridCell(x: 0, y: 0)),
                  grid: MetalScenes.grid2x2, looks: [Looks.flip], eye: Vec2(0.1, 0.05), heading: 0)),
            (mirroredPose,
             make(klein, state: PlayerState(room: klein.start, pose: D4(quarterTurns: 0, mirrored: true),
                                            cell: GridCell(x: 1, y: 0)),
                  grid: MetalScenes.grid2x2, looks: [Looks.flip], eye: Vec2(0.2, -0.3), heading: 135)),
            ("bent-wide",
             make(bent, state: PlayerState(room: bent.start, cell: GridCell(x: 1, y: 1)),
                  grid: MetalScenes.grid3x3, looks: MetalScenes.bentLooks, eye: Vec2(-0.3, -0.3), heading: 0)),
        ]
    }

    private func colour(_ image: CasterImage, _ x: Int, _ y: Int) -> [Int] {
        let i = (y * image.width + x) * 4
        return (0..<3).map { Int(image.pixels[i + $0]) }
    }

    /// The largest channel difference between pixel (ax, ay) of `a` and pixel (bx, by) of `b`.
    private func gap(_ a: CasterImage, _ ax: Int, _ ay: Int, _ b: CasterImage, _ bx: Int, _ by: Int) -> Int {
        zip(colour(a, ax, ay), colour(b, bx, by)).map { abs($0 - $1) }.max() ?? 0
    }

    /// The pixels within `radius` of (x, y) that lie inside the image.
    private func neighbourhood(_ image: CasterImage, _ x: Int, _ y: Int, radius: Int = 1) -> [(x: Int, y: Int)] {
        var points: [(x: Int, y: Int)] = []
        for dy in -radius...radius {
            for dx in -radius...radius where (0..<image.width).contains(x + dx) && (0..<image.height).contains(y + dy) {
                points.append((x + dx, y + dy))
            }
        }
        return points
    }

    // MARK: - Edges

    /// Along card edges, 4x blends colours that 1x does not have. Away from edges, 4x matches 1x within
    /// the colour tolerance the strict tests use, with the same limits on the mean and the fraction over.
    func testEdgesAreBlendedAndTheRestMatchesOneX() throws {
        for (name, input) in views() {
            let scene = SceneBuilder.scene(input)
            let one = try render(scene, sampleCount: 1)
            let four = try render(scene, sampleCount: 4)
            var edges = 0
            var interior = 0
            var blended = 0
            var interiorSum = 0
            var interiorOver = 0
            for y in 0..<size {
                for x in 0..<size {
                    let near = neighbourhood(one, x, y)
                    // An edge is a pixel with a 1x neighbour within two pixels that differs by more than the tolerance.
                    // A pixel within two of the image's border is an edge too, since its neighbours are cut off.
                    let border = min(x, y, size - 1 - x, size - 1 - y) < 2
                    let wide = neighbourhood(one, x, y, radius: 2)
                    if border || wide.contains(where: { gap(one, x, y, one, $0.x, $0.y) > MetalTolerance.channel }) {
                        edges += 1
                        // A blend: a 4x colour that no 1x pixel around it has, within a small tolerance.
                        if near.allSatisfy({ gap(four, x, y, one, $0.x, $0.y) > 2 }) {
                            blended += 1
                        }
                    } else {
                        interior += 1
                        let difference = gap(four, x, y, one, x, y)
                        interiorSum += difference
                        if difference > MetalTolerance.channel { interiorOver += 1 }
                    }
                }
            }
            let pixels = Double(size * size)
            XCTAssertGreaterThan(edges, size, "\(name): the view has card edges")
            XCTAssertGreaterThan(Double(interior), pixels / 4, "\(name): a quarter of the view is away from edges")
            XCTAssertGreaterThan(blended, 0, "\(name): 4x blends colours along edges")
            // The strict tests' limits, on the pixels away from edges.
            XCTAssertLessThanOrEqual(Double(interiorSum) / (Double(interior) * 3), MetalTolerance.meanAbsolute,
                                     "\(name): mean away from edges")
            XCTAssertLessThanOrEqual(Double(interiorOver) / pixels, MetalTolerance.fractionOver,
                                     "\(name): pixels over the tolerance away from edges")
        }
    }

    // MARK: - Seams

    /// Fog that starts this far away, in metres, is beyond anything a scene draws.
    private let noFog: Float = 1000
    /// How far from a sample, in pixels, a reference ray may find the clear colour and still explain it:
    /// a few times the 1/256 of a pixel that the GPU rounds vertices to.
    private let sampleSlack = 1.0 / 32
    /// Stray pixels allowed in one seeded view at 4x. Where two faces of one room's card meet with
    /// different vertex grids, a sample can fall between them. 631 views had at most 2 such
    /// pixels each. The crack that `Visibility.eyeMargin` describes showed 8 or more.
    private let strayPixels = 2

    /// How many samples of each pixel show the clear colour. Two frames that differ only in their clear
    /// colour, black and white, differ by the linear fraction of the pixel's samples that are clear.
    private func clearSamples(_ scene: FrameScene, renderer: MetalRenderer) throws -> [Int] {
        func frame(_ clear: Float) throws -> CasterImage {
            var copy = scene
            copy.fog = Fog(colour: SIMD3(repeating: clear), start: noFog, end: 2 * noFog)
            return try renderer.renderOffscreen(copy, width: size, height: size)
        }
        let dark = try frame(0)
        let light = try frame(1)
        return (0..<size * size).map { index in
            let fraction = linear(light.pixels[index * 4]) - linear(dark.pixels[index * 4])
            return Int((fraction * Double(renderer.sampleCount)).rounded())
        }
    }

    /// The linear value of an sRGB byte, by the sRGB standard's curve.
    private func linear(_ byte: UInt8) -> Double {
        let value = Double(byte) / 255
        return value <= 0.04045 ? value / 12.92 : pow((value + 0.055) / 1.055, 2.4)
    }

    /// The pixels of `scene` with more clear samples than the reference caster finds at the same places.
    /// The reference draws every room and every face, so a room or a face wrongly left out counts too.
    private func leaks(_ scene: FrameScene, from input: SceneInput, renderer: MetalRenderer) throws -> Int {
        var whole = input
        whole.cullsOutsideView = false
        var reference = SceneBuilder.scene(whole)
        // Brighter than any surface, so that a red value above 1 is a ray that met nothing.
        reference.fog = Fog(colour: SIMD3(100, 0, 0), start: noFog, end: 2 * noFog)
        let caster = CasterScene(reference, meshes: WholeBoxMeshes(layout: input.layout), graph: input.graph,
                                 depthLimit: input.depthLimit)
        func isClear(_ x: Double, _ y: Double) -> Bool {
            let ndcX = x / Double(size) * 2 - 1
            let ndcY = 1 - y / Double(size) * 2
            return caster.colour(ndcX: Float(ndcX), ndcY: Float(ndcY)).x > 1
        }
        let samples = device.getDefaultSamplePositions(sampleCount: renderer.sampleCount)
        let steps = [0, -sampleSlack, sampleSlack]
        var count = 0
        for (index, clear) in try clearSamples(scene, renderer: renderer).enumerated() where clear > 0 {
            let explained = samples.filter { sample in
                let x = Double(index % size) + Double(sample.x)
                let y = Double(index / size) + Double(sample.y)
                return steps.contains { dy in steps.contains { dx in isClear(x + dx, y + dy) } }
            }
            if explained.count < clear { count += 1 }
        }
        return count
    }

    /// Wherever the clear colour shows, the reference caster's ray at that sample meets nothing either.
    func testClearColourShowsOnlyWhereTheReferenceSeesNothing() throws {
        for sampleCount in [1, 4] {
            let renderer = try MetalRenderer(device: device, meshes: SharedMeshes.shared, sampleCount: sampleCount)
            for (name, input) in views() {
                let count = try leaks(SceneBuilder.scene(input), from: input, renderer: renderer)
                XCTAssertEqual(count, 0, "\(name) at \(sampleCount)x")
            }
        }
    }

    /// The same over seeded views of every level: anywhere in a room, and close to a doorway line.
    func testNoCrackShowsInSeededViewsAtFourX() throws {
        for setup in LevelSetup.all() {
            let renderer = try MetalRenderer(device: device, meshes: setup.meshSource(), sampleCount: 4)
            var rng = SplitMix64(seed: 2028)
            for view in 0..<seededViews {
                let anywhere = openFloorInput(setup, using: &rng)
                let count = try leaks(SceneBuilder.scene(anywhere), from: anywhere, renderer: renderer)
                XCTAssertLessThanOrEqual(count, strayPixels, "\(setup.name) view \(view)")

                var inDoorway = anywhere
                inDoorway.cameraToScene = doorwayCamera(setup.layout, edge: Edge.allCases[view % 4], using: &rng)
                let cracks = try leaks(SceneBuilder.scene(inDoorway), from: inDoorway, renderer: renderer)
                XCTAssertLessThanOrEqual(cracks, strayPixels, "\(setup.name) view \(view) in a doorway")
            }
        }
    }

    /// Views of each kind in each level. Our choice: two of each doorway side, and a few seconds to run.
    private let seededViews = 8
    /// How far inside its doorway line the eye stands, in metres: a hundredth of a millimetre, so that
    /// any shift of the eye in the wedge calculation shows.
    private let doorwayGap = 1e-5

    /// How far seeded eyes stand from the card, 2 cm: more than the 1.5 cm to a corner of the near plane
    /// at the widest aspect. Any closer, the near plane cuts into the card and nothing shows there.
    private let cardClearance = 0.02

    /// A random view with the eye at least `cardClearance` from the card.
    private func openFloorInput(_ setup: LevelSetup, using rng: inout SplitMix64) -> SceneInput {
        while true {
            let input = randomInput(setup, using: &rng)
            let eye3 = input.cameraToScene.transformPoint(SIMD3(0, 0, 0))
            let eye = Vec2(Double(eye3.x), -Double(eye3.z))
            let corners = [Vec2(1, 1), Vec2(-1, 1), Vec2(-1, -1), Vec2(1, -1)].map { eye + $0 * cardClearance }
            if !corners.contains(where: { setup.layout.isSolid($0) }) { return input }
        }
    }

    /// A camera `doorwayGap` inside the line of the doorway in `edge`, looking any way round.
    private func doorwayCamera(_ layout: RoomLayout, edge: Edge, using rng: inout SplitMix64) -> Mat4 {
        // Three quarters of the opening, which keeps the eye off the jambs.
        let reach = 0.75 * layout.halfDoorway
        let eye = edge.direction * (layout.halfRoom - doorwayGap)
            + edge.rotated(byQuarterTurns: 1).direction * Double.random(in: -reach...reach, using: &rng)
        let heading = MetalScenes.heading(degrees: Double.random(in: 0..<360, using: &rng))
        return MetalScenes.cameraToScene(eye: eye, heading: heading)
    }

    /// The check must catch a crack: the loop doorway's wedges, each narrowed by a degree, leak.
    func testNarrowedWedgesLeakAtFourX() throws {
        let input = views()[0].input
        var narrowed = SceneBuilder.scene(input)
        narrowed.items = narrowed.items.map { item in
            guard let clip = item.clip else { return item }
            var copy = item
            copy.clip = WedgeClip(rotated(clip.first, by: -narrowing), rotated(clip.second, by: narrowing))
            return copy
        }
        let renderer = try MetalRenderer(device: device, meshes: SharedMeshes.shared, sampleCount: 4)
        XCTAssertGreaterThan(try leaks(narrowed, from: input, renderer: renderer), strayPixels)
    }

    private let mirroredPose = "flip-mirrored-pose"
    /// The part of the mirrored pose view that holds a sliver a quarter of a pixel wide, where the clear
    /// colour shows between two cards.
    private let sliverColumns = 15...19
    private let sliverRows = 70...125

    /// The sliver in the mirrored pose view is a real line of sight past the depth limit, not a crack:
    /// one more doorway of depth fills it. The fog is solid there, so the player sees no difference.
    func testTheSliverInTheMirroredPoseViewIsTheDepthLimitBehindFog() throws {
        var input = try XCTUnwrap(views().first { $0.name == mirroredPose }).input
        let renderer = try MetalRenderer(device: device, meshes: SharedMeshes.shared, sampleCount: 4)
        let sliver = sliverRows.flatMap { y in sliverColumns.map { x in y * size + x } }

        let limited = SceneBuilder.scene(input)
        input.depthLimit += 1
        let deeper = SceneBuilder.scene(input)
        let limitedClear = try clearSamples(limited, renderer: renderer)
        let deeperClear = try clearSamples(deeper, renderer: renderer)
        XCTAssertTrue(sliver.contains { limitedClear[$0] > 0 }, "the sliver shows at the depth limit")
        XCTAssertFalse(sliver.contains { deeperClear[$0] > 0 }, "one more doorway fills it")

        let played = try render(limited, sampleCount: 4)
        let playedDeeper = try render(deeper, sampleCount: 4)
        for index in sliver {
            XCTAssertEqual(colour(played, index % size, index / size),
                           colour(playedDeeper, index % size, index / size), "pixel \(index % size), \(index / size)")
        }
    }

    /// One degree, in radians: a sliver a few pixels wide at the view's scale.
    private let narrowing = Float.pi / 180

    /// A wedge plane's normal turned about the vertical axis.
    private func rotated(_ normal: SIMD3<Float>, by angle: Float) -> SIMD3<Float> {
        SIMD3(normal.x * cos(angle) - normal.z * sin(angle), normal.y, normal.x * sin(angle) + normal.z * cos(angle))
    }

    // MARK: - Mirrored rooms

    /// The mirrored rooms, with their flipped faces culled the other way, draw at 4x and match 1x.
    func testMirroredRoomsDrawAtFourXAndMatchOneX() throws {
        for (name, input) in views() where name.hasPrefix("flip") {
            let scene = SceneBuilder.scene(input)
            let one = try render(scene, sampleCount: 1)
            let four = try render(scene, sampleCount: 4)
            let empty = try render(scene.withItems([]), sampleCount: 4)
            var drawn = 0
            var over = 0
            for y in 0..<size {
                for x in 0..<size {
                    if gap(four, x, y, empty, x, y) > MetalTolerance.channel { drawn += 1 }
                    let wide = neighbourhood(one, x, y, radius: 2)
                    let edge = min(x, y, size - 1 - x, size - 1 - y) < 2
                        || wide.contains { gap(one, x, y, one, $0.x, $0.y) > MetalTolerance.channel }
                    if !edge && gap(four, x, y, one, x, y) > MetalTolerance.channel { over += 1 }
                }
            }
            XCTAssertGreaterThan(drawn, 1000, "\(name): the mirrored room is drawn")
            XCTAssertLessThanOrEqual(Double(over) / Double(size * size), MetalTolerance.fractionOver, "\(name)")
        }
    }
}

/// Room meshes with every face of every box, and no baked light, so a check against them also finds a
/// face that the game's meshes wrongly leave out. Other meshes are the game's own.
private struct WholeBoxMeshes: MeshSource {
    let layout: RoomLayout

    func mesh(for key: MeshKey) -> Mesh {
        guard let object = ObjectKind.allCases.first(where: { StandardMeshes.roomKey($0) == key }) else {
            return StandardMeshes(layout: layout).mesh(for: key)
        }
        return MeshBuilder.mesh(pieces: RoomStructure.pieces(layout: layout, object: object), baker: nil)
    }
}

#endif
