import BentAR
import BentLevels
import BentUI
import BentWorld
import Foundation
import XCTest

final class SetupGuideTests: XCTestCase {
    private let floorPlane = [HorizontalPlane(height: 0, area: 9)]

    /// The square that would be placed now.
    private func placedNow(_ guide: SetupGuide) -> PlacedSquare? {
        var guide = guide
        guide.place()
        guard case .placed(let square) = guide.state else { return nil }
        return square
    }

    /// A guide for `level` with its square placed from `plan`, facing north, at time 0.
    private func placedGuide(level: LevelKind = .loop, at plan: Vec2 = .zero, height: Float = 1.3,
                             planes: [HorizontalPlane] = []) -> SetupGuide {
        var guide = SetupGuide(level: level)
        guide.update(cameraPose(plan, time: 0, height: height), planes: planes)
        guide.place()
        return guide
    }

    /// How high the camera is drawn above the square.
    private func drawnHeight(_ guide: SetupGuide) throws -> Float {
        try XCTUnwrap(guide.gridCamera).cameraToPlay.transformPoint(.zero).y
    }

    // MARK: The plan

    func testThePlayAreaLiesAheadOfWhereThePlayerStoodAndFaced() throws {
        for degrees in [90.0, 30, 200] {
            let angle = degrees * .pi / 180
            let ahead = Vec2(cos(angle), sin(angle))
            let right = Vec2(sin(angle), -cos(angle))
            let stood = Vec2(2, -1)
            var guide = SetupGuide(level: .bent)
            guide.update(cameraPose(stood, time: 0, height: 1.3, heading: angle), planes: [])
            guide.place()
            let space = try XCTUnwrap(guide.confirm()).space
            // The player is at the middle of the near edge, 1.3 m up, and the far right corner is a side ahead.
            // Bent starts at its 2.7 m square.
            let atPlayer = space.cameraToPlay(cameraPose(stood, time: 0, height: 1.3)).transformPoint(.zero)
            assertVector(atPlayer, SIMD3(1.35, 1.3, 0), accuracy: 1e-4)
            let farRight = stood + ahead * 2.7 + right * 1.35
            let atCorner = space.cameraToPlay(cameraPose(farRight, time: 0, height: 1.3)).transformPoint(.zero)
            assertVector(atCorner, SIMD3(2.7, 1.3, -2.7), accuracy: 1e-4)
        }
    }

    func testTheHeadingIsSteadyThroughStraightDownAndATremblingHand() throws {
        // The device tips from level to straight down and 10 degrees past it, as a player does who looks at the
        // ground before their feet, while the hand trembles by half a degree each way.
        var guide = SetupGuide(level: .loop)
        let facing = 0.7
        for frame in 0...200 {
            let tilt = min(Double(frame) * 0.5, 100) * .pi / 180
            let tremble = (frame.isMultiple(of: 2) ? 0.5 : -0.5) * .pi / 180
            guide.update(cameraPose(.zero, time: Double(frame) / 60, heading: facing + tremble, tiltDown: tilt + tremble),
                         planes: [])
            let axis = try XCTUnwrap(placedNow(guide)).axisV
            let off = atan2(axis.cross(Vec2(cos(facing), sin(facing))), axis.dot(Vec2(cos(facing), sin(facing))))
            XCTAssertLessThan(abs(off) * 180 / .pi, 0.6, "frame \(frame)")
        }
    }

    func testAWrongGroundHeightMovesTheDrawingAndNotThePlan() throws {
        let heights: [Float] = [0.4, 0, -0.5]
        let spaces = try heights.map { height in
            var guide = placedGuide(at: Vec2(1, 2), planes: [HorizontalPlane(height: height, area: 4)])
            XCTAssertEqual(try drawnHeight(guide), 1.3 - height, accuracy: 1e-5)
            return try XCTUnwrap(guide.confirm()).space
        }
        for space in spaces {
            XCTAssertEqual(space.area, spaces[0].area)
            XCTAssertEqual(space.frame, spaces[0].frame)
        }
    }

