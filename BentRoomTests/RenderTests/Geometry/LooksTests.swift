import XCTest
import BentWorld
@testable import BentRender

final class LooksTests: XCTestCase {
    func testEveryBentRoomHasADifferentWallObjectAndGlyphTriple() {
        let looks = Looks.bent(roomCount: 109)
        XCTAssertEqual(looks.count, 109)
        XCTAssertEqual(Set(looks).count, 109)
        XCTAssertEqual(Set(looks.map { $0.palette[.wall] }).count, 8, "all eight wall colours are used")
    }

    func testNeighbouringRoomsDifferInWallObjectAndGlyph() {
        let looks = Looks.bent(roomCount: 109)
        for i in 0..<(looks.count - 1) {
            let a = looks[i], b = looks[i + 1]
            XCTAssertNotEqual(a.palette[.wall], b.palette[.wall], "walls of \(i) and \(i + 1)")
            XCTAssertNotEqual(a.object, b.object, "objects of \(i) and \(i + 1)")
            XCTAssertNotEqual(a.glyph, b.glyph, "glyphs of \(i) and \(i + 1)")
        }
    }

    func testBentLooksAreDeterministic() {
        XCTAssertEqual(Looks.bent(roomCount: 109), Looks.bent(roomCount: 109))
    }

    func testLoopAndFlipAreFixedAndDifferent() {
        XCTAssertNotEqual(Looks.loop, Looks.flip)
        XCTAssertNotEqual(Looks.loop.palette[.wall], Looks.flip.palette[.wall])
        XCTAssertNotEqual(Looks.loop.object, Looks.flip.object)
        XCTAssertNotEqual(Looks.loop.glyph, Looks.flip.glyph)
    }

    func testEveryObjectAndGlyphHasACount() {
        XCTAssertEqual(ObjectKind.allCases.count, 8)
        XCTAssertEqual(Glyph.allCases.count, 12)
    }

    func testEveryGlyphIsAFiveByJSevenBitmapNotEqualToItsMirrorImages() {
        for glyph in Glyph.allCases {
            let rows = glyph.rows
            XCTAssertEqual(rows.count, 7, "\(glyph)")
            XCTAssertTrue(rows.allSatisfy { $0.count == 5 && $0.allSatisfy { $0 == "#" || $0 == "." } }, "\(glyph)")
            XCTAssertNotEqual(rows, rows.map { String($0.reversed()) }, "\(glyph) equals its x-mirror")
            XCTAssertNotEqual(rows, Array(rows.reversed()), "\(glyph) equals its y-mirror")
        }
    }

    func testGlyphPiecesCoverTheCardCells() {
        for glyph in Glyph.allCases {
            let pieces = glyph.pieces(centre: .zero, yaw: 0, width: 0.5, height: 0.7, depth: 0.01,
                                      lyingFlat: false, material: .sign)
            let cells = glyph.rows.joined().filter { $0 == "#" }.count
            // Each run is one box, so there are at most as many boxes as cells, and at least one.
            XCTAssertLessThanOrEqual(pieces.count, cells)
            XCTAssertGreaterThan(pieces.count, 0)
            // The total area of the boxes equals the card cells' area.
            let cellArea: Float = (0.5 / 5) * (0.7 / 7)
            let area = pieces.reduce(Float(0)) { $0 + 4 * $1.halfSize.x * $1.halfSize.y }
            XCTAssertEqual(area, Float(cells) * cellArea, accuracy: 1e-5, "\(glyph)")
        }
    }
}
