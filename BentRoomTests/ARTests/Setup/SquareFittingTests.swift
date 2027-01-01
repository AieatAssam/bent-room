import BentAR
import BentWorld
import Foundation
import XCTest

final class SquareFittingTests: XCTestCase {
    private func square(side: Double, from position: Vec2 = .zero, angle: Double = .pi / 2) -> PlacedSquare {
        PlacedSquare(nearEdgeMiddle: position, heading: Vec2(cos(angle), sin(angle)), side: side)
    }

    func testAPlacedSquareLiesAheadOfThePlayerWithTheirNearEdgeUnderThem() {
        for degrees in [0.0, 37, 90, 200, 315] {
            for position in [Vec2(0, 0), Vec2(-3, 1.5)] {
                let angle = degrees * .pi / 180
                let ahead = Vec2(cos(angle), sin(angle))
                let right = Vec2(sin(angle), -cos(angle))
                let placed = square(side: 2.4, from: position, angle: angle)
                let corners = [placed.corner, placed.corner + placed.axisU * 2.4,
                               placed.corner + (placed.axisU + placed.axisV) * 2.4, placed.corner + placed.axisV * 2.4]
                let expected = [position - right * 1.2, position + right * 1.2,
                                position + right * 1.2 + ahead * 2.4, position - right * 1.2 + ahead * 2.4]
                for (corner, place) in zip(corners, expected) {
                    XCTAssertEqual((corner - place).length, 0, accuracy: 1e-9, "\(degrees) degrees at \(position)")
                }
                XCTAssertEqual(placed.axisU.cross(placed.axisV), 1, accuracy: 1e-12, "the frame is not mirrored")
            }
        }
    }

    func testStandingHalfASideEastAndFacingNorthGivesTheDevicesOwnAxes() throws {
        let (area, frame) = try XCTUnwrap(playArea(for: .loop, in: PlacedSquare(nearEdgeMiddle: Vec2(1.2, 0),
                                                                                heading: Vec2(0, 1), side: 2.4)))
        XCTAssertEqual(frame, PlayFrame(origin: .zero, axisU: Vec2(1, 0), axisV: Vec2(0, 1)))
        XCTAssertEqual(area.cellSize, 1.2, accuracy: 1e-12)
    }

    func testTheLevelTakesTheLargestCellItAllowsInTheSquare() throws {
        let cells: [(level: LevelKind, side: Double, cell: Double?)] = [
            (.loop, 2.0, 1.0), (.loop, 2.7, 1.35), (.loop, 4.5, 1.5), (.loop, 1.9, nil),
            (.bent, 2.7, 0.9), (.bent, 3.0, 1.0), (.bent, 6, 1.5), (.bent, 2.6, nil),
        ]
        for (level, side, cell) in cells {
            let fitted = playArea(for: level, in: square(side: side))?.area.cellSize
            guard let cell else {
                XCTAssertNil(fitted, "\(level) does not fit in \(side) m")
                continue
            }
            XCTAssertEqual(try XCTUnwrap(fitted), cell, accuracy: 1e-9, "\(level) in \(side) m")
        }
    }

    func testTheGridIsCentredInALargerSquare() throws {
        let large = square(side: 4.5, from: Vec2(1, 2), angle: .pi / 6)
        let (area, frame) = try XCTUnwrap(playArea(for: .loop, in: large))
        XCTAssertEqual(area.width, 3, accuracy: 1e-9)
        let centre = frame.toWorld(Vec2(area.width / 2, area.depth / 2))
        let expected = large.corner + (large.axisU + large.axisV) * (large.side / 2)
        XCTAssertEqual((centre - expected).length, 0, accuracy: 1e-9)
    }

    func testPlayAreaRoundTripsPositions() throws {
        let (_, frame) = try XCTUnwrap(playArea(for: .loop, in: square(side: 2.4, from: Vec2(1, 2), angle: .pi / 6)))
        for point in [Vec2(0, 0), Vec2(1.7, -0.4), Vec2(-2.5, 3.25)] {
            XCTAssertEqual((frame.toWorld(frame.toPlayArea(point)) - point).length, 0, accuracy: 1e-9)
        }
    }
}
