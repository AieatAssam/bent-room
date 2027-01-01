import XCTest
import BentWorld
@testable import BentRender

final class FloorBorderTests: XCTestCase {
    private let epsilon: Float = 1e-4
    private let roomSizes: [Double] = [1.0, 1.2, 1.5]

    /// Plan rectangle of a piece: x from the first range, y (north) from the second.
    private func plan(_ piece: CardPiece) -> (x: ClosedRange<Float>, y: ClosedRange<Float>) {
        let c = piece.centre, h = piece.halfSize
        return (c.x - h.x...c.x + h.x, -c.z - h.z...(-c.z + h.z))
    }

    private func overlapArea(_ a: ClosedRange<Float>, _ b: ClosedRange<Float>) -> Float {
        max(0, min(a.upperBound, b.upperBound) - max(a.lowerBound, b.lowerBound))
    }

    /// The east doorway's threshold, turned `turns` quarter turns anticlockwise.
    private func threshold(turns: Int, inner: Float, outer: Float, doorway: Float) -> (x: ClosedRange<Float>, y: ClosedRange<Float>) {
        var rect = (x: outer...inner, y: -doorway...doorway)
        for _ in 0..<turns {
            rect = (x: -rect.y.upperBound...(-rect.y.lowerBound), y: rect.x)
        }
        return rect
    }

    func testFloorBorderIsInTheWallToneAndOneMillimetreAboveTheFloor() {
        for roomSize in roomSizes {
            for piece in RoomStructure.floorBorder(layout: RoomLayout(roomSize: roomSize)) {
                XCTAssertEqual(piece.material, .wall)
                XCTAssertEqual(piece.centre.y - piece.halfSize.y, 0, accuracy: epsilon)
                XCTAssertEqual(piece.centre.y + piece.halfSize.y, FloorLayers.borderTop, accuracy: epsilon)
            }
        }
    }

    func testFloorBorderFillsTheRingBetweenTheWallsExceptTheThresholds() {
        for roomSize in roomSizes {
            let layout = RoomLayout(roomSize: roomSize)
            let inner = Float(layout.halfRoom - 2 * layout.halfWall)
            let outer = inner - RoomStructure.borderWidth
            let doorway = Float(layout.halfDoorway)
            let ring = 4 * (inner * inner - outer * outer)
            // Thresholds meet at the corners once the doorway is wider than the border's outer edge.
            let overlap = max(0, doorway - outer) * max(0, doorway - outer)
            let thresholds = 4 * 2 * doorway * RoomStructure.borderWidth - 4 * overlap
            let area = RoomStructure.floorBorder(layout: layout).reduce(Float(0)) { total, piece in
                total + 4 * piece.halfSize.x * piece.halfSize.z
            }
            XCTAssertEqual(area, ring - thresholds, accuracy: epsilon, "border area at \(roomSize) m")
        }
    }

    func testFloorBorderPiecesDoNotOverlapEachOtherOrTheThresholds() {
        for roomSize in roomSizes {
            let layout = RoomLayout(roomSize: roomSize)
            let inner = Float(layout.halfRoom - 2 * layout.halfWall)
            let outer = inner - RoomStructure.borderWidth
            let doorway = Float(layout.halfDoorway)
            let pieces = RoomStructure.floorBorder(layout: layout).map(plan)
            for (i, a) in pieces.enumerated() {
                for turns in 0..<4 {
                    let gap = threshold(turns: turns, inner: inner, outer: outer, doorway: doorway)
                    XCTAssertEqual(overlapArea(a.x, gap.x) * overlapArea(a.y, gap.y), 0, accuracy: epsilon,
                                   "piece \(i) covers a threshold at \(roomSize) m")
                }
                for other in pieces.dropFirst(i + 1) {
                    XCTAssertEqual(overlapArea(a.x, other.x) * overlapArea(a.y, other.y), 0, accuracy: epsilon,
                                   "piece \(i) overlaps another at \(roomSize) m")
                }
                let inside = overlapArea(a.x, -outer...outer) * overlapArea(a.y, -outer...outer)
                XCTAssertEqual(inside, 0, accuracy: epsilon, "piece \(i) lies inside the border's inner square")
            }
        }
    }

    func testFloorGlyphFitsInsideTheBorderForEveryRoomSize() {
        for roomSize in roomSizes {
            let layout = RoomLayout(roomSize: roomSize)
            let outer = Float(layout.halfRoom - 2 * layout.halfWall) - RoomStructure.borderWidth
            for glyph in Glyph.allCases {
                let floor = SignMesh.pieces(glyph: glyph, layout: layout).filter { $0.centre.y < FloorLayers.signTop }
                XCTAssertFalse(floor.isEmpty)
                let corners = floor.flatMap { $0.corners }
                XCTAssertLessThan(corners.map { abs($0.x) }.max()!, outer, "\(glyph) at \(roomSize) m")
                XCTAssertLessThan(corners.map { abs($0.z) }.max()!, outer, "\(glyph) at \(roomSize) m")
            }
        }
    }

    func testFloorGlyphIsLargeEnoughToReadFromAnAngle() {
        for glyph in Glyph.allCases {
            let floor = SignMesh.pieces(glyph: glyph, layout: RoomLayout(roomSize: 1.0))
                .filter { $0.centre.y < FloorLayers.signTop }
            let corners = floor.flatMap { $0.corners }
            let span = corners.map { $0.z }.max()! - corners.map { $0.z }.min()!
            XCTAssertGreaterThanOrEqual(span, 0.45, "\(glyph) spans \(span) m of a 1 m room")
        }
    }
}
