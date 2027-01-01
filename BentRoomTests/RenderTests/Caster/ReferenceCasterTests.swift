import BentWorld
import XCTest
@testable import BentRender

final class ReferenceCasterTests: XCTestCase {
    /// Every graph's start room has this id.
    private let start = RoomID(0)
    private let eyeHeight = CasterTestWorld.eyeHeight
    private var fog: Fog { CasterTestWorld.fog }
    private var clearFog: Fog { CasterTestWorld.clearFog }

    private func caster(_ world: CasterTestWorld, graph: some RoomGraph, depthLimit: Int = 4) -> ReferenceCaster {
        ReferenceCaster(meshes: world.meshSource, graph: graph, depthLimit: depthLimit)
    }

    /// The colour the caster shows where the ray through `target` goes, with the eye at the room
    /// centre looking at it.
    private func colour(_ world: CasterTestWorld, graph: some RoomGraph, fog: Fog,
                        towards target: SIMD3<Float>, depthLimit: Int = 4) -> SIMD3<Float> {
        let eye = SIMD3<Float>(0, eyeHeight, 0)
        let scene = world.frame(eye: eye, forward: target - eye, fog: fog)
        let aim = CasterTestWorld.ndc(of: target, camera: scene.camera)
        return caster(world, graph: graph, depthLimit: depthLimit).colour(of: scene, ndcX: aim.x, ndcY: aim.y)
    }

    private func assertColour(_ actual: SIMD3<Float>, _ expected: SIMD3<Float>,
                              file: StaticString = #filePath, line: UInt = #line) {
        for channel in 0..<3 {
            XCTAssertEqual(actual[channel], expected[channel], accuracy: 1e-4, file: file, line: line)
        }
    }

    /// Walks the hyperbolic graph in plan directions, as a walker would: each step goes the
    /// given way in scene coordinates, which the room-local edge is turned to match.
    private func walk(_ graph: HyperbolicGraph, _ directions: [Edge]) -> (room: RoomID, placement: Placement) {
        var room = graph.start
        var placement = Placement.identity
        for direction in directions {
            let edge = placement.transform.inverse.apply(direction)
            let join = graph.neighbour(of: room, through: edge)!
            placement = placement.stepped(through: edge, join: join, roomSize: CasterTestWorld.layout.roomSize)
            room = join.room
        }
        return (room, placement)
    }

    func testWallStubInTheEyeRoomShowsItsPaletteColourLitAndFogged() {
        var world = CasterTestWorld()
        world.addShell(room: start, placement: .identity)
        // A point on the east wall, in the stub between the doorway and the north corner.
        let target = SIMD3<Float>(0.5, eyeHeight, -0.42)
        let distance = Float((0.5 * 0.5 + 0.42 * 0.42 as Double).squareRoot())
        let lit = CasterTestWorld.palette[.wall] * CasterTestWorld.wallLight[.east]!
        let actual = colour(world, graph: TorusGraph(), fog: fog, towards: target)
        assertColour(actual, CasterTestWorld.expected(lit, distance: distance, fog: fog))
    }

    func testMarkerSeenThroughTheDoorwayIsAtItsDistanceInTheCopy() {
        let graph = TorusGraph()
        let eastJoin = graph.neighbour(of: start, through: .east)!
        let eastCopy = Placement.identity.stepped(through: .east, join: eastJoin, roomSize: 1)
        var world = CasterTestWorld()
        world.addShell(room: start, placement: .identity)
        world.addShell(room: start, placement: eastCopy)
        // A marker in the copy only. Its front face is at 1.15 m from the eye, along the ray.
        world.addMarker(local: Vec2(0.2, 0), room: start, placement: eastCopy)
        let eye = SIMD3<Float>(0, eyeHeight, 0)
        let target = SIMD3<Float>(1.15, eyeHeight, 0)
        let lit = CasterTestWorld.palette[.object] * CasterTestWorld.markerLight
        let actual = colour(world, graph: graph, fog: fog, towards: target)
        assertColour(actual, CasterTestWorld.expected(lit, distance: 1.15, fog: fog))
        XCTAssertNotEqual(actual, fog.colour)
        XCTAssertEqual(eye.x, 0)
    }

    func testMarkerInAPlacementTheRayDoesNotWalkIsIgnored() {
        // Walking east, north, west and south round a pillar brings the walk back to the eye's
        // physical cell, but into a different room, so the two rooms share an offset.
        let graph = HyperbolicGraph(buildRadius: 3, openRadius: 3)
        let (pillar, pillarPlacement) = walk(graph, [.east, .north, .west, .south])
        XCTAssertNotEqual(pillar, start)
        XCTAssertEqual(pillarPlacement.offset, Vec2(0, 0))

        var world = CasterTestWorld()
        // In scene space this marker sits right in front of an eye that looks east. Only the
        // ray that walks into the pillar room may see it, and an eastward ray never does.
        world.addMarker(local: pillarPlacement.transform.inverse.apply(Vec2(0.2, 0)),
                        room: pillar, placement: pillarPlacement)
        // A marker in the eye's own room, behind an eye that looks east, is seen by a westward ray.
        world.addMarker(local: Vec2(-0.2, 0), room: start, placement: .identity)

        let eastward = colour(world, graph: graph, fog: clearFog, towards: SIMD3(0.2, eyeHeight, 0))
        assertColour(eastward, clearFog.colour)

        let westward = colour(world, graph: graph, fog: clearFog, towards: SIMD3(-0.2, eyeHeight, 0))
        let lit = CasterTestWorld.palette[.object] * CasterTestWorld.markerLight
        assertColour(westward, lit)
    }

