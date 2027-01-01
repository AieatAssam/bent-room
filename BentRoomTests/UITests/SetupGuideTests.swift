import BentAR
import BentLevels
import Foundation
import BentUI
import BentWorld
import XCTest

final class SetupGuideTests: XCTestCase {
    /// The walk round a square of side `side`, starting at `corner`, first along `axis` and then turning
    /// left. Samples are 2 cm apart, and the phone is held at chest height throughout.
    private func walkRound(corner: Vec2, axis: Vec2, side: Double, time startTime: Double = 0) -> [PoseFrame] {
        let across = Vec2(-axis.y, axis.x)
        let corners = [corner, corner + axis * side, corner + axis * side + across * side, corner + across * side, corner]
        return walk(through: corners, speed: 0.4, startTime: startTime)
    }

    func testAWalkRoundAClearSpaceInATurnedDeviceFrameGivesAPlaySpaceWhereTheCameraIs() throws {
        // A clear 3 by 3 metre space whose sides run 30 degrees off the device's axes and start away from the origin.
        let corner = Vec2(2, -1)
        let axis = Vec2(cos(Double.pi / 6), sin(Double.pi / 6))
        var guide = SetupGuide(level: .loop)
        let poses = walkRound(corner: corner, axis: axis, side: 3)
        guide.update(poses[0], planes: floorPlane)
        guide.markCorner()
        for pose in poses.dropFirst() { guide.update(pose, planes: floorPlane) }
        guide.finishWalk()
        XCTAssertNotNil(guide.gridCamera, "the grid is drawn once the walk makes two sides")
        guide.confirm()
        let space = try XCTUnwrap(guide.ready)
        // The walk started at the corner, so the corner is the play area's origin, at the camera's own height.
        let atCorner = space.cameraToPlay(poses[0]).transformPoint(.zero)
        assertVector(atCorner, SIMD3(0, 1.4, 0), accuracy: 1e-2)
        // The centre of the space, 1.5 m along each side, is the centre of the play area.
        let middle = corner + axis * 1.5 + Vec2(-axis.y, axis.x) * 1.5
        let centre = space.cameraToPlay(cameraAt(middle)).transformPoint(.zero)
        assertVector(centre, SIMD3(1.5, 1.4, -1.5), accuracy: 2e-2)
        // A point 1 metre along the first side is 1 metre along x, a point 2 metres into the second is 2 metres along -z.
        let east = space.cameraToPlay(cameraAt(corner + axis * 1)).transformPoint(.zero)
        assertVector(east, SIMD3(1, 1.4, 0), accuracy: 2e-2)
        let north = space.cameraToPlay(cameraAt(corner + Vec2(-axis.y, axis.x) * 2)).transformPoint(.zero)
        assertVector(north, SIMD3(0, 1.4, -2), accuracy: 2e-2)
    }

    func testAFloorFoundDuringTheWalkIsFrozenAtConfirm() throws {
        var guide = SetupGuide(level: .loop)
        let poses = walkRound(corner: Vec2(0, 0), axis: Vec2(1, 0), side: 3)
        guide.update(poses[0], planes: [])
        guide.markCorner()
        // Half way round, ARKit finds a floor 0.2 m up: 1.2 m below the camera, in range.
        let half = poses.count / 2
        for pose in poses[1..<half] { guide.update(pose, planes: []) }
        for pose in poses[half...] { guide.update(pose, planes: [HorizontalPlane(height: 0.2, area: 9)]) }
        guide.finishWalk()
        guide.confirm()
        XCTAssertEqual(try XCTUnwrap(guide.ready).floorHeight, 0.2, accuracy: 1e-6)
        // A larger floor found after confirming does not move the rooms under the walking player.
        guide.update(cameraAt(Vec2(1, 1)), planes: [HorizontalPlane(height: 0, area: 40)])
        XCTAssertEqual(try XCTUnwrap(guide.ready).floorHeight, 0.2, accuracy: 1e-6)
    }

    func testTrackingLossWithoutAJumpKeepsTheWalk() {
        var guide = SetupGuide(level: .loop)
        let poses = walkRound(corner: Vec2(0, 0), axis: Vec2(1, 0), side: 3)
        guide.update(poses[0], planes: [])
        guide.markCorner()
        let lost = poses.count / 3
        for pose in poses[1..<lost] { guide.update(pose, planes: []) }
        // Tracking is limited for a few frames, while the phone stays where it was.
        for pose in poses[lost..<(lost + 10)] { guide.update(retracked(pose, .lost(.limited)), planes: []) }
        for pose in poses[(lost + 10)...] { guide.update(pose, planes: []) }
        guide.finishWalk()
        XCTAssertNil(guide.problem)
        XCTAssertNotNil(guide.gridCamera)
    }

