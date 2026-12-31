#if canImport(Metal)

import BentWorld
@testable import BentRender
import XCTest

/// Compares `MetalRenderer` frames with `ReferenceCaster` frames of the same scene, on all three
/// levels. The negative tests break one thing on purpose and check that the comparison notices.
final class MetalRendererTests: XCTestCase {
    private let size = MetalScenes.frameSize

    /// Renders `scene` with both renderers, saves the three pictures, and prints the numbers.
    private func compare(_ name: String, _ scene: FrameScene, graph: any RoomGraph, depthLimit: Int,
                         renderer: MetalRenderer, size: Int) throws -> FrameComparison {
        let metal = try renderer.renderOffscreen(scene, width: size, height: size)
        let reference = ReferenceCaster(meshes: SharedMeshes.shared, graph: graph, depthLimit: depthLimit)
            .render(scene, width: size, height: size)
        let comparison = FrameComparison(name: name, metal: metal, reference: reference)
        try FrameFiles.save(comparison)
        print(comparison.report)
        return comparison
    }

    private func assertWithinTolerance(_ comparison: FrameComparison, file: StaticString = #filePath,
                                       line: UInt = #line) {
        XCTAssertLessThanOrEqual(comparison.meanAbsolute, MetalTolerance.meanAbsolute,
                                 comparison.report, file: file, line: line)
        XCTAssertLessThanOrEqual(comparison.fractionOver, MetalTolerance.fractionOver,
                                 comparison.report, file: file, line: line)
    }

    /// Builds the scene for one view on the given graph.
    private func scene(graph: any RoomGraph, state: PlayerState, grid: PlayGrid, looks: [RoomLook],
                       eye: Vec2, heading: Vec2, depthLimit: Int = Visibility.defaultDepthLimit) -> FrameScene {
        SceneBuilder.scene(MetalScenes.input(graph: graph, state: state, grid: grid, looks: looks,
                                             eye: eye, heading: heading, depthLimit: depthLimit))
    }

    // MARK: - Loop level

    /// One room alone: the depth limit is 0, so nothing beyond the eye's own room is drawn.
    func testLoopRoomAloneMatchesReference() throws {
        let graph = TorusGraph()
        let frame = scene(graph: graph, state: PlayerState(room: graph.start, cell: GridCell(x: 0, y: 0)),
                          grid: MetalScenes.grid2x2, looks: [Looks.loop],
                          eye: Vec2(0.15, -0.1), heading: MetalScenes.heading(degrees: 20), depthLimit: 0)
        let comparison = try compare("loop-room-alone", frame, graph: graph, depthLimit: 0,
                                     renderer: try makeMetalRenderer(), size: size)
        assertWithinTolerance(comparison)
    }

    /// Looking through the east doorway, where the loop shows the room again and again.
    func testLoopDoorwayMatchesReference() throws {
        let graph = TorusGraph()
        let frame = scene(graph: graph, state: PlayerState(room: graph.start, cell: GridCell(x: 0, y: 0)),
                          grid: MetalScenes.grid2x2, looks: [Looks.loop],
                          eye: Vec2(-0.3, 0.1), heading: MetalScenes.heading(degrees: 0))
        let comparison = try compare("loop-doorway", frame, graph: graph, depthLimit: Visibility.defaultDepthLimit,
                                     renderer: try makeMetalRenderer(), size: size)
        assertWithinTolerance(comparison)
    }

    /// Looking diagonally from near a corner, so the wedges of several doorways overlap.
    func testLoopCornerMatchesReference() throws {
        let graph = TorusGraph()
        let frame = scene(graph: graph, state: PlayerState(room: graph.start, cell: GridCell(x: 1, y: 0)),
                          grid: MetalScenes.grid2x2, looks: [Looks.loop],
                          eye: Vec2(-0.4, -0.4), heading: MetalScenes.heading(degrees: 45))
        let comparison = try compare("loop-corner", frame, graph: graph, depthLimit: Visibility.defaultDepthLimit,
                                     renderer: try makeMetalRenderer(), size: size)
        assertWithinTolerance(comparison)
    }

    // MARK: - Flip level

    /// Through the east door of the Klein bottle: the copy is mirrored, so its items flip culling.
    func testFlipMirroredDoorwayMatchesReference() throws {
        let graph = KleinGraph()
        let frame = scene(graph: graph, state: PlayerState(room: graph.start, cell: GridCell(x: 0, y: 0)),
                          grid: MetalScenes.grid2x2, looks: [Looks.flip],
                          eye: Vec2(0.1, 0.05), heading: MetalScenes.heading(degrees: 0))
        let comparison = try compare("flip-mirrored-doorway", frame, graph: graph,
                                     depthLimit: Visibility.defaultDepthLimit,
                                     renderer: try makeMetalRenderer(), size: size)
        assertWithinTolerance(comparison)
    }