    // MARK: The ground's height

    func testWithNoPlaneTheGroundFollowsTheDeviceUntilTheSquareIsPlaced() throws {
        var guide = SetupGuide(level: .loop)
        for (frame, height) in [Float(1.3), 1.5, 1.1].enumerated() {
            guide.update(cameraPose(.zero, time: Double(frame) / 60, height: height), planes: [])
            XCTAssertEqual(try drawnHeight(guide), 1.3, accuracy: 1e-5)
        }
        guide.place()
        guide.update(cameraPose(.zero, time: 1, height: 1.3), planes: [])
        XCTAssertEqual(try drawnHeight(guide), 1.5, accuracy: 1e-5, "lifting the device no longer lifts the square")
        XCTAssertNotNil(guide.confirm(), "nothing waits for a plane")
    }

    func testAPlaneFoundAfterPlacingReplacesTheGuess() throws {
        var guide = placedGuide(height: 1.5)
        guide.update(cameraPose(.zero, time: 1, height: 1.5), planes: floorPlane)
        let space = try XCTUnwrap(guide.confirm()).space
        XCTAssertEqual(space.floorHeight, 0, accuracy: 1e-6)
    }

    func testMoveItLetsTheGroundFollowTheDeviceAgain() throws {
        var guide = placedGuide(height: 1.3)
        guide.update(cameraPose(.zero, time: 1, height: 1.6), planes: [])
        guide.moveIt()
        XCTAssertEqual(try drawnHeight(guide), 1.3, accuracy: 1e-5)
    }

    // MARK: Jumps

    /// Feeds poses, and returns whether the square is still placed after them.
    private func staysPlaced(_ guide: inout SetupGuide, _ poses: [PoseFrame]) -> Bool {
        for pose in poses { guide.update(pose, planes: []) }
        return guide.state != .aiming
    }

    func testAJumpAfterPlacingGoesBackToAimingWithItsReasonUntilTheNextPlacing() {
        let jumps = [cameraPose(Vec2(0.5, 0), time: 1, height: 1.3), cameraPose(.zero, time: 1, height: 0.9)]
        for jump in jumps {
            var guide = placedGuide()
            XCTAssertFalse(staysPlaced(&guide, [jump]))
            XCTAssertTrue(guide.trackingJumped)
            guide.update(jump, planes: [])
            XCTAssertTrue(guide.trackingJumped, "the reason stays while the player aims")
            guide.place()
            XCTAssertFalse(guide.trackingJumped)
        }
    }

    func testNothingCanBeLostBeforePlacing() {
        var guide = SetupGuide(level: .loop)
        guide.update(cameraPose(.zero, time: 0), planes: [])
        guide.update(cameraPose(Vec2(3, 0), time: 1), planes: [])
        XCTAssertFalse(guide.trackingJumped)
        guide.place()
        XCTAssertTrue(staysPlaced(&guide, [cameraPose(Vec2(3.1, 0), time: 2)]))
    }

    func testWalkingThroughASecondOfLimitedTrackingIsNotAJump() {
        for loss in [TrackingLoss.tooPlain, .tooFast, .starting, .limited] {
            var guide = placedGuide(height: 1.4)
            let through = walk(from: .zero, to: Vec2(1.2, 0), speed: 1.2, startTime: 1, tracking: .lost(loss))
            XCTAssertTrue(staysPlaced(&guide, through + [cameraPose(Vec2(1.22, 0), time: 2.1)]), "\(loss)")
        }
    }

    func testAJumpBetweenTwoLimitedPosesIsAJump() {
        var guide = placedGuide(height: 1.4)
        XCTAssertFalse(staysPlaced(&guide, [cameraPose(.zero, time: 1, tracking: .lost(.limited)),
                                            cameraPose(Vec2(0.4, 0), time: 2, tracking: .lost(.limited))]))
    }

