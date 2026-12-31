import BentAR
import BentWorld
import XCTest

@MainActor
final class ScriptedPoseSourceTests: XCTestCase {
    /// Frame i stands at plan x = i, so the frames a test receives can be told apart even
    /// when two of them share a time.
    private func script(times: [Double]) -> [PoseFrame] {
        times.enumerated().map { PoseFrame.at(Vec2(Double($0.offset), 0), time: $0.element) }
    }

    func testAdvanceDeliversEachFrameOnceInOrderAcrossUnevenSteps() async {
        let source = ScriptedPoseSource(frames: script(times: [0, 0.1, 0.1, 0.35, 0.9, 1.0]))
        var received: [Double] = []
        source.onFrame = { received.append($0.planPosition.x) }

        source.advance(to: 0.05)
        XCTAssertEqual(received, [0])
        source.advance(to: 0.05)
        XCTAssertEqual(received, [0], "a repeated step delivers nothing new")
        source.advance(to: 0.35)
        XCTAssertEqual(received, [0, 1, 2, 3])
        source.advance(to: 0.5)
        XCTAssertEqual(received, [0, 1, 2, 3])
        source.advance(to: 5)
        XCTAssertEqual(received, [0, 1, 2, 3, 4, 5])
        source.advance(to: 6)
        XCTAssertEqual(received, [0, 1, 2, 3, 4, 5], "delivery ends after the last frame")
    }

    func testCallbackThatAdvancesAgainDoesNotRepeatAFrame() async {
        let source = ScriptedPoseSource(frames: script(times: [0, 0.1, 0.2]))
        var received: [Double] = []
        var reentered = false
        source.onFrame = { frame in
            received.append(frame.planPosition.x)
            if !reentered {
                reentered = true
                source.advance(to: .infinity)
            }
        }

        source.advance(to: 0)
        XCTAssertEqual(received, [0, 1, 2])
    }

    /// The real-time path, which the app uses in place of ARKit. This test waits on the
    /// clock, so it has a deadline only to stop a broken run from hanging the suite.
    func testStartDeliversInRealTimeAndStopHoldsTheScriptUntilRestart() async throws {
        let times = [0.0, 0.05, 0.10, 0.15, 0.20]
        let source = ScriptedPoseSource(frames: script(times: times))
        var received: [Double] = []
        source.onFrame = { received.append($0.time) }

        source.start()
        source.start()
        try await waitUntil(deadline: .seconds(30)) { !received.isEmpty }
        source.stop()
        let beforePause = received.count

        try await Task.sleep(for: .milliseconds(300))
        XCTAssertEqual(received.count, beforePause, "nothing is delivered while stopped")

        source.start()
        try await waitUntil(deadline: .seconds(30)) { received.count == times.count }
        source.stop()
        XCTAssertEqual(received, times, "every frame, once, in order, with none skipped across the pause")
    }

    private func waitUntil(deadline: Duration, _ condition: () -> Bool) async throws {
        let end = ContinuousClock.now + deadline
        while !condition(), ContinuousClock.now < end {
            try await Task.sleep(for: .milliseconds(5))
        }
    }
}
