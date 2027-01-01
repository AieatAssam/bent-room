#if canImport(CoreVideo) && canImport(CoreGraphics)
import BentUI
import XCTest

final class PassingLineTests: XCTestCase {
    /// Steps the line through pose times from 0 to `end`, every 0.1 s, and returns what shows at each step.
    private func run(_ line: inout PassingLine, from start: Double = 0, to end: Double,
                     blockedAt: (Double) -> Bool = { _ in false }) -> [(time: Double, shown: PassingLine.Line?)] {
        var out: [(Double, PassingLine.Line?)] = []
        var time = start
        while time <= end + 1e-9 {
            line.update(time: time, blocked: blockedAt(time))
            out.append((time, line.visible))
            time += 0.1
        }
        return out
    }

    private func shown(_ steps: [(time: Double, shown: PassingLine.Line?)], at time: Double) -> PassingLine.Line? {
        steps.last { $0.time <= time + 1e-9 }?.shown
    }

    func testLoopShowsFromBehindForFourSecondsThenTheHoldHint() {
        var line = PassingLine([.fromBehind, .holdToPeek])
        let steps = run(&line, to: 10)
        XCTAssertEqual(shown(steps, at: 0), .fromBehind)
        XCTAssertEqual(shown(steps, at: 3.9), .fromBehind)
        XCTAssertEqual(shown(steps, at: 4.1), .holdToPeek, "the hold hint follows at once, never together")
        XCTAssertEqual(shown(steps, at: 8.9), .holdToPeek)
        XCTAssertNil(shown(steps, at: 9.1), "the hold hint is up for five seconds")
    }

    func testOnlyOneLineIsVisibleAtATime() {
        var line = PassingLine([.fromBehind, .holdToPeek])
        let steps = run(&line, to: 10)
        for step in steps {
            XCTAssertTrue(step.shown == nil || step.shown == .fromBehind || step.shown == .holdToPeek)
        }
        let seconds = Double(steps.filter { $0.shown == .fromBehind }.count) / 10
        XCTAssertEqual(seconds, 4, accuracy: 0.15, "four seconds on the screen")
    }

    func testANoticeHidesTheLineAndItsTimeWaits() {
        var line = PassingLine([.fromBehind])
        let steps = run(&line, to: 10, blockedAt: { $0 >= 1.0 && $0 < 5.0 })
        XCTAssertNil(shown(steps, at: 2), "a notice hides the line")
        XCTAssertEqual(shown(steps, at: 5.5), .fromBehind, "the line comes back when the notice clears")
        XCTAssertEqual(shown(steps, at: 7.5), .fromBehind, "the time on the screen before the notice still counts")
        XCTAssertNil(shown(steps, at: 8.5), "one second before and three after: four in all")
    }

    func testALineBlockedFromTheStartStillShowsItsFullTime() {
        var line = PassingLine([.holdToPeek])
        let steps = run(&line, to: 12, blockedAt: { $0 < 3 })
        XCTAssertNil(shown(steps, at: 2.9))
        XCTAssertEqual(shown(steps, at: 3.0), .holdToPeek)
        XCTAssertEqual(shown(steps, at: 7.9), .holdToPeek)
        XCTAssertNil(shown(steps, at: 8.1))
    }

    func testRetiringTheLineRemovesItForGood() {
        var line = PassingLine([.fromBehind, .holdToPeek])
        _ = run(&line, to: 4.5)
        XCTAssertEqual(line.visible, .holdToPeek)
        line.retire(.holdToPeek)
        XCTAssertNil(line.visible, "a retired hint goes at once")
        let steps = run(&line, from: 5, to: 12)
        XCTAssertTrue(steps.allSatisfy { $0.shown == nil }, "and never comes back in this level")
    }

    func testAnEmptyListShowsNothing() {
        var line = PassingLine([])
        let steps = run(&line, to: 3)
        XCTAssertTrue(steps.allSatisfy { $0.shown == nil })
    }
}
#endif
