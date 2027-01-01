import XCTest
import BentWorld
import BentRender

final class SceneBuilderTests: XCTestCase {
    private let layout = RoomLayout(roomSize: 1.0)

    private func input(graph: any RoomGraph, state: PlayerState, grid: PlayGrid, looks: [RoomLook],
                       eye: SIMD3<Float> = SIMD3(0.1, 1.4, -0.2)) -> SceneInput {
        SceneInput(graph: graph, state: state, grid: grid, layout: layout, looks: looks,
                   cameraToScene: .translation(eye),
                   projection: .perspective(verticalFieldOfView: 1.2, aspect: 0.5, near: 0.01, far: 30))
    }

    func testEyeRoomComesFirstAndIsNotClipped() {
        let scene = SceneBuilder.scene(input(graph: TorusGraph(), state: PlayerState(room: RoomID(0), cell: GridCell(x: 0, y: 0)),
                                             grid: PlayGrid(columns: 2, rows: 2), looks: [Looks.loop]))
        XCTAssertEqual(scene.items.first?.mesh, StandardMeshes.roomKey(Looks.loop.object))
        XCTAssertNil(scene.items.first?.clip)
        XCTAssertEqual(scene.items.first?.placement, Placement.identity)
        XCTAssertTrue(scene.items.dropFirst(2).contains { $0.clip != nil })
        XCTAssertEqual(scene.camera.eye, SIMD3(0.1, 1.4, -0.2))
    }

    func testRailingsStandOnlyOnSidesThatLeaveThePlayArea() {
        let grid = PlayGrid(columns: 2, rows: 2)
        let scene = SceneBuilder.scene(input(graph: TorusGraph(), state: PlayerState(room: RoomID(0), cell: GridCell(x: 0, y: 0)),
                                             grid: grid, looks: [Looks.loop]))
        let railings = scene.items.filter { $0.mesh == StandardMeshes.railingKey }
        XCTAssertFalse(railings.isEmpty)
        for railing in railings {
            // Every railing belongs to an instance drawn over a cell of the play area.
            let cell = GridCell(x: Int(railing.placement.offset.x.rounded()), y: Int(railing.placement.offset.y.rounded()))
            XCTAssertTrue(grid.contains(cell), "railing over \(cell)")
            // The railing mesh is built on the east side; its model matrix moves it to an outer side.
            let post = railing.model.transformPoint(SIMD3(Float(layout.halfRoom), 0, 0))
            XCTAssertTrue(post.x < -0.4 || post.x > 1.4 || -post.z < -0.4 || -post.z > 1.4,
                          "railing at \(post) is not on the edge of the play area")
        }
        // The player's own cell is the south-west one: railings on its west and south sides only.
        XCTAssertEqual(railings.filter { $0.placement == .identity }.count, 2)
    }

    func testShutDoorsAreDrawn() {
        let graph = HyperbolicGraph(buildRadius: 2, openRadius: 0)
        let scene = SceneBuilder.scene(input(graph: graph, state: PlayerState(room: graph.start, cell: GridCell(x: 1, y: 1)),
                                             grid: PlayGrid(columns: 3, rows: 3), looks: Looks.bent(roomCount: graph.roomCount)))
        XCTAssertEqual(scene.items.filter { $0.mesh == StandardMeshes.doorKey }.count, 4)
        XCTAssertEqual(Set(scene.items.map(\.room)), [graph.start])
    }

    func testMirroredPoseMirrorsTheEyeRoom() {
        let state = PlayerState(room: RoomID(0), pose: D4(quarterTurns: 0, mirrored: true), cell: GridCell(x: 1, y: 0))
        // The camera faces south, so the copy through the east door is outside the view. Culling is off
        // here, because this test is about the mirrored copy itself.
        var unculled = input(graph: KleinGraph(), state: state, grid: PlayGrid(columns: 2, rows: 2), looks: [Looks.flip])
        unculled.cullsOutsideView = false
        let scene = SceneBuilder.scene(unculled)
        XCTAssertEqual(scene.items.first?.mirrored, true)
        XCTAssertEqual(scene.eyePlacement, Placement(transform: state.pose, offset: .zero))
        // The copy through the east door is the unmirrored room again.
        XCTAssertTrue(scene.items.contains { $0.placement.offset == Vec2(1, 0) && !$0.mirrored && $0.mesh != StandardMeshes.railingKey })
    }

    func testPropsAppearInEveryCopyExceptTheEyeRoomWhenHidden() {
        let figure = Prop(mesh: MeshKey("figure"), room: RoomID(0), transform: .identity, hiddenInEyeRoom: true)
        var scene = input(graph: TorusGraph(), state: PlayerState(room: RoomID(0), cell: GridCell(x: 0, y: 0)),
                          grid: PlayGrid(columns: 2, rows: 2), looks: [Looks.loop])
        scene.props = [figure]
        let items = SceneBuilder.scene(scene).items.filter { $0.mesh == MeshKey("figure") }
        XCTAssertFalse(items.isEmpty)
        XCTAssertFalse(items.contains { $0.placement == .identity })
    }

