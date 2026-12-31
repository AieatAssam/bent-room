import XCTest
import BentWorld
@testable import BentRender

final class CardPieceTests: XCTestCase {
    func testWindingPointsOutwardForEveryTriangle() {
        for yaw: Float in [0, 0.7, -2.1] {
            let piece = CardPiece(centre: SIMD3(0.3, 1.2, -0.4), halfSize: SIMD3(0.5, 0.2, 0.1),
                                  yaw: yaw, material: .wall)
            let mesh = MeshBuilder.mesh(pieces: [piece], baker: nil, spacing: 0.1)
            XCTAssertEqual(mesh.indices.count, expectedIndexCount(piece, spacing: 0.1))
            for t in stride(from: 0, to: mesh.indices.count, by: 3) {
                let a = mesh.vertices[Int(mesh.indices[t])].position
                let b = mesh.vertices[Int(mesh.indices[t + 1])].position
                let c = mesh.vertices[Int(mesh.indices[t + 2])].position
                let normal = CardMath.cross(b - a, c - a)
                let centroid = (a + b + c) / 3
                XCTAssertGreaterThan(CardMath.dot(normal, centroid - piece.centre), 0,
                                     "triangle at \(t) faces inwards (yaw \(yaw))")
            }
        }
    }

    /// Indices a box should produce: two triangles per quad, each quad no larger than `spacing`.
    private func expectedIndexCount(_ piece: CardPiece, spacing: Float) -> Int {
        piece.faces.reduce(0) { total, face in
            let nu = max(1, Int((2 * face.halfU / spacing).rounded(.up)))
            let nv = max(1, Int((2 * face.halfV / spacing).rounded(.up)))
            return total + nu * nv * 6
        }
    }

    func testFacesAreOutwardWithUnitAxesAndStandardWinding() {
        let piece = CardPiece(centre: SIMD3(1, 2, 3), halfSize: SIMD3(0.4, 0.3, 0.2), yaw: 1.1, material: .floor)
        let faces = piece.faces
        XCTAssertEqual(faces.count, 6)
        for face in faces {
            XCTAssertGreaterThan(CardMath.dot(face.normal, face.centre - piece.centre), 0)
            XCTAssertEqual(CardMath.length(face.normal), 1, accuracy: 1e-5)
            let cross = CardMath.cross(face.axisU, face.axisV)
            XCTAssertEqual(CardMath.dot(cross, face.normal), 1, accuracy: 1e-5)
        }
    }

    func testCornersAreTheEightExtremesOfTheBox() {
        let piece = CardPiece(centre: SIMD3(0, 0, 0), halfSize: SIMD3(1, 2, 3), yaw: 0, material: .wall)
        let corners = piece.corners
        XCTAssertEqual(Set(corners.map { "\($0)" }).count, 8)
        for corner in corners {
            XCTAssertEqual(abs(corner.x), 1, accuracy: 1e-6)
            XCTAssertEqual(abs(corner.y), 2, accuracy: 1e-6)
            XCTAssertEqual(abs(corner.z), 3, accuracy: 1e-6)
        }
    }

    func testRayHitsAnAxisAlignedBoxAtTheNearestFace() {
        let piece = CardPiece(centre: .zero, halfSize: SIMD3(1, 1, 1), material: .wall)
        let t = piece.nearestHit(origin: SIMD3(-5, 0, 0), direction: SIMD3(1, 0, 0))
        XCTAssertEqual(t ?? -1, 4, accuracy: 1e-5)
    }

    func testRayMissesABoxItPassesBeside() {
        let piece = CardPiece(centre: .zero, halfSize: SIMD3(1, 1, 1), material: .wall)
        XCTAssertNil(piece.nearestHit(origin: SIMD3(-5, 2, 0), direction: SIMD3(1, 0, 0)))
        XCTAssertNil(piece.nearestHit(origin: SIMD3(5, 0, 0), direction: SIMD3(1, 0, 0)), "box is behind the ray")
    }

    func testRayFromInsideReturnsTheExitPoint() {
        let piece = CardPiece(centre: .zero, halfSize: SIMD3(1, 1, 1), material: .wall)
        XCTAssertEqual(piece.nearestHit(origin: .zero, direction: SIMD3(1, 0, 0)) ?? -1, 1, accuracy: 1e-5)
    }

    func testRayUsesTheYawedBoxAxes() {
        // Long along its own x, thin along z. A quarter turn puts the long side along world z.
        let piece = CardPiece(centre: .zero, halfSize: SIMD3(1, 1, 0.1), yaw: .pi / 2, material: .wall)
        let alongZ = piece.nearestHit(origin: SIMD3(0, 0, -5), direction: SIMD3(0, 0, 1))
        XCTAssertEqual(alongZ ?? -1, 4, accuracy: 1e-4, "hits the long face at z = -1")
        let alongX = piece.nearestHit(origin: SIMD3(-5, 0, 0), direction: SIMD3(1, 0, 0))
        XCTAssertEqual(alongX ?? -1, 4.9, accuracy: 1e-4, "hits the thin face at x = -0.1")
        XCTAssertNil(piece.nearestHit(origin: SIMD3(-5, 0, 1.5), direction: SIMD3(1, 0, 0)),
                     "passes outside the yawed box")
    }
}
