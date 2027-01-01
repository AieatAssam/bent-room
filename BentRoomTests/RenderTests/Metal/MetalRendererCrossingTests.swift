#if canImport(Metal)

import BentWorld
@testable import BentRender
import XCTest

/// Walking through a doorway must not flash or leave a gap. The eye stands just short of a
/// doorway plane, the player crosses it, and the eye is moved to just past the plane in the new
/// room. Both frames show the same physical view, so they must be near-identical, and each must
/// match the reference caster.
final class MetalRendererCrossingTests: XCTestCase {
    /// Frames for crossings are small: the check is about a seam, not fine detail.
    private let size = 128
    /// How far either side of the plane the eye stands for the seam check: 0.5 mm, so that the
    /// camera barely moves. It must be more than `CasterConstants.boundaryEpsilon` (0.1 mm), or
    /// the reference caster can meet card on the wrong side of the plane.
    private let tiny = 5e-4
    /// How far either side of the plane for the close check, 2 cm, where a wedge boundary
    /// passes near the eye. Those frames are compared with the caster only.
    private let close = 0.02

    /// One doorway crossing: the state before it, and the physical edge walked through.
    private struct Crossing {
        let name: String
        let graph: any RoomGraph
        let looks: [RoomLook]
        let grid: PlayGrid
        let start: PlayerState
        let edge: Edge
    }

    /// The frames either side of one crossing, each compared with the caster.
    private struct Pair {
        let before: FrameComparison
        let after: FrameComparison
    }

    /// How much a picture changes as the eye crosses the doorway plane.
    private struct Seam {
        let mean: Double
        let fraction: Double

        init(_ before: CasterImage, _ after: CasterImage) {
            mean = FrameMetrics.meanAbsolute(before, after)
            fraction = FrameMetrics.fractionOver(before, after, channel: MetalTolerance.channel)
        }

        var report: String {
            "mean absolute \(String(format: "%.3f", mean)), fraction \(String(format: "%.5f", fraction))"
        }
    }

    /// Eye at `distance` short of the doorway plane, then just past it in the next room. The
    /// eye's plan position is in the cell's own frame.
    private func pairScenes(_ crossing: Crossing, distance: Double, heading: Vec2) throws -> (FrameScene, FrameScene, PlayerState) {
        guard let next = crossing.start.crossing(crossing.edge, in: crossing.graph, grid: crossing.grid) else {
            throw CrossingError.noCrossing(crossing.name)
        }
        let halfRoom = MetalScenes.layout.halfRoom
        let edge = crossing.edge.direction
        let before = edge * (halfRoom - distance)
        // Just past the plane, the eye is in the next cell, so its position in that cell is one cell back.
        let after = edge * (-halfRoom + distance)
        let beforeScene = SceneBuilder.scene(MetalScenes.input(graph: crossing.graph, state: crossing.start,
                                                               grid: crossing.grid, looks: crossing.looks,
                                                               eye: before, heading: heading))
        let afterScene = SceneBuilder.scene(MetalScenes.input(graph: crossing.graph, state: next,
                                                              grid: crossing.grid, looks: crossing.looks,
                                                              eye: after, heading: heading))
        return (beforeScene, afterScene, next)
    }

    private enum CrossingError: Error {
        case noCrossing(String)
    }

    private func render(_ name: String, _ scene: FrameScene, graph: any RoomGraph,
                        renderer: MetalRenderer) throws -> FrameComparison {
        let metal = try renderer.renderOffscreen(scene, width: size, height: size)
        let reference = ReferenceCaster(meshes: SharedMeshes.shared, graph: graph,
                                        depthLimit: Visibility.defaultDepthLimit)
            .render(scene, width: size, height: size)
        let comparison = FrameComparison(name: name, metal: metal, reference: reference)
        try FrameFiles.save(comparison)
        print(comparison.report)
        return comparison
    }