    /// With the depth limit of `Visibility.defaultDepthLimit`, drawing stops somewhere. The fog must
    /// be solid before the nearest such place, for any eye position, in every level. Measured over
    /// seeded random views. The test fails if no cut-off is sampled at all, since then it proves nothing.
    func testFogHidesTheDepthCutOffInEveryLevel() {
        for setup in LevelSetup.all() {
            var rng = SplitMix64(seed: 99)
            var nearest = Double.infinity
            var sampled = 0
            let reach = setup.layout.halfRoom * 0.98
            for _ in 0..<4000 {
                let room = RoomID(Int.random(in: 0..<setup.graph.roomCount, using: &rng))
                let eye = Vec2(Double.random(in: -reach...reach, using: &rng), Double.random(in: -reach...reach, using: &rng))
                let beyond = Visibility.visibleRooms(from: eye, in: room, graph: setup.graph, layout: setup.layout,
                                                     depthLimit: Visibility.defaultDepthLimit + 1)
                for instance in beyond where instance.depth == Visibility.defaultDepthLimit + 1 {
                    guard case let .sector(right, left) = instance.wedge else { continue }
                    for direction in [right, left, right + left] {
                        if let distance = entryDistance(from: eye, along: direction,
                                                        intoSquareAt: instance.placement.offset, layout: setup.layout) {
                            nearest = min(nearest, distance)
                            sampled += 1
                        }
                    }
                }
            }
            let nearestInRooms = nearest / setup.layout.roomSize
            print("Nearest depth cut-off in \(setup.name): \(nearestInRooms) rooms from the eye, from \(sampled) samples")
            XCTAssertGreaterThan(sampled, 0, "\(setup.name): no depth cut-off was sampled")
            XCTAssertTrue(nearest.isFinite, "\(setup.name): the nearest cut-off is not a distance")
            XCTAssertGreaterThanOrEqual(nearestInRooms, SceneBuilder.fogEndInRooms, "\(setup.name)")
        }
    }

    /// Distance along a ray from `eye` to where it enters the room square centred at `centre`.
    private func entryDistance(from eye: Vec2, along direction: Vec2, intoSquareAt centre: Vec2,
                               layout: RoomLayout) -> Double? {
        let unit = direction * (1 / direction.length)
        var enter = 0.0
        var leave = Double.infinity
        for (origin, step, middle) in [(eye.x, unit.x, centre.x), (eye.y, unit.y, centre.y)] {
            if abs(step) < 1e-12 {
                if abs(origin - middle) > layout.halfRoom { return nil }
                continue
            }
            let a = (middle - layout.halfRoom - origin) / step
            let b = (middle + layout.halfRoom - origin) / step
            enter = max(enter, min(a, b))
            leave = min(leave, max(a, b))
        }
        return enter <= leave ? enter : nil
    }

    /// Room 45 of the bent level has a shut door on its east side. At cell (2, 1) of the 3 by 3 play area, the
    /// east side is the edge of the play area, so a railing stands there too. Both would be drawn in the same
    /// plane, so the railing must give way to the door.
    func testShutDoorTakesThePlaceOfTheRailingOnItsSide() {
        let graph = HyperbolicGraph()
        let room = RoomID(45)
        XCTAssertNil(graph.neighbour(of: room, through: .east), "room 45 should have a shut door on its east side")
        let state = PlayerState(room: room, cell: GridCell(x: 2, y: 1))
        let scene = SceneBuilder.scene(input(graph: graph, state: state, grid: PlayGrid(columns: 3, rows: 3),
                                             looks: Looks.bent(roomCount: graph.roomCount)))
        let eastRailings = scene.items.filter { $0.mesh == StandardMeshes.railingKey && $0.placement == .identity
            && planSide(of: $0, point: railingPoint) == .east }
        let eastDoors = scene.items.filter { $0.mesh == StandardMeshes.doorKey && $0.placement == .identity
            && planSide(of: $0, point: doorPoint) == .east }
        XCTAssertEqual(eastDoors.count, 1)
        XCTAssertEqual(eastRailings.count, 0)
    }

    /// In every instance of the bent level, from every room and cell, a railing and a shut door never share a side.
    func testNoRailingIsDrawnOnTheSideOfAShutDoorInAnyInstance() {
        let graph = HyperbolicGraph()
        var checked = 0
        for index in 0..<graph.roomCount {
            for cell in PlayGrid(columns: 3, rows: 3).cells {
                let state = PlayerState(room: RoomID(index), cell: cell)
                let scene = SceneBuilder.scene(input(graph: graph, state: state, grid: PlayGrid(columns: 3, rows: 3),
                                                     looks: Looks.bent(roomCount: graph.roomCount)))
                let railings = scene.items.filter { $0.mesh == StandardMeshes.railingKey }
                let doors = scene.items.filter { $0.mesh == StandardMeshes.doorKey }
                for railing in railings {
                    let railingSide = planSide(of: railing, point: railingPoint)
                    let clash = doors.contains { $0.placement == railing.placement
                        && planSide(of: $0, point: doorPoint) == railingSide }
                    XCTAssertFalse(clash, "room \(index) at \(cell): a railing and a shut door share the \(String(describing: railingSide)) side")
                    checked += 1
                }
            }
        }
        XCTAssertGreaterThan(checked, 0)
    }

    /// A point on the east side of a railing's mid bar, in the mesh's own coordinates.
    private var railingPoint: SIMD3<Float> {
        SIMD3(Float(layout.halfRoom) - 0.02, RoomDimensions.railingHeight / 2, 0)
    }

    /// A point on the east side of a door, in the mesh's own coordinates.
    private var doorPoint: SIMD3<Float> {
        SIMD3(Float(layout.halfRoom) - 0.02, 0.5, 0)
    }

    /// Which side of its room a mesh lies on, from where one of its points lands in the scene, relative to the
    /// instance's offset. Nil when it lies off every side.
    private func planSide(of item: DrawItem, point: SIMD3<Float>) -> Edge? {
        let p = item.model.transformPoint(point)
        let offset = Vec2(Double(item.placement.offset.x), Double(item.placement.offset.y))
        let direction = Vec2(Double(p.x), -Double(p.z)) - offset
        return Edge.allCases.max { $0.direction.dot(direction) < $1.direction.dot(direction) }
    }
}
