import BentAR
import BentWorld
import Foundation
import XCTest

final class SpaceFitterTests: XCTestCase {
    /// Points every 5 cm along straight runs through `corners`, each with up to 1 cm of
    /// deterministic jitter, then rotated by `angle` and moved by `offset`.
    private func walk(through corners: [Vec2], angle: Double = 0, offset: Vec2 = .zero) -> [Vec2] {
        var points: [Vec2] = []
        var index = 0
        for (a, b) in zip(corners, corners.dropFirst()) {
            let steps = Int(((b - a).length / 0.05).rounded())
            for k in 0..<steps {
                points.append(a + (b - a) * (Double(k) / Double(steps)) + jitter(index))
                index += 1
            }
        }
        points.append(corners[corners.count - 1] + jitter(index))
        return points.map { rotate($0, by: angle) + offset }
    }

    private func jitter(_ i: Int) -> Vec2 {
        Vec2(Double((i * 7919) % 201 - 100) / 10_000, Double((i * 104_729) % 201 - 100) / 10_000)
    }

    private func rotate(_ p: Vec2, by angle: Double) -> Vec2 {
        Vec2(p.x * cos(angle) - p.y * sin(angle), p.x * sin(angle) + p.y * cos(angle))
    }

    private func assertClose(_ a: Vec2, _ b: Vec2, accuracy: Double,
                             file: StaticString = #filePath, line: UInt = #line) {
        XCTAssertEqual(a.x, b.x, accuracy: accuracy, file: file, line: line)
        XCTAssertEqual(a.y, b.y, accuracy: accuracy, file: file, line: line)
    }

    func testLShapedWalkMeasuresBothSides() throws {
        let path = walk(through: [Vec2(0, 0), Vec2(3, 0), Vec2(3, 2.4)])
        let space = try XCTUnwrap(SpaceFitter.fit(path: path))
        XCTAssertEqual(space.width, 3.0, accuracy: 0.05)
        XCTAssertEqual(space.depth, 2.4, accuracy: 0.05)
        assertClose(space.corner, .zero, accuracy: 0.02)
        assertClose(space.axisU, Vec2(1, 0), accuracy: 0.01)
        assertClose(space.axisV, Vec2(0, 1), accuracy: 0.01)
        XCTAssertGreaterThan(space.axisU.cross(space.axisV), 0)
    }

    func testRotatedAndTranslatedWalkRotatesTheAxes() throws {
        let angle = Double.pi / 6
        let offset = Vec2(5, -2)
        let path = walk(through: [Vec2(0, 0), Vec2(3, 0), Vec2(3, 2.4)], angle: angle, offset: offset)
        let space = try XCTUnwrap(SpaceFitter.fit(path: path))
        XCTAssertEqual(space.width, 3.0, accuracy: 0.05)
        XCTAssertEqual(space.depth, 2.4, accuracy: 0.05)
        assertClose(space.corner, offset, accuracy: 0.02)
        assertClose(space.axisU, rotate(Vec2(1, 0), by: angle), accuracy: 0.02)
        assertClose(space.axisV, rotate(Vec2(0, 1), by: angle), accuracy: 0.02)
    }

    func testRightTurnGivesUnmirroredFrameThatContainsThePath() throws {
        let path = walk(through: [Vec2(0, 0), Vec2(3, 0), Vec2(3, -2.4)])
        let space = try XCTUnwrap(SpaceFitter.fit(path: path))
        XCTAssertGreaterThan(space.axisU.cross(space.axisV), 0)
        // The room lies to the right of the first run, so the first run is the depth.
        XCTAssertEqual(space.width, 2.4, accuracy: 0.05)
        XCTAssertEqual(space.depth, 3.0, accuracy: 0.05)
        for point in path {
            let offset = point - space.corner
            XCTAssertGreaterThanOrEqual(offset.dot(space.axisU), -0.02)
            XCTAssertGreaterThanOrEqual(offset.dot(space.axisV), -0.02)
            XCTAssertLessThanOrEqual(offset.dot(space.axisU), space.width + 0.02)
            XCTAssertLessThanOrEqual(offset.dot(space.axisV), space.depth + 0.02)
        }
    }

