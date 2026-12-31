import XCTest
import Foundation
import BentWorld
import BentRender

final class VisibilityTests: XCTestCase {
    /// How far an eye must stay from the room's boundary, in metres, so that doorway
    /// geometry is not sampled on a wall.
    private let eyeMargin = 0.05

    /// One room instance, keyed the way the ray walk and the visibility recursion both report it.
    private struct Instance: Hashable {
        let room: RoomID
        let placement: Placement
    }

    /// The outcome of comparing ray walks with visibility over many random views.
    private struct Comparison {
        /// Rays on which the two methods disagree about which room instances are seen.
        var mismatches = 0
        /// The largest number of room instances in any one view.
        var maxInstances = 0
        var rays = 0
    }

    /// Casts random rays from random eyes and checks that every ray walk stop is exactly one
    /// visible instance whose wedge contains the ray, and that no visible instance is missed.
    private func compareRays(graph: some RoomGraph, roomSize: Double, depthLimit: Int,
                             views: Int, raysPerView: Int, seed: UInt64) -> Comparison {
        var rng = SplitMix64(seed: seed)
        let layout = RoomLayout(roomSize: roomSize)
        let reach = layout.halfRoom - eyeMargin
        var result = Comparison()

        for _ in 0..<views {
            let room = RoomID(Int.random(in: 0..<graph.roomCount, using: &rng))
            let eye = Vec2(Double.random(in: -reach...reach, using: &rng),
                           Double.random(in: -reach...reach, using: &rng))
            let visible = Visibility.visibleRooms(from: eye, in: room, graph: graph,
                                                  layout: layout, depthLimit: depthLimit)
            result.maxInstances = max(result.maxInstances, visible.count)

            for _ in 0..<raysPerView {
                let angle = Double.random(in: 0..<(2 * Double.pi), using: &rng)
                let direction = Vec2(cos(angle), sin(angle))
                result.rays += 1

                var expected: [Instance: Int] = [:]
                for instance in visible where instance.wedge.contains(direction) {
                    expected[Instance(room: instance.room, placement: instance.placement), default: 0] += 1
                }
                var actual: [Instance: Int] = [:]
                let stops = RayWalk.rooms(from: eye, direction: direction, in: room, graph: graph,
                                          layout: layout, depthLimit: depthLimit)
                for stop in stops {
                    actual[Instance(room: stop.room, placement: stop.placement), default: 0] += 1
                }
                if expected != actual {
                    result.mismatches += 1
                }
            }
        }
        return result
    }

    func testStartRoomIsFirstAndUnclipped() {
        let layout = RoomLayout(roomSize: 1.0)
        let visible = Visibility.visibleRooms(from: Vec2(0.1, -0.2), in: RoomID(0),
                                              graph: TorusGraph(), layout: layout, depthLimit: 0)
        XCTAssertEqual(visible.count, 1)
        XCTAssertEqual(visible.first?.room, RoomID(0))
        XCTAssertEqual(visible.first?.placement, .identity)
        XCTAssertEqual(visible.first?.wedge, .full)
        XCTAssertEqual(visible.first?.depth, 0)
    }

    /// The brief's key check: 60,000 rays at depth 6 on the bent level, with no mismatches and at
    /// most 103 room instances in any view.
    func testBentLevelRayWalkAgreesWithVisibility() {
        let viewCount = 600
        let raysPerView = 100
        let depthLimit = 6
        let maxBriefInstances = 103
        let graph = HyperbolicGraph()

        let started = Date()
        let result = compareRays(graph: graph, roomSize: 1.0, depthLimit: depthLimit,
                                 views: viewCount, raysPerView: raysPerView, seed: 0xBE47_0001)
        let elapsed = Date().timeIntervalSince(started)

        print("Bent level, depth \(depthLimit): \(result.rays) rays, \(result.mismatches) mismatches, "
            + "max \(result.maxInstances) instances per view, \(String(format: "%.2f", elapsed)) s")
        XCTAssertEqual(result.rays, viewCount * raysPerView)
        XCTAssertEqual(result.mismatches, 0)
        XCTAssertLessThanOrEqual(result.maxInstances, maxBriefInstances)
    }

    /// The loop level: one room joined to itself, straight through.
    func testLoopLevelRayWalkAgreesWithVisibility() {
        let result = compareRays(graph: TorusGraph(), roomSize: 1.2, depthLimit: 4,
                                 views: 100, raysPerView: 100, seed: 0x100F_0002)
        print("Loop level, depth 4: \(result.rays) rays, \(result.mismatches) mismatches, "
            + "max \(result.maxInstances) instances per view")
        XCTAssertEqual(result.mismatches, 0)
    }

    /// The flip level: the east and west joins are mirrored, so mirrored placements appear.
    func testFlipLevelRayWalkAgreesWithVisibility() {
        let result = compareRays(graph: KleinGraph(), roomSize: 1.2, depthLimit: 4,
                                 views: 100, raysPerView: 100, seed: 0xF11B_0003)
        print("Flip level, depth 4: \(result.rays) rays, \(result.mismatches) mismatches, "
            + "max \(result.maxInstances) instances per view")
        XCTAssertEqual(result.mismatches, 0)
    }

    /// A shut door blocks the view: with rooms open only one doorway out, nothing further is seen.
    func testShutDoorsBlockTheView() {
        let graph = HyperbolicGraph(buildRadius: 3, openRadius: 1)
        let layout = RoomLayout(roomSize: 1.0)
        let visible = Visibility.visibleRooms(from: .zero, in: graph.start, graph: graph,
                                              layout: layout, depthLimit: 6)

        // The start room and its four open neighbours are all seen from the centre.
        XCTAssertGreaterThanOrEqual(visible.count, 5)
        for instance in visible {
            XCTAssertLessThanOrEqual(graph.distance(of: instance.room), 1,
                                     "room \(instance.room.index) lies behind a shut door")
        }
    }

    /// The player changes rooms only once the camera is past the doorway line, so a frame can
    /// have the eye exactly on it. The room ahead must still be drawn.
    func testAnEyeExactlyOnADoorwayLineStillSeesThroughTheDoorway() {
        let graphs: [any RoomGraph] = [TorusGraph(), KleinGraph(), HyperbolicGraph()]
        for graph in graphs {
            for size in [1.0, 1.2] {
                let layout = RoomLayout(roomSize: size)
                for edge in Edge.allCases {
                    let eye = edge.direction * layout.halfRoom + edge.rotated(byQuarterTurns: 1).direction * 0.1
                    let rooms = Visibility.visibleRooms(from: eye, in: graph.start, graph: graph, layout: layout,
                                                        depthLimit: Visibility.defaultDepthLimit)
                    let ahead = rooms.filter { $0.depth > 0 && $0.wedge.contains(edge.direction) }
                    XCTAssertFalse(ahead.isEmpty, "\(type(of: graph)) size \(size) edge \(edge)")
                }
            }
        }
    }
}
