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
        let scene = SceneBuilder.scene(input(graph: KleinGraph(), state: state, grid: PlayGrid(columns: 2, rows: 2), looks: [Looks.flip]))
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
    /// be solid before the nearest such place, for any eye position. Measured over seeded random views.
    /// The test prints the measured distance.
    func testFogHidesTheDepthCutOff() {
        let graph = HyperbolicGraph()
        var rng = SplitMix64(seed: 99)
        var nearest = Double.infinity
        for _ in 0..<4000 {
            let room = RoomID(Int.random(in: 0..<29, using: &rng))
            let eye = Vec2(Double.random(in: -0.49...0.49, using: &rng), Double.random(in: -0.49...0.49, using: &rng))
            let beyond = Visibility.visibleRooms(from: eye, in: room, graph: graph, layout: layout,
                                                 depthLimit: Visibility.defaultDepthLimit + 1)
            for instance in beyond where instance.depth == Visibility.defaultDepthLimit + 1 {
                guard case let .sector(right, left) = instance.wedge else { continue }
                for direction in [right, left, right + left] {
                    if let distance = entryDistance(from: eye, along: direction, intoSquareAt: instance.placement.offset) {
                        nearest = min(nearest, distance)
                    }
                }
            }
        }
        print("Nearest depth cut-off: \(nearest) rooms from the eye")
        XCTAssertGreaterThanOrEqual(nearest, SceneBuilder.fogEndInRooms)
    }

    /// Distance along a ray from `eye` to where it enters the room square centred at `centre`.
    private func entryDistance(from eye: Vec2, along direction: Vec2, intoSquareAt centre: Vec2) -> Double? {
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
}