    func testFullLoopRoundAllFourSidesWorksInBothDirections() throws {
        let anticlockwise = try XCTUnwrap(SpaceFitter.fit(path: walk(through: [
            Vec2(0, 0), Vec2(3, 0), Vec2(3, 2.4), Vec2(0, 2.4), Vec2(0, 0),
        ])))
        XCTAssertEqual(anticlockwise.width, 3.0, accuracy: 0.05)
        XCTAssertEqual(anticlockwise.depth, 2.4, accuracy: 0.05)

        let clockwise = try XCTUnwrap(SpaceFitter.fit(path: walk(through: [
            Vec2(0, 0), Vec2(0, 2.4), Vec2(3, 2.4), Vec2(3, 0), Vec2(0, 0),
        ])))
        XCTAssertEqual(clockwise.width, 3.0, accuracy: 0.05)
        XCTAssertEqual(clockwise.depth, 2.4, accuracy: 0.05)
        XCTAssertGreaterThan(clockwise.axisU.cross(clockwise.axisV), 0)
    }

    func testTooShortWalkGivesNil() {
        XCTAssertNil(SpaceFitter.fit(path: []))
        XCTAssertNil(SpaceFitter.fit(path: [Vec2(0, 0)]))
        XCTAssertNil(SpaceFitter.fit(path: walk(through: [Vec2(0, 0), Vec2(0.2, 0)])))
        XCTAssertNil(SpaceFitter.fit(path: walk(through: [Vec2(0, 0), Vec2(0.4, 0), Vec2(0.4, 0.3)])))
    }

    /// The phone's positions while the body walks two sides, `a` by `b`, and turns on the spot at the
    /// corner. The phone is held `lead` metres ahead of the body in the direction the body faces. The body
    /// starts facing `startFacing` radians from the first side and turns to walk along it. `turn` is +1
    /// for a left turn, with the room on the left, and -1 for a right turn.
    private func phoneWalk(_ a: Double, _ b: Double, lead: Double, startFacing: Double, turn: Double) -> [Vec2] {
        var points: [Vec2] = []
        var heading = startFacing
        points.append(unit(heading) * lead)
        turnOnSpot(about: .zero, lead: lead, heading: &heading, to: 0, turn: turn, into: &points)
        walkLeg(from: .zero, to: Vec2(a, 0), heading: 0, lead: lead, into: &points)
        turnOnSpot(about: Vec2(a, 0), lead: lead, heading: &heading, to: turn * .pi / 2, turn: turn, into: &points)
        walkLeg(from: Vec2(a, 0), to: Vec2(a, turn * b), heading: turn * .pi / 2, lead: lead, into: &points)
        return points.enumerated().map { $1 + jitter($0) }
    }

    /// Swings the phone round `centre` as the body turns on the spot, in steps of about 2 cm. The body
    /// takes the short way round, unless the two headings are opposite, when it turns as `turn` says.
    private func turnOnSpot(about centre: Vec2, lead: Double, heading: inout Double, to target: Double,
                            turn: Double, into points: inout [Vec2]) {
        var sweep = (target - heading).truncatingRemainder(dividingBy: 2 * .pi)
        if sweep > .pi { sweep -= 2 * .pi }
        if sweep < -.pi { sweep += 2 * .pi }
        if abs(abs(sweep) - .pi) < 1e-9 { sweep = turn * .pi }
        let steps = max(1, Int((abs(sweep) * lead / 0.02).rounded()))
        for step in 1...steps {
            points.append(centre + unit(heading + sweep * Double(step) / Double(steps)) * lead)
        }
        heading += sweep
    }

    /// The phone's positions while the body walks from `start` to `end` facing `heading`, 5 cm apart.
    private func walkLeg(from start: Vec2, to end: Vec2, heading: Double, lead: Double, into points: inout [Vec2]) {
        let steps = Int(((end - start).length / 0.05).rounded())
        for step in 1...steps {
            points.append(start + (end - start) * (Double(step) / Double(steps)) + unit(heading) * lead)
        }
    }

    private func unit(_ angle: Double) -> Vec2 {
        Vec2(cos(angle), sin(angle))
    }

    /// How far `p` lies outside the box, or zero if it is inside.
    private func outside(_ p: Vec2, _ box: (low: Vec2, high: Vec2)) -> Double {
        max(box.low.x - p.x, p.x - box.high.x, box.low.y - p.y, p.y - box.high.y, 0)
    }

    private func bounds(_ points: [Vec2]) -> (low: Vec2, high: Vec2) {
        (Vec2(points.map(\.x).min() ?? 0, points.map(\.y).min() ?? 0),
         Vec2(points.map(\.x).max() ?? 0, points.map(\.y).max() ?? 0))
    }

