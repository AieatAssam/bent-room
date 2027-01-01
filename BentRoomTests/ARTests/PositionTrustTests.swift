import BentAR
import BentWorld
import XCTest

final class PositionTrustTests: XCTestCase {
    private func sample(_ x: Double, _ y: Double = 1, height: Double = 1.4, time: Double = 0,
                        tracking: TrackingQuality = .normal) -> PoseSample {
        PoseSample(position: Vec2(x, y), height: height, time: time, tracking: tracking)
    }

    // MARK: Height

    func testAVerticalJumpOfThirtyFiveCentimetresIsAJumpWithNoMoveAcrossTheFloor() {
        var trust = PositionTrust()
        XCTAssertEqual(trust.judge(sample(1, height: 1.4)), .trusted)
        XCTAssertEqual(trust.judge(sample(1, height: 1.05, time: 1 / 60)), .jumped)
        XCTAssertTrue(trust.needsRecheck)
    }

    func testAVerticalMoveOfTwentyCentimetresIsNotAJump() {
        var trust = PositionTrust()
        _ = trust.judge(sample(1, height: 1.4))
        XCTAssertEqual(trust.judge(sample(1, height: 1.2, time: 1 / 60)), .trusted)
    }

    func testPlanAndHeightTogetherAreOneDistance() {
        // 0.2 m across and 0.2 m up is 0.283 m: within the limit.
        let near = sample(1.2, height: 1.6).distance(to: sample(1, height: 1.4))
        XCTAssertEqual(near, (0.08 as Double).squareRoot(), accuracy: 1e-12)
        var trust = PositionTrust()
        _ = trust.judge(sample(1, height: 1.4))
        XCTAssertEqual(trust.judge(sample(1.2, height: 1.6, time: 1 / 60)), .trusted)
        // 0.22 m across and 0.22 m up is 0.311 m: a jump.
        var other = PositionTrust()
        _ = other.judge(sample(1, height: 1.4))
        XCTAssertEqual(other.judge(sample(1.22, height: 1.62, time: 1 / 60)), .jumped)
    }

    // MARK: Latch

    func testEverySampleIsLatchedUntilTheSpaceIsConfirmed() {
        var trust = PositionTrust()
        _ = trust.judge(sample(1))
        XCTAssertEqual(trust.judge(sample(2, time: 1 / 60)), .jumped)
        XCTAssertEqual(trust.judge(sample(2, time: 2 / 60)), .latched)
        XCTAssertEqual(trust.judge(sample(2, time: 3 / 60, tracking: .lost(.limited))), .latched)
        trust.confirm()
        XCTAssertEqual(trust.judge(sample(2, time: 4 / 60)), .trusted, "the next sample is the new baseline")
    }

    func testConfirmingWhileTrackingIsLostStillHoldsTheWalkAfterItReturns() {
        var trust = PositionTrust()
        _ = trust.judge(sample(1))
        _ = trust.judge(sample(2, time: 1 / 60))
        trust.confirm()
        XCTAssertEqual(trust.judge(sample(2, time: 2 / 60, tracking: .lost(.limited))), .lost(.limited))
        XCTAssertEqual(trust.judge(sample(2, time: 3 / 60)), .held(.limited))
    }

    // MARK: Carried samples

    func testACarriedSampleJudgesTheFirstSampleOfTheNextLevel() {
        var trust = PositionTrust(carrying: sample(-0.9, 0.6))
        XCTAssertEqual(trust.judge(sample(0.8, 0.6, time: 1 / 60)), .jumped, "1.7 m in one frame")
    }

    func testACarriedSampleWithNoJumpIsTrusted() {
        var trust = PositionTrust(carrying: sample(1, 1))
        XCTAssertEqual(trust.judge(sample(1.1, 1, time: 1 / 60)), .trusted)
    }

    // MARK: Hold

    func testTheWalkWaitsOneSecondAfterTrackingReturns() {
        var trust = PositionTrust()
        _ = trust.judge(sample(1))
        XCTAssertEqual(trust.judge(sample(1, time: 1, tracking: .lost(.limited))), .lost(.limited))
        XCTAssertEqual(trust.judge(sample(1, time: 2)), .held(.limited))
        XCTAssertEqual(trust.judge(sample(1, time: 2.9)), .held(.limited))
        XCTAssertEqual(trust.judge(sample(1, time: 3)), .trusted)
    }

    func testTheHoldRepeatsTheReasonThatWasLostLast() {
        for loss in TrackingLoss.allCases {
            var trust = PositionTrust()
            _ = trust.judge(sample(1))
            XCTAssertEqual(trust.judge(sample(1, time: 1, tracking: .lost(.limited))), .lost(.limited))
            XCTAssertEqual(trust.judge(sample(1, time: 1.5, tracking: .lost(loss))), .lost(loss))
            XCTAssertEqual(trust.judge(sample(1, time: 2)), .held(loss))
            XCTAssertEqual(trust.judge(sample(1, time: 2.9)), .held(loss))
            XCTAssertEqual(trust.judge(sample(1, time: 3)), .trusted)
        }
    }

    // MARK: Slopes

    /// A 15% slope is steep for a path. Over the whole walk the height changes by 2.25 m, far over the jump limit,
    /// but never by more than a few millimetres between two samples.
    func testWalkingUpAndDownASteepSlopeIsNeverAJump() {
        var trust = PositionTrust()
        for frame in 0...1800 {
            let walked = Double(frame) / 60
            let uphill = walked <= 15 ? walked : 30 - walked
            let sample = sample(uphill, height: 1.4 + 0.15 * uphill, time: Double(frame) / 60)
            XCTAssertEqual(trust.judge(sample), .trusted, "\(walked) m walked")
        }
    }

    // MARK: Losses

    func testTheLastTrustedSampleSurvivesALoss() {
        var trust = PositionTrust()
        _ = trust.judge(sample(1))
        _ = trust.judge(sample(1.1, time: 1 / 60, tracking: .lost(.limited)))
        XCTAssertEqual(trust.last?.position, Vec2(1, 1))
    }
}