    /// The player's own pose is mirrored, so the eye's room is drawn reversed as well.
    func testFlipMirroredPoseMatchesReference() throws {
        let graph = KleinGraph()
        let state = PlayerState(room: graph.start, pose: D4(quarterTurns: 0, mirrored: true),
                                cell: GridCell(x: 1, y: 0))
        let frame = scene(graph: graph, state: state, grid: MetalScenes.grid2x2, looks: [Looks.flip],
                          eye: Vec2(0.2, -0.3), heading: MetalScenes.heading(degrees: 135))
        let comparison = try compare("flip-mirrored-pose", frame, graph: graph,
                                     depthLimit: Visibility.defaultDepthLimit,
                                     renderer: try makeMetalRenderer(), size: size)
        assertWithinTolerance(comparison)
    }

    /// Looking south through the join that is not mirrored, from the other row of cells.
    func testFlipSouthDoorwayMatchesReference() throws {
        let graph = KleinGraph()
        let frame = scene(graph: graph, state: PlayerState(room: graph.start, cell: GridCell(x: 0, y: 1)),
                          grid: MetalScenes.grid2x2, looks: [Looks.flip],
                          eye: Vec2(-0.2, 0.3), heading: MetalScenes.heading(degrees: 270))
        let comparison = try compare("flip-south-doorway", frame, graph: graph,
                                     depthLimit: Visibility.defaultDepthLimit,
                                     renderer: try makeMetalRenderer(), size: size)
        assertWithinTolerance(comparison)
    }

    // MARK: - Bent level

    /// The rooms reached by E then N, and by N then E, sit at the same offset but are different rooms.
    /// Seen from near the centre, both must be in the view, so the comparison is not vacuous.
    func testBentPairAtSameOffsetMatchesReference() throws {
        let graph = HyperbolicGraph()
        let eye = Vec2(0, 0)
        let heading = MetalScenes.heading(degrees: 60)
        let frame = scene(graph: graph, state: PlayerState(room: graph.start, cell: GridCell(x: 1, y: 1)),
                          grid: MetalScenes.grid3x3, looks: MetalScenes.bentLooks, eye: eye, heading: heading)

        // The two rooms, reached by walking E then N and by walking N then E from the start.
        let eastNorth = graph.neighbour(of: graph.start, through: .east)
            .flatMap { graph.neighbour(of: $0.room, through: .north) }?.room
        let northEast = graph.neighbour(of: graph.start, through: .north)
            .flatMap { graph.neighbour(of: $0.room, through: .east) }?.room
        XCTAssertNotNil(eastNorth)
        XCTAssertNotNil(northEast)
        XCTAssertNotEqual(eastNorth, northEast, "the two routes must reach different rooms")

        let visible = Visibility.visibleRooms(from: eye, in: graph.start, graph: graph,
                                              layout: MetalScenes.layout, depthLimit: Visibility.defaultDepthLimit)
        let first = visible.first { $0.room == eastNorth }
        let second = visible.first { $0.room == northEast }
        guard let first, let second else {
            return XCTFail("both rooms must be in the visible list")
        }
        XCTAssertEqual(first.placement.offset.x, second.placement.offset.x, accuracy: 1e-9)
        XCTAssertEqual(first.placement.offset.y, second.placement.offset.y, accuracy: 1e-9)

        let renderer = try makeMetalRenderer()
        let background = try renderer.renderOffscreen(frame.withItems([]), width: size, height: size)
        for instance in [first, second] {
            let only = frame.withItems(frame.items.filter {
                $0.room == instance.room && $0.placement == instance.placement
            })
            let pixels = try renderer.renderOffscreen(only, width: size, height: size)
            let count = FrameMetrics.differingPixels(pixels, background, channel: MetalTolerance.channel)
            print("room \(instance.room.index) at \(instance.placement.offset): \(count) pixels")
            XCTAssertGreaterThan(count, size * size / 100, "room \(instance.room.index) must be visible")
        }

        let comparison = try compare("bent-pair", frame, graph: graph, depthLimit: Visibility.defaultDepthLimit,
                                     renderer: renderer, size: size)
        assertWithinTolerance(comparison)
    }

