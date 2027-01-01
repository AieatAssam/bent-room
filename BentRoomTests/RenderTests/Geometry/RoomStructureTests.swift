import XCTest
import BentWorld
@testable import BentRender

final class RoomStructureTests: XCTestCase {
    private let epsilon: Float = 1e-4

    func testEveryObjectRoomStaysInsideItsPlanSquareAndBetweenFloorAndCeiling() {
        for roomSize in [1.0, 1.5] {
            let layout = RoomLayout(roomSize: roomSize)
            let half = Float(layout.halfRoom)
            for object in ObjectKind.allCases {
                let mesh = StandardMeshes(layout: layout).mesh(for: StandardMeshes.roomKey(object))
                XCTAssertFalse(mesh.vertices.isEmpty)
                XCTAssertEqual(mesh.indices.count % 3, 0, "\(object) at \(roomSize)")
                XCTAssertTrue(mesh.indices.allSatisfy { Int($0) < mesh.vertices.count }, "\(object) index out of range")
                for v in mesh.vertices {
                    let p = v.position
                    XCTAssertLessThanOrEqual(abs(p.x), half + epsilon, "\(object) x \(p)")
                    XCTAssertLessThanOrEqual(abs(p.z), half + epsilon, "\(object) z \(p)")
                    XCTAssertGreaterThanOrEqual(p.y, -RoomDimensions.floorThickness - epsilon, "\(object) below floor")
                    XCTAssertLessThanOrEqual(p.y, RoomDimensions.wallHeight + RoomDimensions.ceilingThickness + epsilon)
                    XCTAssertGreaterThanOrEqual(v.light, 0)
                    XCTAssertLessThanOrEqual(v.light, 1)
                }
            }
        }
    }

    func testEveryObjectHangsLowEnoughToBeSeenAndClearsThePhone() {
        let layout = RoomLayout(roomSize: 1.2)
        for object in ObjectKind.allCases {
            let pieces = object.pieces(layout: layout)
            XCTAssertTrue((3...8).contains(pieces.count), "\(object) has \(pieces.count) boxes")
            let lowest = pieces.flatMap { $0.corners }.map { $0.y }.min() ?? 0
            XCTAssertGreaterThanOrEqual(lowest, 1.78, "\(object) hangs too low")
            XCTAssertLessThanOrEqual(lowest, 1.9, "\(object) hangs too high to be seen from the next room")
            XCTAssertLessThan(lowest, RoomDimensions.wallHeight, "\(object) does not hang")
        }
    }

    func testEveryObjectSpansAboutAThirdToAHalfOfTheRoomAndStaysCentral() {
        let layout = RoomLayout(roomSize: 1.0)
        let hole = RoomDimensions.skylight(layout)
        for object in ObjectKind.allCases {
            let corners = object.pieces(layout: layout).flatMap { $0.corners }
            let xs = corners.map { $0.x }, zs = corners.map { $0.z }
            let span = max(xs.max()! - xs.min()!, zs.max()! - zs.min()!)
            XCTAssertGreaterThanOrEqual(span, 0.3 - epsilon, "\(object) too small")
            XCTAssertLessThanOrEqual(span, 0.6 + epsilon, "\(object) too large")
            XCTAssertLessThanOrEqual(xs.map(abs).max()!, 0.3 + epsilon, "\(object) leaves the central square")
            XCTAssertLessThanOrEqual(zs.map(abs).max()!, 0.3 + epsilon, "\(object) leaves the central square")
            // Not entirely under the skylight: some corner lies outside the hole in plan.
            let allUnderHole = corners.allSatisfy { c in
                Float(c.x) >= hole.x0 && c.x <= hole.x1 && -c.z >= hole.y0 && -c.z <= hole.y1
            }
            XCTAssertFalse(allUnderHole, "\(object) sits entirely under the skylight")
        }
    }

    func testEveryObjectIsAsymmetricUnderBothMirrorFlips() {
        let layout = RoomLayout(roomSize: 1.0)
        for object in ObjectKind.allCases {
            let pieces = object.pieces(layout: layout)
            let original = keys(pieces, flipX: false, flipZ: false)
            XCTAssertNotEqual(original, keys(pieces, flipX: true, flipZ: false), "\(object) equals its x-mirror")
            XCTAssertNotEqual(original, keys(pieces, flipX: false, flipZ: true), "\(object) equals its y-mirror")
        }
    }

