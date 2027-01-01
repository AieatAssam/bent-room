import BentAR
import BentLevels
import BentRender
import BentWorld
import XCTest

final class ScriptedRunTests: XCTestCase {
    /// Every frame is walking legally: not paused, no notice, and the figure is always in the room.
    private func assertLegal(_ frames: [GameFrame], file: StaticString = #filePath, line: UInt = #line) {
        XCTAssertFalse(frames.isEmpty, file: file, line: line)
        for frame in frames {
            XCTAssertFalse(frame.safety.paused, file: file, line: line)
            XCTAssertNil(frame.safety.notice, file: file, line: line)
            XCTAssertNotNil(prop(PropKeys.figure, in: frame), file: file, line: line)
        }
    }

    func testLoopScriptFinishesTheLevelLegally() {
        let script = ScriptedPlayer.script(for: .loop, area: twoByTwo)
        let frames = ScriptRunner.run(script, level: .loop, area: twoByTwo)
        assertLegal(frames)
        XCTAssertEqual(frames.last?.completed, true)
        XCTAssertEqual(changes(frames.map(\.objective)), [.putDownLantern, .findLantern, .wander])
        XCTAssertEqual(changes(frames.map(\.message)).compactMap { $0 }, [.levelComplete])
        XCTAssertEqual(doorCounts(in: frames), [1])
        XCTAssertEqual(count(.putDown, in: frames), 1)
        XCTAssertEqual(count(.success, in: frames), 1)
    }

    func testFlipScriptFinishesTheLevelLegally() {
        let script = ScriptedPlayer.script(for: .flip, area: twoByTwo)
        let frames = ScriptRunner.run(script, level: .flip, area: twoByTwo)
        assertLegal(frames)
        XCTAssertEqual(frames.last?.completed, true)
        // Refused once, then the objective says which way to go and, once through the door, to try again.
        XCTAssertEqual(changes(frames.map(\.objective)), [.pickUpKey, .openLock, .passMirror, .retryLock, .wander])
        XCTAssertEqual(changes(frames.map(\.message)).compactMap { $0 }, [.levelComplete])
        XCTAssertEqual(count(.refuse, in: frames), 1)
        XCTAssertEqual(count(.pickUp, in: frames), 1)
        XCTAssertEqual(doorCounts(in: frames), [1])
    }

    func testBentScriptFinishesTheLevelLegally() {
        let script = ScriptedPlayer.script(for: .bent, area: bentArea)
        let frames = ScriptRunner.run(script, level: .bent, area: bentArea)
        assertLegal(frames)
        XCTAssertEqual(frames.last?.completed, true)
        let expected: [Objective] = [0, 1, 2, 3, 4, 5].map { Objective.circlePillar(doors: $0) }
            + [.findBeacon, .returnHome, .wander]
        XCTAssertEqual(changes(frames.map(\.objective)), expected)
        XCTAssertEqual(changes(frames.map(\.message)).compactMap { $0 }, [.fourTurnsNotHome, .fiveDoorsHome, .levelComplete])
        XCTAssertEqual(showings(of: .fourTurnsNotHome, in: frames), 1)
        let doors = doorCounts(in: frames)
        XCTAssertEqual(doors, Array(1...doors.count), "door cues should count up one at a time")
        XCTAssertGreaterThanOrEqual(doors.count, 5)
        XCTAssertEqual(count(.success, in: frames), 2, "part A and the level both sound a success")
    }
}
