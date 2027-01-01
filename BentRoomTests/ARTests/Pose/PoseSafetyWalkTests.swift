import BentAR
import BentWorld
import XCTest

/// Runs a scripted walk the way the app does: a `ScriptedPoseSource` delivers each pose, the
/// pose becomes a play-area sample through `PlayFrame`, and `SafetyMonitor` judges it.
@MainActor
final class PoseSafetyWalkTests: XCTestCase {
    func testScriptedWalkFadesAtTheEdgeThenPausesWhenTrackingIsLostAndRecovers() async {
        let graph = TorusGraph()
        let start = PlayerState(room: graph.start, cell: GridCell(x: 0, y: 0))
        let area = PlayArea(grid: PlayGrid(columns: 2, rows: 2), cellSize: 2.0)
        var monitor = SafetyMonitor(area: area, graph: graph, start: start)
        let playFrame = PlayFrame(origin: .zero, axisU: Vec2(1, 0), axisV: Vec2(0, 1))

        // Phone frames at 60 Hz, as ARKit delivers them, and a walk at 0.8 m/s, below the
        // 1.2 m/s pace limit so that only the edge fade and tracking can explain a notice.
        let rate = 60.0
        var frames: [PoseFrame] = []
        var time = 0.0
        func add(_ plan: Vec2, _ tracking: TrackingQuality = .normal) {
            frames.append(.at(plan, time: time, tracking: tracking))
            time += 1 / rate
        }
        // Walk west from the middle of cell (0, 0) to 0.1 m from the edge.
        for plan in WalkDriver.positions(through: [Vec2(1, 1), Vec2(0.1, 1)], speed: 0.8) {
            add(plan)
        }
        let walkOut = frames.count
        // Tracking is limited at the same spot, then regained, and the walk goes back east.
        add(Vec2(0.1, 1), .lost(.limited))
        for plan in WalkDriver.positions(through: [Vec2(0.1, 1), Vec2(1, 1)], speed: 0.8) {
            add(plan)
        }

        var outputs: [SafetyOutput] = []
        let source = ScriptedPoseSource(frames: frames)
        source.onFrame = { frame in
            // The phone faces the way the walker goes: west on the way out, east on the way back.
            let heading = outputs.count < walkOut ? Vec2(-1, 0) : Vec2(1, 0)
            outputs.append(monitor.update(frame.sample(in: playFrame, floorHeight: 0), heading: heading, peeking: false))
        }
        source.advance(to: .infinity)

        XCTAssertEqual(outputs.count, frames.count, "every pose reaches the monitor")
        XCTAssertTrue(outputs.allSatisfy { $0.state == start && $0.crossed == nil }, "walls and edges never change the room")

        let fade = outputs[..<walkOut]
        XCTAssertTrue(fade.contains { $0.cameraBlend > 0 && $0.cameraBlend < 1 },
                      "the walk fades the live camera in near the edge")
        XCTAssertTrue(fade.allSatisfy { $0.notice == nil && !$0.paused },
                      "fading alone shows no notice and does not pause")
        let blends = fade.map(\.cameraBlend)
        XCTAssertEqual(blends, blends.sorted(), "the fade only grows as the walker nears the edge")
        XCTAssertEqual(try XCTUnwrap(fade.last).cameraBlend, 0.875, accuracy: 1e-2,
                       "0.1 m from the edge, walking out at 0.8 m/s, is seven eighths of the way to the live camera")

        let lost = outputs[walkOut]
        XCTAssertTrue(lost.paused)
        XCTAssertEqual(lost.cameraBlend, 1)
        XCTAssertEqual(lost.notice, .trackingLost(.limited))

        let recovered = outputs[walkOut + 1]
        XCTAssertTrue(recovered.paused, "the walk waits a second after tracking returns")
        XCTAssertEqual(recovered.notice, .trackingLost(.limited))
        XCTAssertEqual(recovered.cameraBlend, 1)

        XCTAssertFalse(try XCTUnwrap(outputs.last).paused, "once the hold is over, the walk goes on")
        XCTAssertEqual(try XCTUnwrap(outputs.last).cameraBlend, 0, "back in the middle of the cell, the room is shown again")
    }
}