    /// Runs one crossing from both sides, through, parallel to and back from the doorway, and checks
    /// the seam and the caster agreement. Where the eye is tiny distance away, the frames must be
    /// near-identical, and where it is 2 cm away each frame must still match the caster.
    private func checkCrossing(_ crossing: Crossing, label: String, renderer: MetalRenderer) throws {
        let headings = [crossing.edge.direction, crossing.edge.rotated(byQuarterTurns: 1).direction,
                        -crossing.edge.direction]
        let directions = ["through", "parallel", "back"]
        for (index, heading) in headings.enumerated() {
            for (distance, tag) in [(tiny, "tiny"), (close, "close")] {
                let (beforeScene, afterScene, _) = try pairScenes(crossing, distance: distance, heading: heading)
                let stem = "\(label)-\(tag)-\(directions[index])"
                let pair = Pair(before: try render("\(stem)-before", beforeScene, graph: crossing.graph, renderer: renderer),
                                after: try render("\(stem)-after", afterScene, graph: crossing.graph, renderer: renderer))
                XCTAssertLessThanOrEqual(pair.before.meanAbsolute, MetalTolerance.meanAbsolute, pair.before.report)
                XCTAssertLessThanOrEqual(pair.before.fractionOver, MetalTolerance.fractionOver, pair.before.report)
                XCTAssertLessThanOrEqual(pair.after.meanAbsolute, MetalTolerance.meanAbsolute, pair.after.report)
                XCTAssertLessThanOrEqual(pair.after.fractionOver, MetalTolerance.fractionOver, pair.after.report)
                if tag == "tiny" {
                    let metal = Seam(pair.before.metal, pair.after.metal)
                    // The eye has moved 1 mm, which shifts some edge pixels in any renderer.
                    // The reference shows how many, and Metal may add no more than its tolerance.
                    let reference = Seam(pair.before.reference, pair.after.reference)
                    print("\(stem) seam: Metal \(metal.report), reference \(reference.report)")
                    XCTAssertLessThanOrEqual(metal.mean, reference.mean + MetalTolerance.meanAbsolute, "\(stem) seam")
                    XCTAssertLessThanOrEqual(metal.fraction, reference.fraction + MetalTolerance.fractionOver, "\(stem) seam")
                    // An eye exactly on the line, on either side of the crossing. The caster cannot stand there, so
                    // each frame is held to the frame half a millimetre away, which moves less than the seam does.
                    let (onLineBefore, onLineAfter, _) = try pairScenes(crossing, distance: 0, heading: heading)
                    for (scene, near) in [(onLineBefore, pair.before.metal), (onLineAfter, pair.after.metal)] {
                        let onLine = Seam(try renderer.renderOffscreen(scene, width: size, height: size), near)
                        XCTAssertLessThanOrEqual(onLine.mean, reference.mean + MetalTolerance.meanAbsolute, "\(stem) on the line")
                        XCTAssertLessThanOrEqual(onLine.fraction, reference.fraction + MetalTolerance.fractionOver,
                                                 "\(stem) on the line")
                    }
                }
            }
        }
    }

    // MARK: - Levels

    func testLoopDoorwayCrossingIsSeamlessBothWays() throws {
        let graph = TorusGraph()
        let start = PlayerState(room: graph.start, cell: GridCell(x: 0, y: 0))
        let forward = Crossing(name: "loop-east", graph: graph, looks: [Looks.loop], grid: MetalScenes.grid2x2,
                               start: start, edge: .east)
        guard let east = start.crossing(.east, in: graph, grid: MetalScenes.grid2x2) else {
            return XCTFail("the loop must cross east")
        }
        let back = Crossing(name: "loop-west", graph: graph, looks: [Looks.loop], grid: MetalScenes.grid2x2,
                            start: east, edge: .west)
        let renderer = try makeMetalRenderer()
        try checkCrossing(forward, label: "loop-east", renderer: renderer)
        try checkCrossing(back, label: "loop-west", renderer: renderer)
    }