    func testAJumpAfterTrackingReturnsStartsTheWalkAgain() {
        var guide = SetupGuide(level: .loop)
        let poses = walkRound(corner: Vec2(0, 0), axis: Vec2(1, 0), side: 3)
        guide.update(poses[0], planes: [])
        guide.markCorner()
        for pose in poses[1..<100] { guide.update(pose, planes: []) }
        guide.update(retracked(poses[100], .lost(.limited)), planes: [])
        // Tracking returns 0.5 m away from where it was lost.
        guide.update(cameraAt(poses[100].planPosition + Vec2(0.5, 0)), planes: [])
        XCTAssertEqual(guide.state, .standAtCorner)
        XCTAssertEqual(guide.problem, .lostTrack)
    }

    func testAJumpAfterTheGridIsDrawnStartsTheSetupAgain() {
        var guide = SetupGuide(level: .loop)
        let poses = walkRound(corner: Vec2(0, 0), axis: Vec2(1, 0), side: 3)
        guide.update(poses[0], planes: [])
        guide.markCorner()
        for pose in poses.dropFirst() { guide.update(pose, planes: []) }
        guide.finishWalk()
        guard case .confirmGrid = guide.state else {
            return XCTFail("expected the grid to be drawn, got \(guide.state)")
        }
        // Tracking jumps 0.5 m while the grid is on the screen: the grid no longer matches the room.
        guide.update(cameraAt(poses.last!.planPosition + Vec2(0.5, 0)), planes: [])
        XCTAssertEqual(guide.state, .standAtCorner)
        XCTAssertEqual(guide.problem, .lostTrack)
        XCTAssertNil(guide.gridCamera)
    }

    func testAVerticalJumpAfterTheGridIsDrawnStartsTheSetupAgain() {
        var guide = SetupGuide(level: .loop)
        let poses = walkRound(corner: Vec2(0, 0), axis: Vec2(1, 0), side: 3)
        guide.update(poses[0], planes: [])
        guide.markCorner()
        for pose in poses.dropFirst() { guide.update(pose, planes: []) }
        guide.finishWalk()
        // The phone stays over the same plan point, but tracking drops it 0.4 m: a vertical jump.
        let plan = poses.last!.planPosition
        guide.update(PoseFrame(time: 0, cameraToDevice: .translation(SIMD3(Float(plan.x), 1.0, Float(-plan.y))),
                               tracking: .normal),
                     planes: [])
        XCTAssertEqual(guide.state, .standAtCorner)
        XCTAssertEqual(guide.problem, .lostTrack)
    }

    func testTheConfirmedSpaceCarriesItsLastTrustedPositionIntoPlay() throws {
        var guide = SetupGuide(level: .loop)
        let poses = walkRound(corner: Vec2(2, -1), axis: Vec2(1, 0), side: 3)
        guide.update(poses[0], planes: floorPlane)
        guide.markCorner()
        for pose in poses.dropFirst() { guide.update(pose, planes: floorPlane) }
        guide.finishWalk()
        guide.confirm()
        let space = try XCTUnwrap(guide.ready)
        var trust = try XCTUnwrap(guide.readyTrust)
        let last = try XCTUnwrap(trust.last)
        let expected = space.frame.toPlayArea(poses.last!.planPosition)
        XCTAssertEqual(last.position.x, expected.x, accuracy: 1e-9)
        XCTAssertEqual(last.position.y, expected.y, accuracy: 1e-9)
        // The first sample of the level is judged against that position: half a metre away is a jump.
        let far = PoseSample(position: expected + Vec2(0.5, 0), height: last.height, time: last.time + 1 / 60,
                             tracking: .normal)
        XCTAssertEqual(trust.judge(far), .jumped)
    }

    func testAWalkThatMakesOneSideStartsAgainFromTheCorner() {
        var guide = SetupGuide(level: .loop)
        let line = walk(from: Vec2(0, 0), to: Vec2(2, 0), speed: 0.4)
        guide.update(line[0], planes: [])
        guide.markCorner()
        for pose in line.dropFirst() { guide.update(pose, planes: []) }
        guide.finishWalk()
        XCTAssertEqual(guide.state, .standAtCorner)
        XCTAssertEqual(guide.problem, .needsTwoSides)
    }

