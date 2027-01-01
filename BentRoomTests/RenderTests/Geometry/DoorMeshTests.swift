import XCTest
import BentWorld
@testable import BentRender

final class DoorMeshTests: XCTestCase {
    private let epsilon: Float = 1e-5
    private let layout = RoomLayout(roomSize: 1.2)

    private var wallFace: Float { Float(layout.halfRoom - layout.halfWall) }
    private var wallOuter: Float { Float(layout.halfRoom) }

    private func xRange(_ piece: CardPiece) -> (low: Float, high: Float) {
        (piece.centre.x - piece.halfSize.x, piece.centre.x + piece.halfSize.x)
    }

    private var leaves: [CardPiece] { DoorMesh.pieces(layout: layout).filter { $0.material == .door } }
    private var trim: [CardPiece] { DoorMesh.pieces(layout: layout).filter { $0.material == .doorTrim } }

    func testLeafIsSetBackTwoCentimetresFromBothFacesOfTheWall() {
        XCTAssertEqual(leaves.count, 1)
        let (low, high) = xRange(leaves[0])
        XCTAssertEqual(low, wallFace + 0.02, accuracy: epsilon)
        XCTAssertEqual(high, wallOuter - 0.02, accuracy: epsilon)
    }

    func testLeafIsNeverCoplanarWithTheRailingInTheSameOpening() {
        let railingFaces = RailingMesh.pieces(layout: layout).map(xRange).flatMap { [$0.low, $0.high] }
        let (low, high) = xRange(leaves[0])
        for face in railingFaces {
            XCTAssertGreaterThan(abs(low - face), epsilon, "leaf room face lies on a railing face")
            XCTAssertGreaterThan(abs(high - face), epsilon, "leaf outer face lies on a railing face")
        }
    }

    func testBattensAreEightCentimetresTallAndTwoCentimetresProudOfTheLeaf() {
        let battens = trim.filter { $0.halfSize.z > DoorMesh.braceWidth }
        XCTAssertEqual(battens.count, 2)
        for batten in battens {
            XCTAssertEqual(batten.halfSize.y * 2, DoorMesh.battenWidth, accuracy: epsilon)
            let (low, high) = xRange(batten)
            XCTAssertEqual(high, xRange(leaves[0]).low, accuracy: epsilon, "the trim meets the leaf's room face")
            XCTAssertEqual(low, xRange(leaves[0]).low - 0.02, accuracy: epsilon, "the trim stands 2 cm proud")
        }
    }

    func testTrimIsADarkerToneThanTheLeaf() {
        let palette = Looks.palette(wall: .slate)
        let trimTone = palette[.doorTrim], leafTone = palette[.door]
        XCTAssertLessThan(trimTone.x + trimTone.y + trimTone.z, leafTone.x + leafTone.y + leafTone.z)
    }

    func testDiagonalBraceRunsFromTheLowerSouthJambToTheUpperNorthJamb() {
        let brace = trim.filter { abs($0.halfSize.z - DoorMesh.braceWidth / 2) < epsilon }
            .sorted { $0.centre.y < $1.centre.y }
        XCTAssertGreaterThan(brace.count, 10, "the brace is stepped into a line")
        let first = brace.first!, last = brace.last!
        XCTAssertLessThan(first.centre.y, 0.2)
        XCTAssertGreaterThan(last.centre.y, RoomDimensions.doorHeight - 0.2)
        XCTAssertGreaterThan(first.centre.z, 0, "the brace starts on the south jamb, at plan y < 0")
        XCTAssertLessThan(last.centre.z, 0, "and ends on the north jamb, at the top")
    }

    func testHandleIsDarkAndStandsOnTheRoomSideOfTheLeaf() {
        let handles = DoorMesh.pieces(layout: layout).filter { $0.material == .railing }
        XCTAssertEqual(handles.count, 1)
        let handle = handles[0]
        XCTAssertEqual(xRange(handle).low, xRange(leaves[0]).low - 0.02, accuracy: epsilon)
        XCTAssertLessThan(abs(handle.centre.y - DoorMesh.handleHeight), 0.06)
    }
}