    func testShutDoorShowsFogEvenWhenTheRoomBeyondHasAMarker() {
        let shut = HyperbolicGraph(buildRadius: 2, openRadius: 0)
        let open = HyperbolicGraph(buildRadius: 2, openRadius: 1)
        let join = open.neighbour(of: start, through: .east)!
        let beyond = Placement.identity.stepped(through: .east, join: join, roomSize: 1)
        var world = CasterTestWorld()
        world.addMarker(local: Vec2(0.2, 0), room: join.room, placement: beyond)
        let target = SIMD3<Float>(1.15, eyeHeight, 0)
        let lit = CasterTestWorld.palette[.object] * CasterTestWorld.markerLight

        // The same marker is visible once the door is open, so the test is not passing by accident.
        assertColour(colour(world, graph: open, fog: fog, towards: target),
                     CasterTestWorld.expected(lit, distance: 1.15, fog: fog))
        assertColour(colour(world, graph: shut, fog: fog, towards: target), fog.colour)
    }

    func testDepthLimitStopsTheWalkDownAnEmptyCorridor() {
        let graph = TorusGraph()
        let eastJoin = graph.neighbour(of: start, through: .east)!
        var deep = Placement.identity
        for _ in 0..<3 {
            deep = deep.stepped(through: .east, join: eastJoin, roomSize: 1)
        }
        var world = CasterTestWorld()
        // The marker is in the room three doorways east, with empty rooms in between.
        world.addMarker(local: Vec2(0.2, 0), room: start, placement: deep)
        let target = SIMD3<Float>(3.15, eyeHeight, 0)
        let lit = CasterTestWorld.palette[.object] * CasterTestWorld.markerLight

        assertColour(colour(world, graph: graph, fog: clearFog, towards: target, depthLimit: 2), clearFog.colour)
        assertColour(colour(world, graph: graph, fog: clearFog, towards: target, depthLimit: 3), lit)
    }

    func testMirroredCopyHasTheMarkerAtTheMirroredPosition() {
        let graph = KleinGraph()
        let eastJoin = graph.neighbour(of: start, through: .east)!
        let mirroredCopy = Placement.identity.stepped(through: .east, join: eastJoin, roomSize: 1)
        XCTAssertTrue(mirroredCopy.transform.mirrored)
        var world = CasterTestWorld()
        // A marker at (0.2, 0.3) in the room's own coordinates. In the mirrored copy it is at (1.2, -0.3).
        world.addMarker(local: Vec2(0.2, 0.3), room: start, placement: mirroredCopy)
        let mirroredPosition = mirroredCopy.apply(Vec2(0.2, 0.3))
        XCTAssertEqual(mirroredPosition, Vec2(1.2, -0.3))
        let lit = CasterTestWorld.palette[.object] * CasterTestWorld.markerLight

        let aimedAtMirror = SIMD3<Float>(Float(mirroredPosition.x), eyeHeight, Float(-mirroredPosition.y))
        assertColour(colour(world, graph: graph, fog: clearFog, towards: aimedAtMirror), lit)

        let aimedAtUnmirrored = SIMD3<Float>(1.2, eyeHeight, -0.3)
        assertColour(colour(world, graph: graph, fog: clearFog, towards: aimedAtUnmirrored), clearFog.colour)
    }

    func testRenderGivesRGBAOfTheRequestedSizeAndAPPMFile() {
        var world = CasterTestWorld()
        world.addShell(room: start, placement: .identity)
        let eye = SIMD3<Float>(0, eyeHeight, 0)
        let scene = world.frame(eye: eye, forward: SIMD3(1, 0, 0), fog: fog)
        let image = caster(world, graph: TorusGraph()).render(scene, width: 64, height: 48)

        XCTAssertEqual(image.width, 64)
        XCTAssertEqual(image.height, 48)
        XCTAssertEqual(image.pixels.count, 64 * 48 * 4)
        XCTAssertTrue(stride(from: 3, to: image.pixels.count, by: 4).allSatisfy { image.pixels[$0] == 255 })

        let header = Data("P6\n64 48\n255\n".utf8)
        let ppm = image.ppmData()
        XCTAssertEqual(ppm.count, header.count + 64 * 48 * 3)
        XCTAssertEqual(Data(ppm.prefix(header.count)), header)
        // The first pixel of the file is the top-left pixel of the image, without alpha.
        XCTAssertEqual(Array(ppm[header.count..<header.count + 3]), Array(image.pixels[0..<3]))
    }

    func testShellSceneRendersMoreThanOneColour() {
        var world = CasterTestWorld()
        world.addShell(room: start, placement: .identity)
        let scene = world.frame(eye: SIMD3(0, eyeHeight, 0), forward: SIMD3(1, 0, 0), fog: fog)
        let image = caster(world, graph: TorusGraph()).render(scene, width: 64, height: 64)

        // Walls with different lights, the floor and the sky through the doorway all differ.
        let colours = Set(stride(from: 0, to: image.pixels.count, by: 4).map { index in
            Int(image.pixels[index]) << 16 | Int(image.pixels[index + 1]) << 8 | Int(image.pixels[index + 2])
        })
        XCTAssertGreaterThan(colours.count, 3)
    }
}