    func testMarkingAndFinishingAreIgnoredWhileTrackingIsLost() {
        var guide = SetupGuide(level: .loop)
        let poses = walkRound(corner: Vec2(0, 0), axis: Vec2(1, 0), side: 3)
        guide.update(retracked(poses[0], .lost(.limited)), planes: [])
        guide.markCorner()
        XCTAssertEqual(guide.state, .standAtCorner, "no corner is marked without good tracking")
        guide.update(poses[0], planes: [])
        guide.markCorner()
        for pose in poses.dropFirst() { guide.update(pose, planes: []) }
        guide.update(retracked(poses.last!, .lost(.unavailable)), planes: [])
        guide.finishWalk()
        guard case .walkingEdge = guide.state else {
            return XCTFail("the walk is not finished while tracking is lost, got \(guide.state)")
        }
    }

    func testASpaceTooSmallOffersTheLevelsThatFit() {
        var guide = SetupGuide(level: .bent)
        let poses = walkRound(corner: Vec2(0, 0), axis: Vec2(1, 0), side: 2.2)
        guide.update(poses[0], planes: [])
        guide.markCorner()
        for pose in poses.dropFirst() { guide.update(pose, planes: []) }
        guide.finishWalk()
        guard case .tooSmall(let available, _) = guide.state else {
            return XCTFail("expected the space to be too small, got \(guide.state)")
        }
        XCTAssertEqual(available.map(\.level), [.loop, .flip])
        guide.choose(.loop)
        XCTAssertNotNil(guide.gridCamera)
    }

    func testMeasuringAgainForgetsTheSpace() throws {
        var guide = SetupGuide(level: .loop)
        let poses = walkRound(corner: Vec2(0, 0), axis: Vec2(1, 0), side: 3)
        guide.update(poses[0], planes: floorPlane)
        guide.markCorner()
        for pose in poses.dropFirst() { guide.update(pose, planes: floorPlane) }
        guide.finishWalk()
        guide.confirm()
        XCTAssertNotNil(guide.ready)
        guide.measureAgain()
        XCTAssertEqual(guide.state, .standAtCorner)
        XCTAssertNil(guide.ready)
    }

    /// A floor plane at the height the walks are held at, with room for any grid.
    private var floorPlane: [HorizontalPlane] { [HorizontalPlane(height: 0, area: 9)] }

    func testTheGridCannotBeConfirmedUntilAFloorPlaneIsFound() {
        var guide = SetupGuide(level: .loop)
        let poses = walkRound(corner: Vec2(0, 0), axis: Vec2(1, 0), side: 3)
        guide.update(poses[0], planes: [])
        guide.markCorner()
        for pose in poses.dropFirst() { guide.update(pose, planes: []) }
        guide.finishWalk()
        guard case .confirmGrid = guide.state else {
            return XCTFail("expected the grid to be drawn, got \(guide.state)")
        }
        XCTAssertFalse(guide.canConfirm, "the corner's height is a guess until a plane is seen")
        guide.confirm()
        guard case .confirmGrid = guide.state else {
            return XCTFail("the grid was confirmed without a floor plane, got \(guide.state)")
        }
        XCTAssertNil(guide.ready)
    }

    func testOnceAFloorPlaneIsFoundTheGridCanBeConfirmed() throws {
        var guide = SetupGuide(level: .loop)
        let poses = walkRound(corner: Vec2(0, 0), axis: Vec2(1, 0), side: 3)
        guide.update(poses[0], planes: [])
        guide.markCorner()
        for pose in poses.dropFirst() { guide.update(pose, planes: floorPlane) }
        guide.finishWalk()
        XCTAssertTrue(guide.canConfirm)
        guide.confirm()
        _ = try XCTUnwrap(guide.ready)
    }

    /// The pose of a camera held at chest height over `plan`, facing north.
    private func cameraAt(_ plan: Vec2) -> PoseFrame {
        PoseFrame(time: 0, cameraToDevice: .translation(SIMD3(Float(plan.x), 1.4, Float(-plan.y))), tracking: .normal)
    }

    /// The same pose with a different tracking quality.
    private func retracked(_ pose: PoseFrame, _ tracking: TrackingQuality) -> PoseFrame {
        PoseFrame(time: pose.time, cameraToDevice: pose.cameraToDevice, tracking: tracking)
    }
}