    func testAcrossRelocalisingOrNoPoseTheLastTrustedPositionCounts() {
        for loss in [TrackingLoss.relocalising, .unavailable] {
            // The positions reported meanwhile are not the player's, however far off they are.
            let gap = [cameraPose(Vec2(5, 5), time: 1, tracking: .lost(loss)), cameraPose(Vec2(-5, 5), time: 2, tracking: .lost(loss))]
            var same = placedGuide(height: 1.4)
            XCTAssertTrue(staysPlaced(&same, gap + [cameraPose(Vec2(0.2, 0), time: 3)]), "\(loss), back where it was")
            var moved = placedGuide(height: 1.4)
            XCTAssertFalse(staysPlaced(&moved, gap + [cameraPose(Vec2(0.4, 0), time: 3)]), "\(loss), back elsewhere")
        }
    }

    func testWalkingUpAndDownASteepSlopeAfterPlacingIsNeverAJump() {
        // 15 m up a 15% slope and 15 m down again, as the height drifts by more than two metres.
        var guide = placedGuide(height: 1.4)
        let slope = walk(through: [.zero, Vec2(0, 15), .zero], speed: 1, startTime: 1).map { pose -> PoseFrame in
            let rise = Float(0.15 * pose.planPosition.y)
            return PoseFrame(time: pose.time, cameraToDevice: .translation(SIMD3(0, rise, 0)) * pose.cameraToDevice,
                             tracking: pose.tracking)
        }
        XCTAssertTrue(staysPlaced(&guide, slope))
    }

    // MARK: Confirming

    func testPlacingAndConfirmingWaitForGoodTracking() {
        var guide = SetupGuide(level: .loop)
        guide.update(cameraPose(.zero, time: 0, tracking: .lost(.tooPlain)), planes: [])
        guide.place()
        XCTAssertEqual(guide.state, .aiming)
        guide.update(cameraPose(.zero, time: 1), planes: [])
        guide.place()
        guide.update(cameraPose(.zero, time: 2, tracking: .lost(.tooPlain)), planes: [])
        XCTAssertNil(guide.confirm())
        guide.update(cameraPose(.zero, time: 3), planes: [])
        XCTAssertNotNil(guide.confirm())
    }

    func testTheConfirmedSpaceCarriesItsLastTrustedPositionIntoPlay() throws {
        var guide = placedGuide(at: Vec2(2, -1), height: 1.4)
        let walked = walk(from: Vec2(2, -1), to: Vec2(2.5, 0), speed: 1, startTime: 1)
        XCTAssertTrue(staysPlaced(&guide, walked))
        let confirmation = try XCTUnwrap(guide.confirm())
        var trust = confirmation.trust
        let last = try XCTUnwrap(trust.last)
        let expected = confirmation.space.frame.toPlayArea(walked.last!.planPosition)
        XCTAssertEqual((last.position - expected).length, 0, accuracy: 1e-9)
        // The first sample of the level is judged against that position: half a metre away is a jump.
        let far = PoseSample(position: expected + Vec2(0.5, 0), height: last.height, time: last.time + 1 / 60,
                             tracking: .normal)
        XCTAssertEqual(trust.judge(far), .jumped)
    }

    // MARK: A kept square

    func testAKeptSquareIsNotLostToPosesThatWereNeverTrusted() throws {
        var first = placedGuide(height: 1.4)
        let kept = try XCTUnwrap(first.confirm()).kept
        var guide = SetupGuide(level: .flip, kept: kept)
        // The camera comes back with a limited pose, then settles elsewhere in the same world.
        XCTAssertTrue(staysPlaced(&guide, [cameraPose(Vec2(3, 3), time: 50, tracking: .lost(.limited)),
                                           cameraPose(Vec2(1, 1), time: 51)]))
        XCTAssertFalse(staysPlaced(&guide, [cameraPose(Vec2(2, 1), time: 52)]), "from there on a jump is a jump")
    }
}
