import BentAR
import BentLevels
import BentUI
import BentWorld
import XCTest

final class ScriptedWalkTests: XCTestCase {
    func testTheLevelIsReadFromTheLaunchArguments() {
        XCTAssertEqual(ScriptedWalk.level(arguments: ["app", "-scriptedWalk", "bent"]), .bent)
        XCTAssertEqual(ScriptedWalk.level(arguments: ["-scriptedWalk", "flip"]), .flip)
        XCTAssertNil(ScriptedWalk.level(arguments: ["-scriptedWalk", "maze"]))
        XCTAssertNil(ScriptedWalk.level(arguments: ["-scriptedWalk"]))
        XCTAssertNil(ScriptedWalk.level(arguments: []))
    }

    func testSamplesAreAtSixtyAPerSecondFromZero() {
        let walk = ScriptedWalk(level: .loop)
        for (index, pose) in walk.poses.enumerated() {
            XCTAssertEqual(pose.time, Double(index) / 60, accuracy: 1e-9)
        }
    }

    func testThePlayerHoldsStillAtTheStartAndTheEnd() {
        let walk = ScriptedWalk(level: .loop)
        let start = walk.poses[0].planPosition
        let held = walk.poses.prefix { $0.planPosition == start }.count
        XCTAssertGreaterThanOrEqual(held, 90, "1.5 s at the start")
        let end = walk.poses.last!.planPosition
        let finalHold = walk.poses.reversed().prefix { $0.planPosition == end }.count
        XCTAssertGreaterThanOrEqual(finalHold, 150, "2.5 s at the end")
    }

    func testThePhoneIsHeldAtEyeHeightAndTippedDown() {
        let walk = ScriptedWalk(level: .bent)
        let pose = walk.poses[0]
        XCTAssertEqual(pose.cameraToDevice.columns[3].y, 1.45, accuracy: 1e-5)
        // The forward direction points down, 20 degrees below the horizontal, so the floor is in view.
        let forward = pose.cameraToDevice.columns[2] * -1
        XCTAssertEqual(Double(-forward.y), sin(20 * Double.pi / 180), accuracy: 1e-4)
    }

    func testTheHeadingTurnsAtNoMoreThanTheEasedPeakRate() {
        for level in LevelKind.allCases {
            let walk = ScriptedWalk(level: level)
            let headings = walk.poses.map { walk.space.heading($0) }
            for (a, b) in zip(headings, headings.dropFirst()) {
                let turn = atan2(a.cross(b), a.dot(b))
                XCTAssertLessThanOrEqual(abs(turn), 1.5 * Double.pi / 60 + 1e-6, "\(level) turns faster than the eased peak")
            }
        }
    }

    func testEveryTapStaysOnItsOwnSample() {
        for level in LevelKind.allCases {
            let walk = ScriptedWalk(level: level)
            let area = walk.space.area
            let script = ScriptedPlayer.script(for: level, area: area)
            let scripted = script.flatMap(\.actions)
            let timed = walk.poses.indices.flatMap { walk.actions(at: $0) }
            XCTAssertEqual(timed, scripted, "\(level)")
        }
    }
}