    func testFlipDoorwayCrossingIsSeamlessBothWays() throws {
        let graph = KleinGraph()
        let start = PlayerState(room: graph.start, cell: GridCell(x: 0, y: 0))
        let forward = Crossing(name: "flip-east", graph: graph, looks: [Looks.flip], grid: MetalScenes.grid2x2,
                               start: start, edge: .east)
        guard let mirrored = start.crossing(.east, in: graph, grid: MetalScenes.grid2x2) else {
            return XCTFail("the flip must cross east")
        }
        let back = Crossing(name: "flip-west", graph: graph, looks: [Looks.flip], grid: MetalScenes.grid2x2,
                            start: mirrored, edge: .west)
        // A player whose pose is already mirrored crosses north: the join is mirrored there too.
        let mirroredPose = PlayerState(room: graph.start, pose: D4(quarterTurns: 0, mirrored: true),
                                       cell: GridCell(x: 0, y: 0))
        let northFromMirror = Crossing(name: "flip-mirror-north", graph: graph, looks: [Looks.flip],
                                       grid: MetalScenes.grid2x2, start: mirroredPose, edge: .north)
        let renderer = try makeMetalRenderer()
        try checkCrossing(forward, label: "flip-east", renderer: renderer)
        try checkCrossing(back, label: "flip-west", renderer: renderer)
        try checkCrossing(northFromMirror, label: "flip-mirror-north", renderer: renderer)
    }

    func testBentDoorwayCrossingIsSeamlessBothWays() throws {
        let graph = HyperbolicGraph()
        let start = PlayerState(room: graph.start, cell: GridCell(x: 1, y: 1))
        let forward = Crossing(name: "bent-east", graph: graph, looks: MetalScenes.bentLooks,
                               grid: MetalScenes.grid3x3, start: start, edge: .east)
        guard let next = start.crossing(.east, in: graph, grid: MetalScenes.grid3x3) else {
            return XCTFail("the bent start must cross east")
        }
        let back = Crossing(name: "bent-west", graph: graph, looks: MetalScenes.bentLooks,
                            grid: MetalScenes.grid3x3, start: next, edge: .west)
        let renderer = try makeMetalRenderer()
        try checkCrossing(forward, label: "bent-east", renderer: renderer)
        try checkCrossing(back, label: "bent-west", renderer: renderer)
    }

    /// The seam check must be able to fail: leave the state unchanged after the crossing, on the bent
    /// level where the pose changes, and the frames must differ by a wide margin.
    func testBentSeamCheckFailsWhenCrossingIsNotApplied() throws {
        let graph = HyperbolicGraph()
        let start = PlayerState(room: graph.start, cell: GridCell(x: 1, y: 1))
        let crossing = Crossing(name: "bent-east-unapplied", graph: graph, looks: MetalScenes.bentLooks,
                                grid: MetalScenes.grid3x3, start: start, edge: .east)
        let heading = crossing.edge.direction
        let (beforeScene, _, next) = try pairScenes(crossing, distance: tiny, heading: heading)
        XCTAssertNotEqual(next, start, "the crossing must change the state on the bent level")

        let halfRoom = MetalScenes.layout.halfRoom
        let unapplied = SceneBuilder.scene(MetalScenes.input(graph: graph, state: start, grid: crossing.grid,
                                                             looks: crossing.looks,
                                                             eye: crossing.edge.direction * (-halfRoom + tiny),
                                                             heading: heading))
        let renderer = try makeMetalRenderer()
        let before = try renderer.renderOffscreen(beforeScene, width: size, height: size)
        let wrong = try renderer.renderOffscreen(unapplied, width: size, height: size)
        let mean = FrameMetrics.meanAbsolute(before, wrong)
        let fraction = FrameMetrics.fractionOver(before, wrong, channel: MetalTolerance.channel)
        print("bent-east unapplied seam: mean absolute \(String(format: "%.3f", mean)), fraction \(String(format: "%.5f", fraction))")
        XCTAssertGreaterThan(mean, MetalTolerance.meanAbsolute * MetalTolerance.negativeMargin)
        XCTAssertGreaterThan(fraction, MetalTolerance.fractionOver * MetalTolerance.negativeMargin)
    }
}

#endif
