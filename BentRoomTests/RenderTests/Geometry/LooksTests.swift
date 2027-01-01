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

    func testEveryJoinedPairDiffersInWallAndObject() {
        let graph = HyperbolicGraph()
        let looks = Looks.bent(roomCount: graph.roomCount)
        var pairs = 0
        for room in 0..<graph.roomCount {
            for other in joined(room, in: graph) where other > room {
                pairs += 1
                XCTAssertNotEqual(looks[room].palette[.wall], looks[other].palette[.wall], "walls of \(room) and \(other)")
                XCTAssertNotEqual(looks[room].object, looks[other].object, "objects of \(room) and \(other)")
            }
        }
        XCTAssertEqual(pairs, 140, "the joined pairs of the 109 Bent rooms")
    }

    func testRoomsWithinTwoDoorsDifferInGlyph() {
        let graph = HyperbolicGraph()
        let looks = Looks.bent(roomCount: graph.roomCount)
        for room in 0..<graph.roomCount {
            for other in withinTwoDoors(room, in: graph) {
                XCTAssertNotEqual(looks[room].glyph, looks[other].glyph, "glyphs of \(room) and \(other)")
            }
        }
    }

    func testRoomsWithinTwoDoorsDifferInWallAndObject() {
        let graph = HyperbolicGraph()
        let looks = Looks.bent(roomCount: graph.roomCount)
        for room in 0..<graph.roomCount {
            for other in withinTwoDoors(room, in: graph) {
                XCTAssertNotEqual(looks[room].palette[.wall], looks[other].palette[.wall], "walls of \(room) and \(other)")
                XCTAssertNotEqual(looks[room].object, looks[other].object, "objects of \(room) and \(other)")
            }
        }
    }

    func testLooksOfASmallerGraphArePrefixesOfTheBentLooks() {
        let small = HyperbolicGraph(buildRadius: 2, openRadius: 2)
        XCTAssertEqual(Looks.bent(roomCount: small.roomCount), Array(Looks.bent(roomCount: 109).prefix(small.roomCount)))
    }

    /// The rooms joined to `room` by a doorway.
    private func joined(_ room: Int, in graph: any RoomGraph) -> Set<Int> {
        Set(Edge.allCases.compactMap { graph.neighbour(of: RoomID(room), through: $0)?.room.index })
            .filter { $0 < graph.roomCount && $0 != room }
    }

    /// The rooms at most two doors from `room`, not counting `room`.
    private func withinTwoDoors(_ room: Int, in graph: any RoomGraph) -> Set<Int> {
        let neighbours = joined(room, in: graph)
        return neighbours.reduce(into: neighbours) { $0.formUnion(joined($1, in: graph)) }.subtracting([room])
    }

    func testTheFloorTakesSomeOfTheWallToneSoRoomsDifferUnderfoot() {
        let floors = Set(WallColour.allCases.map { colour in
            Looks.palette(wall: colour)[.floor].description
        })
        XCTAssertEqual(floors.count, WallColour.allCases.count)
        for colour in WallColour.allCases {
            let floor = Looks.palette(wall: colour)[.floor]
            let wall = Looks.palette(wall: colour)[.wall]
            let expected = Looks.floorTan + (wall - Looks.floorTan) * Looks.floorWallShare
            XCTAssertEqual(floor, expected)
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
