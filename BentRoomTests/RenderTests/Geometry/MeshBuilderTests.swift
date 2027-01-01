@testable import BentRender
import BentWorld
import XCTest

final class MeshBuilderTests: XCTestCase {
    private let layout = RoomLayout(roomSize: 1.2)

    /// The room mesh with every side, on the fine grid only: what the room cost before hidden sides and
    /// coarse grids were left out.
    private func fullRoomMesh(_ object: ObjectKind, layout: RoomLayout, baker: LightBaker) -> Mesh {
        MeshBuilder.mesh(pieces: RoomStructure.pieces(layout: layout, object: object), baker: baker,
                         uniformSpacing: nil)
    }

    /// The room mesh that `RoomStructure.boxes` describes: hidden sides left out, and uniform faces coarse.
    private func leanRoomMesh(_ object: ObjectKind, layout: RoomLayout, baker: LightBaker,
                              uniformSpacing: Float?) -> Mesh {
        MeshBuilder.mesh(boxes: RoomStructure.boxes(layout: layout, object: object), baker: baker,
                         uniformSpacing: uniformSpacing)
    }

    /// Hidden sides alone take a room's vertices down by at least a tenth, and uniform faces on the
    /// coarse grid take off at least a further tenth, so the whole saving is at least 30% in every object.
    func testRoomMeshHasAtLeastThirtyPercentFewerVerticesThanTheFullMesh() {
        for object in ObjectKind.allCases {
            let baker = LightBaker(pieces: RoomStructure.pieces(layout: layout, object: object), layout: layout)
            let full = fullRoomMesh(object, layout: layout, baker: baker).vertices.count
            let hidden = leanRoomMesh(object, layout: layout, baker: baker, uniformSpacing: nil).vertices.count
            let lean = leanRoomMesh(object, layout: layout, baker: baker, uniformSpacing: MeshBuilder.uniformSpacing)
                .vertices.count
            // What StandardMeshes builds today: every side, with uniform faces coarse.
            let built = MeshBuilder.mesh(pieces: RoomStructure.pieces(layout: layout, object: object), baker: baker)
                .vertices.count
            print("Room \(object): \(full) vertices full, \(hidden) without hidden sides, \(lean) without hidden sides "
                + "or fine uniform faces (\(Double(lean) / Double(full) * 100) per cent of full), \(built) as built by pieces")
            XCTAssertLessThan(hidden, full, "\(object): hidden sides should remove vertices")
            XCTAssertLessThan(lean, hidden, "\(object): coarse uniform faces should remove vertices")
            XCTAssertLessThanOrEqual(Double(lean), 0.7 * Double(full), "\(object): saving is under 30 per cent")
        }
    }

    /// Every hidden side is either buried: the space just beyond it lies inside another box of the room, as
    /// a stub's end lies inside the corner pillar, or it is the floor's underside or the ceiling's top.
    /// This holds for every turn, so a wrongly turned side would fail.
    func testEveryHiddenSideIsCoveredByAnotherBoxOrIsTheFloorUndersideOrCeilingTop() {
        let top = RoomDimensions.wallHeight
        for object in ObjectKind.allCases {
            let boxes = RoomStructure.boxes(layout: layout, object: object)
            var checked = 0
            for (index, box) in boxes.enumerated() {
                for face in box.piece.faces where box.hidden.contains(HiddenFaces.side(normal: face.normal)) {
                    checked += 1
                    let outside = face.centre + face.normal * 0.001
                    let isFloorUnderside = face.normal.y < -0.5 && abs(box.piece.centre.y - box.piece.halfSize.y + RoomDimensions.floorThickness) < 1e-4
                    let isCeilingTop = face.normal.y > 0.5 && abs(box.piece.centre.y + box.piece.halfSize.y - (top + RoomDimensions.ceilingThickness)) < 1e-4
                    let isBuried = boxes.indices.contains { other in
                        other != index && contains(boxes[other].piece, outside)
                    }
                    XCTAssertTrue(isBuried || isFloorUnderside || isCeilingTop,
                                  "\(object): a hidden side of the box at \(box.piece.centre) is open to the room")
                }
            }
            XCTAssertGreaterThan(checked, 0)
        }
    }

    private func contains(_ piece: CardPiece, _ point: SIMD3<Float>) -> Bool {
        let d = point - piece.centre
        let tolerance: Float = 1e-5
        return abs(d.x) < piece.halfSize.x - tolerance && abs(d.y) < piece.halfSize.y - tolerance
            && abs(d.z) < piece.halfSize.z - tolerance
    }

    /// Room pictures from inside rooms, at seeded random poses in all three levels, are the same with the
    /// lean room meshes as with the full ones, within the tolerance the Metal tests use.
    func testReferencePicturesFromInsideRoomsAreUnchanged() {
        for setup in LevelSetup.all() {
            var fullRooms: [ObjectKind: Mesh] = [:]
            var leanRooms: [ObjectKind: Mesh] = [:]
            for look in setup.looks where fullRooms[look.object] == nil {
                let baker = LightBaker(pieces: RoomStructure.pieces(layout: setup.layout, object: look.object),
                                       layout: setup.layout)
                fullRooms[look.object] = fullRoomMesh(look.object, layout: setup.layout, baker: baker)
                leanRooms[look.object] = leanRoomMesh(look.object, layout: setup.layout, baker: baker,
                                                      uniformSpacing: MeshBuilder.uniformSpacing)
            }
            let full = ReferenceCaster(meshes: setup.meshSource(rooms: { fullRooms[$0]! }), graph: setup.graph,
                                       depthLimit: Visibility.defaultDepthLimit)
            let lean = ReferenceCaster(meshes: setup.meshSource(rooms: { leanRooms[$0]! }), graph: setup.graph,
                                       depthLimit: Visibility.defaultDepthLimit)
            var rng = SplitMix64(seed: 41)
            for _ in 0..<8 {
                let scene = SceneBuilder.scene(randomInput(setup, using: &rng))
                let difference = PictureDifference(full.render(scene, width: 24, height: 24),
                                                   lean.render(scene, width: 24, height: 24))
                print("Lean rooms \(setup.name): mean \(difference.meanAbsolute) of 255, "
                    + "fraction over \(difference.fractionOver)")
                XCTAssertTrue(difference.isWithinTolerance, "\(setup.name): lean rooms change the picture")
            }
        }
    }
}
