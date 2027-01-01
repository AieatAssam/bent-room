import BentAR
import BentWorld
import Foundation
import XCTest

final class SmoothedHeadingTests: XCTestCase {
    private func direction(_ degrees: Double) -> Vec2 {
        Vec2(cos(degrees * .pi / 180), sin(degrees * .pi / 180))
    }

    /// The angle from `a` to `b`, in degrees, without its sign.
    private func apart(_ a: Vec2, _ b: Vec2) -> Double {
        abs(atan2(a.cross(b), a.dot(b))) * 180 / .pi
    }

    func testTheFirstHeadingIsTakenAsItIs() {
        var smoothed = SmoothedHeading()
        XCTAssertNil(smoothed.value)
        smoothed.update(direction(70), at: 12)
        XCTAssertEqual(smoothed.value, direction(70))
    }

    func testATurnIsFollowedTheShortWayRoundAndCaughtUpWithInHalfASecond() throws {
        // Across the seam at 180 degrees, where averaging two angles would swing through east.
        var smoothed = SmoothedHeading()
        smoothed.update(direction(170), at: 0)
        for frame in 1...30 {
            smoothed.update(direction(-170), at: Double(frame) / 60)
            XCTAssertLessThanOrEqual(apart(try XCTUnwrap(smoothed.value), direction(180)), 10.001)
        }
        XCTAssertLessThan(apart(try XCTUnwrap(smoothed.value), direction(-170)), 0.2)
    }

    func testAnAboutTurnInOneFrameStaysAUnitDirection() throws {
        var smoothed = SmoothedHeading()
        smoothed.update(direction(0), at: 0)
        for frame in 1...60 {
            smoothed.update(direction(180), at: Double(frame) / 60)
            XCTAssertEqual(try XCTUnwrap(smoothed.value).length, 1, accuracy: 1e-12)
        }
        XCTAssertLessThan(apart(try XCTUnwrap(smoothed.value), direction(180)), 0.1)
    }

    func testTheTrembleOfAHandIsMuchSmallerAfterwards() throws {
        // Hand tremble is about 10 Hz.
        var smoothed = SmoothedHeading()
        var largest = 0.0
        for frame in 0...180 {
            let time = Double(frame) / 60
            smoothed.update(direction(90 + 2 * sin(2 * .pi * 10 * time)), at: time)
            if time > 1 { largest = max(largest, apart(try XCTUnwrap(smoothed.value), direction(90))) }
        }
        XCTAssertLessThan(largest, 0.5, "two degrees of tremble become less than half a degree")
    }
}
