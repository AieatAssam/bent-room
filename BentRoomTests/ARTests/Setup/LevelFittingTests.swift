import BentAR
import BentWorld
import Foundation
import XCTest

final class LevelFittingTests: XCTestCase {
    private func space(width: Double, depth: Double, corner: Vec2 = .zero,
                       angle: Double = 0) -> MeasuredSpace {
        MeasuredSpace(corner: corner,
                      axisU: Vec2(cos(angle), sin(angle)),
                      axisV: Vec2(-sin(angle), cos(angle)),
                      width: width, depth: depth)
    }

    func testThreeByTwoPointFourFitsLoopAndFlipButNotBent() {
        let fits = fits(in: space(width: 3.0, depth: 2.4))
        XCTAssertEqual(fits.map(\.level), [.loop, .flip])
        for fit in fits {
            XCTAssertEqual(fit.cellSize, 1.2, accuracy: 1e-9)
        }
    }

    func testTwoPointSevenSquareFitsBentAtNinetyCentimetres() {
        let fits = fits(in: space(width: 2.7, depth: 2.7))
        XCTAssertEqual(fits.map(\.level), [.loop, .flip, .bent])
        XCTAssertEqual(fits[0].cellSize, 1.35, accuracy: 1e-9)
        XCTAssertEqual(fits[1].cellSize, 1.35, accuracy: 1e-9)
        XCTAssertEqual(fits[2].cellSize, 0.9, accuracy: 1e-9)
    }

    func testFiveSquareCapsEveryCellAtOnePointFive() {
        let fits = fits(in: space(width: 5, depth: 5))
        XCTAssertEqual(fits.map(\.level), [.loop, .flip, .bent])
        for fit in fits {
            XCTAssertEqual(fit.cellSize, 1.5, accuracy: 1e-9)
        }
    }

    func testOneNineByThreeFitsNoLevel() {
        XCTAssertEqual(fits(in: space(width: 1.9, depth: 3)), [])
    }

    func testPlayAreaRoundTripsPositions() throws {
        let measured = space(width: 3.0, depth: 2.4, corner: Vec2(1, 2), angle: Double.pi / 6)
        let (_, frame) = try XCTUnwrap(playArea(for: .loop, in: measured))
        for point in [Vec2(0, 0), Vec2(1.7, -0.4), Vec2(-2.5, 3.25)] {
            let back = frame.toWorld(frame.toPlayArea(point))
            XCTAssertEqual(back.x, point.x, accuracy: 1e-9)
            XCTAssertEqual(back.y, point.y, accuracy: 1e-9)
        }
    }

    func testPlayAreaIsCentredInTheMeasuredRectangle() throws {
        let measured = space(width: 3.0, depth: 2.4, corner: Vec2(1, 2), angle: Double.pi / 6)
        let (area, frame) = try XCTUnwrap(playArea(for: .loop, in: measured))
        let centre = frame.toWorld(Vec2(area.width / 2, area.depth / 2))
        let expected = measured.corner + measured.axisU * (measured.width / 2)
            + measured.axisV * (measured.depth / 2)
        XCTAssertEqual(centre.x, expected.x, accuracy: 1e-9)
        XCTAssertEqual(centre.y, expected.y, accuracy: 1e-9)
    }

    func testMeasuredCornerMapsToNegativeMargins() throws {
        let measured = space(width: 3.0, depth: 2.4, corner: Vec2(1, 2))
        let (area, frame) = try XCTUnwrap(playArea(for: .loop, in: measured))
        // The grid is 2.4 m wide, so the spare 0.6 m is shared: 0.3 m along U, none along V.
        let corner = frame.toPlayArea(measured.corner)
        XCTAssertEqual(area.width, 2.4, accuracy: 1e-9)
        XCTAssertEqual(corner.x, -0.3, accuracy: 1e-9)
        XCTAssertEqual(corner.y, 0, accuracy: 1e-9)
    }

    func testPlayAreaIsNilForALevelThatDoesNotFit() {
        XCTAssertNil(playArea(for: .bent, in: space(width: 3.0, depth: 2.4)))
    }
}