    /// Looking east across the whole room from one side, with the wider part of the bent level.
    func testBentWideViewMatchesReference() throws {
        let graph = HyperbolicGraph()
        let frame = scene(graph: graph, state: PlayerState(room: graph.start, cell: GridCell(x: 1, y: 1)),
                          grid: MetalScenes.grid3x3, looks: MetalScenes.bentLooks,
                          eye: Vec2(-0.3, -0.3), heading: MetalScenes.heading(degrees: 0))
        let comparison = try compare("bent-wide", frame, graph: graph, depthLimit: Visibility.defaultDepthLimit,
                                     renderer: try makeMetalRenderer(), size: size)
        assertWithinTolerance(comparison)
    }

    /// The eye 2 cm inside the east doorway's plane, looking through it: the closest a view gets
    /// to a wedge boundary, where a clip plane passes through the eye's own doorway.
    func testBentEyeTwoCentimetresFromDoorwayMatchesReference() throws {
        let graph = HyperbolicGraph()
        let eye = Vec2(MetalScenes.layout.halfRoom - 0.02, 0.1)
        let frame = scene(graph: graph, state: PlayerState(room: graph.start, cell: GridCell(x: 1, y: 1)),
                          grid: MetalScenes.grid3x3, looks: MetalScenes.bentLooks,
                          eye: eye, heading: MetalScenes.heading(degrees: 0))
        let comparison = try compare("bent-close-doorway", frame, graph: graph,
                                     depthLimit: Visibility.defaultDepthLimit,
                                     renderer: try makeMetalRenderer(), size: size)
        assertWithinTolerance(comparison)
    }

    /// A view from a corner cell of the 3x3 play area, looking back across the bent rooms.
    func testBentCornerCellViewMatchesReference() throws {
        let graph = HyperbolicGraph()
        let frame = scene(graph: graph, state: PlayerState(room: graph.start, cell: GridCell(x: 2, y: 0)),
                          grid: MetalScenes.grid3x3, looks: MetalScenes.bentLooks,
                          eye: Vec2(0.2, -0.2), heading: MetalScenes.heading(degrees: 200))
        let comparison = try compare("bent-corner-cell", frame, graph: graph,
                                     depthLimit: Visibility.defaultDepthLimit,
                                     renderer: try makeMetalRenderer(), size: size)
        assertWithinTolerance(comparison)
    }

    // MARK: - Negative controls

    /// The bent pair with every item unclipped: rooms show through each other, so the comparison must fail.
    func testNegativeUnclippedItemsAreDetected() throws {
        let graph = HyperbolicGraph()
        var frame = scene(graph: graph, state: PlayerState(room: graph.start, cell: GridCell(x: 1, y: 1)),
                          grid: MetalScenes.grid3x3, looks: MetalScenes.bentLooks,
                          eye: Vec2(0, 0), heading: MetalScenes.heading(degrees: 60))
        frame.items = frame.items.map { item in
            var broken = item
            broken.clip = nil
            return broken
        }
        let comparison = try compare("negative-unclipped", frame, graph: graph,
                                     depthLimit: Visibility.defaultDepthLimit,
                                     renderer: try makeMetalRenderer(), size: size)
        XCTAssertGreaterThan(comparison.meanAbsolute, MetalTolerance.meanAbsolute * MetalTolerance.negativeMargin)
        XCTAssertGreaterThan(comparison.fractionOver, MetalTolerance.fractionOver * MetalTolerance.negativeMargin)
    }

    /// The flip view with every mirrored flag inverted: culling runs the wrong way, so the comparison must fail.
    func testNegativeInvertedMirrorIsDetected() throws {
        let graph = KleinGraph()
        var frame = scene(graph: graph, state: PlayerState(room: graph.start, cell: GridCell(x: 0, y: 0)),
                          grid: MetalScenes.grid2x2, looks: [Looks.flip],
                          eye: Vec2(0.1, 0.05), heading: MetalScenes.heading(degrees: 0))
        frame.items = frame.items.map { item in
            var broken = item
            broken.mirrored.toggle()
            return broken
        }
        let comparison = try compare("negative-mirror", frame, graph: graph,
                                     depthLimit: Visibility.defaultDepthLimit,
                                     renderer: try makeMetalRenderer(), size: size)
        XCTAssertGreaterThan(comparison.meanAbsolute, MetalTolerance.meanAbsolute * MetalTolerance.negativeMargin)
        XCTAssertGreaterThan(comparison.fractionOver, MetalTolerance.fractionOver * MetalTolerance.negativeMargin)
    }
}

extension FrameScene {
    /// The same frame with different items.
    func withItems(_ items: [DrawItem]) -> FrameScene {
        var copy = self
        copy.items = items
        return copy
    }
}

#endif
