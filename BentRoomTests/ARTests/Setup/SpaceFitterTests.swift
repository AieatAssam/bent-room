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
}