    func testTurningOnTheSpotAtEachCornerFitsTheWalkedRectangle() throws {
        let a = 3.0
        let b = 2.4
        let offset = Vec2(4, -3)
        let facings = [-Double.pi / 2, -Double.pi / 4, 0, Double.pi / 4, Double.pi / 2, 3 * Double.pi / 4, Double.pi]
        for lead in [0.3, 0.4, 0.5] {
            for startFacing in facings {
                for turn in [1.0, -1.0] {
                    for rotation in [0.0, 0.7, 2.5] {
                        let local = phoneWalk(a, b, lead: lead, startFacing: startFacing, turn: turn)
                        let path = local.map { rotate($0, by: rotation) + offset }
                        let context = "lead \(lead), facing \(startFacing), turn \(turn), rotation \(rotation)"
                        let space = try XCTUnwrap(SpaceFitter.fit(path: path), context)

                        // The corners, in the walk's own frame, must lie within 5 cm of where the phone was.
                        let covered = bounds(local)
                        let corners = [space.corner,
                                       space.corner + space.axisU * space.width,
                                       space.corner + space.axisU * space.width + space.axisV * space.depth,
                                       space.corner + space.axisV * space.depth]
                        for corner in corners {
                            XCTAssertLessThanOrEqual(outside(rotate(corner - offset, by: -rotation), covered), 0.05,
                                                     context)
                        }

                        // The grid's axes must be the walk's axes to within 3 degrees.
                        let turnedBy = (atan2(space.axisU.y, space.axisU.x) - rotation).remainder(dividingBy: .pi / 2)
                        XCTAssertLessThan(abs(turnedBy) * 180 / .pi, 3, context)

                        // The measured sides must not be short of the walk by more than the phone's lead.
                        let sides = [space.width, space.depth].sorted()
                        XCTAssertGreaterThanOrEqual(sides[0], b - 0.05, context)
                        XCTAssertGreaterThanOrEqual(sides[1], a - lead - 0.05, context)
                    }
                }
            }
        }
    }

    func testAWalkThatTurnsAtSixtyDegreesIsRefused() {
        // The walk in the device review: the second side leaves the first at about 60 degrees, not a right angle.
        XCTAssertNil(SpaceFitter.fit(path: walk(through: [Vec2(0, 0), Vec2(2, 0), Vec2(3.2, 2.2)])))
    }

    func testTheFirstSideEndsAtTheTurnNotAtTheFurthestPointWalked() throws {
        // The phone swings half a metre past the corner while the body turns, so it walks to x = 2.5 before the turn.
        let swing = (0...16).map { step -> Vec2 in
            let angle = Double(step) / 16 * Double.pi / 2
            return Vec2(2 + 0.5 * cos(angle), 0.5 * sin(angle))
        }
        let path = walk(through: [Vec2(0, 0), Vec2(2.5, 0)]) + swing.dropFirst()
            + walk(through: [Vec2(2, 0.5), Vec2(2, 2.7)]).dropFirst()
        let space = try XCTUnwrap(SpaceFitter.fit(path: path))
        XCTAssertEqual(space.width, 2.0, accuracy: 0.05)
        XCTAssertEqual(space.depth, 2.7, accuracy: 0.05)
    }

    func testAnInwardDetourRoundAnObstacleRefusesTheWalk() {
        // The device review's detour: a metre wide and 0.6 m deep into the room, round an obstacle.
        let detour = walk(through: [Vec2(0, 0), Vec2(1.5, 0), Vec2(1.5, 0.6), Vec2(2.5, 0.6),
                                    Vec2(2.5, 0), Vec2(3, 0), Vec2(3, 2.4)])
        XCTAssertNil(SpaceFitter.fit(path: detour))
    }

    func testAnInwardDetourThatIsNotARunIsStillRefused() throws {
        // The detour's far leg is 0.9 m, short of a run, so only the inward test can refuse it.
        let detour = walk(through: [Vec2(0, 0), Vec2(1.5, 0), Vec2(1.5, 0.6), Vec2(2.4, 0.6),
                                    Vec2(2.4, 0), Vec2(3, 0), Vec2(3, 2.4)])
        XCTAssertNil(SpaceFitter.fit(path: detour))
        let straight = walk(through: [Vec2(0, 0), Vec2(3, 0), Vec2(3, 2.4)])
        _ = try XCTUnwrap(SpaceFitter.fit(path: straight), "the same walk without the detour is accepted")
    }

    func testEachSideIsReportedOnItsOwn() {
        let lengths = SpaceFitter.sideLengths(path: walk(through: [Vec2(0, 0), Vec2(2.4, 0), Vec2(2.4, 1.1)]))
        XCTAssertEqual(lengths.count, 2)
        XCTAssertEqual(lengths.first ?? -1, 2.4, accuracy: 0.05)
        XCTAssertEqual(lengths.last ?? -1, 1.1, accuracy: 0.05)
    }
}
