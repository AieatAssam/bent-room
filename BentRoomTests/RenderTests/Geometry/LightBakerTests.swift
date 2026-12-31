import Foundation
import XCTest
import BentWorld
@testable import BentRender

final class LightBakerTests: XCTestCase {
    private let up = SIMD3<Float>(0, 1, 0)
    private let down = SIMD3<Float>(0, -1, 0)

    func testFloorUnderTheSkylightIsBrighterThanACornerNearAPillar() {
        let layout = RoomLayout(roomSize: 1.0)
        for object in ObjectKind.allCases {
            let baker = LightBaker(pieces: RoomStructure.pieces(layout: layout, object: object), layout: layout)
            // Plan (0.12, 0.08) is the skylight centre; plan (-0.4, -0.4) is the far corner.
            let underSkylight = baker.light(at: SIMD3(0.12, 0, -0.08), normal: up)
            let corner = baker.light(at: SIMD3(-0.4, 0, 0.4), normal: up)
            XCTAssertGreaterThan(underSkylight - corner, 0.15,
                                 "\(object): skylight floor \(underSkylight) vs corner \(corner)")
        }
    }

    func testFloorUnderTheSkylightIsBrighterThanTheUndersideOfTheCeiling() {
        let layout = RoomLayout(roomSize: 1.0)
        let baker = LightBaker(pieces: RoomStructure.pieces(layout: layout, object: .stair), layout: layout)
        let floor = baker.light(at: SIMD3(0.12, 0, -0.08), normal: up)
        let ceiling = baker.light(at: SIMD3(-0.3, RoomDimensions.wallHeight, 0.3), normal: down)
        XCTAssertGreaterThan(floor, ceiling + 0.3, "floor \(floor), ceiling \(ceiling)")
    }

    func testFloorUnderTheSkylightCentreReachesAboutFullLight() {
        let layout = RoomLayout(roomSize: 1.0)
        let baker = LightBaker(pieces: [], layout: layout)
        let light = baker.light(at: SIMD3(0.12, 0, -0.08), normal: up)
        XCTAssertEqual(light, 1, accuracy: 0.02)
    }

    func testBakingOneRoomAtRoomSize1Point2IsQuickAndSized() {
        let layout = RoomLayout(roomSize: 1.2)
        let source = StandardMeshes(layout: layout)
        let start = Date()
        let mesh = source.mesh(for: StandardMeshes.roomKey(.spiral))
        let seconds = Date().timeIntervalSince(start)
        let triangles = mesh.indices.count / 3
        print("Bake of one room at roomSize 1.2: \(mesh.vertices.count) vertices, \(triangles) triangles, \(String(format: "%.3f", seconds)) s")
        // Measured at about 0.6 s alone. The limit is loose so that a busy CI machine does not
        // fail it; it is there to catch a bake that has become ten times slower.
        XCTAssertLessThan(seconds, 10.0)
    }
}