    /// Boxes as sorted strings, with the plan flipped as requested (plan x is 3D x; plan y is −z).
    private func keys(_ pieces: [CardPiece], flipX: Bool, flipZ: Bool) -> [String] {
        pieces.map { p in
            let x = flipX ? -p.centre.x : p.centre.x
            let z = flipZ ? -p.centre.z : p.centre.z
            return [x, p.centre.y, z, p.halfSize.x, p.halfSize.y, p.halfSize.z]
                .map { String(Int(($0 * 10000).rounded())) }
                .joined(separator: ",")
        }.sorted()
    }

    func testDoorLiesInTheEastWallStripAndDoorway() {
        let layout = RoomLayout(roomSize: 1.0)
        let face = Float(layout.halfRoom - layout.halfWall)
        let half = Float(layout.halfDoorway)
        let pieces = DoorMesh.pieces(layout: layout)
        XCTAssertTrue(pieces.allSatisfy { [Material.door, .doorTrim, .railing].contains($0.material) })
        // The trim stands proud of the leaf into the room, by its relief and nothing more.
        let reach = DoorMesh.trimRelief + epsilon
        for v in DoorMesh.mesh(layout: layout).vertices {
            let p = v.position
            XCTAssertGreaterThanOrEqual(p.x, face - reach)
            XCTAssertLessThanOrEqual(p.x, Float(layout.halfRoom) + epsilon)
            XCTAssertGreaterThanOrEqual(p.z, -half - epsilon)
            XCTAssertLessThanOrEqual(p.z, half + epsilon)
            XCTAssertGreaterThanOrEqual(p.y, -epsilon)
            XCTAssertLessThanOrEqual(p.y, RoomDimensions.doorHeight + epsilon)
        }
    }

    func testRailingLiesInTheEastDoorwayAndTopsOutAtRailingHeight() {
        let layout = RoomLayout(roomSize: 1.3)
        let face = Float(layout.halfRoom - layout.halfWall)
        let half = Float(layout.halfDoorway)
        let mesh = RailingMesh.mesh(layout: layout)
        XCTAssertEqual(mesh.vertices.map { $0.position.y }.max() ?? 0, RoomDimensions.railingHeight, accuracy: 1e-6)
        for v in mesh.vertices {
            let p = v.position
            XCTAssertEqual(v.material, .railing)
            XCTAssertGreaterThanOrEqual(p.x, face - epsilon)
            XCTAssertLessThanOrEqual(p.x, Float(layout.halfRoom) + epsilon)
            XCTAssertLessThanOrEqual(abs(p.z), half + epsilon)
            XCTAssertLessThanOrEqual(p.y, RoomDimensions.railingHeight + epsilon)
        }
    }

    func testEastLintelGlyphReadsCorrectlyFromInside() {
        // Viewed from inside the room, facing the east doorway, the viewer's right is −y in
        // plan, which is +z in 3D. In "L" the top row's single stroke is at the viewer's left, z < 0.
        let layout = RoomLayout(roomSize: 1.0)
        let pieces = SignMesh.pieces(glyph: .l, layout: layout)
        let lintelPieces = pieces.filter { $0.centre.y > RoomDimensions.doorHeight && $0.centre.x > 0 }
        XCTAssertFalse(lintelPieces.isEmpty)
        let topmost = lintelPieces.max { $0.centre.y < $1.centre.y }!
        XCTAssertLessThan(topmost.centre.z, 0, "top stroke of L is on the viewer's right")
        XCTAssertTrue(lintelPieces.allSatisfy { $0.centre.x <= Float(layout.halfRoom - layout.halfWall) + epsilon },
                      "lintel sign is raised into the room")
    }

    func testSignsStayInsideThePlanSquare() {
        let layout = RoomLayout(roomSize: 1.1)
        let half = Float(layout.halfRoom)
        for glyph in Glyph.allCases {
            let mesh = SignMesh.mesh(glyph: glyph, layout: layout)
            XCTAssertFalse(mesh.vertices.isEmpty)
            for v in mesh.vertices {
                XCTAssertLessThanOrEqual(abs(v.position.x), half + epsilon, "\(glyph)")
                XCTAssertLessThanOrEqual(abs(v.position.z), half + epsilon, "\(glyph)")
                XCTAssertLessThanOrEqual(v.position.y, RoomDimensions.wallHeight + epsilon)
            }
        }
    }
}
