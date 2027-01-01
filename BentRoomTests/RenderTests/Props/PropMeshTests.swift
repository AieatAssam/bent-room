import XCTest
import BentWorld
@testable import BentRender

final class PropMeshTests: XCTestCase {
    private let epsilon: Float = 1e-4
    private let standard = StandardMeshes(layout: RoomLayout(roomSize: 1.2))

    private var allPropKeys: [MeshKey] {
        [PropKeys.lantern, PropKeys.figure, PropKeys.key, PropKeys.lock, PropKeys.beacon,
         PropKeys.thread, PropKeys.keyStand, PropKeys.pillarRing, PropKeys.guideMarker, PropKeys.guidePath]
            + (1...PropKeys.maximumChalkCount).map(PropKeys.chalk)
    }

    private func bounds(_ mesh: Mesh) -> (min: SIMD3<Float>, max: SIMD3<Float>) {
        var low = SIMD3<Float>(repeating: .greatestFiniteMagnitude)
        var high = SIMD3<Float>(repeating: -.greatestFiniteMagnitude)
        for v in mesh.vertices {
            low = pointwiseMin(low, v.position)
            high = pointwiseMax(high, v.position)
        }
        return (low, high)
    }

    // MARK: Every key resolves to a valid mesh

    func testEveryPropKeyResolvesToAValidMesh() {
        for key in allPropKeys {
            let mesh = standard.mesh(for: key)
            XCTAssertFalse(mesh.vertices.isEmpty, "\(key.name) has no vertices")
            XCTAssertFalse(mesh.indices.isEmpty, "\(key.name) has no triangles")
            XCTAssertEqual(mesh.indices.count % 3, 0, "\(key.name) indices are not whole triangles")
            XCTAssertTrue(mesh.indices.allSatisfy { Int($0) < mesh.vertices.count }, "\(key.name) index out of range")
            for v in mesh.vertices {
                XCTAssertGreaterThanOrEqual(v.light, 0, "\(key.name) light")
                XCTAssertLessThanOrEqual(v.light, 1, "\(key.name) light")
                XCTAssertGreaterThanOrEqual(v.position.y, -epsilon, "\(key.name) below the floor at \(v.position)")
            }
        }
    }

    func testNonPropKeysAreNotPropMeshes() {
        XCTAssertNil(PropMeshes.mesh(for: StandardMeshes.doorKey))
        XCTAssertNil(PropMeshes.mesh(for: MeshKey("prop/chalk/6")))
        XCTAssertNil(PropMeshes.mesh(for: MeshKey("prop/unknown")))
    }

    // MARK: Sizes

    func testFigureIsDrawnAtItsScaleAboutTheFloorAndFitsItsFootprint() {
        let box = bounds(standard.mesh(for: PropKeys.figure))
        let cutHeight = FigureMesh.shoulderHeight + FigureMesh.neckHeight + 2 * FigureMesh.headHalf
        XCTAssertEqual(box.max.y, cutHeight * FigureMesh.scale, accuracy: epsilon)
        XCTAssertEqual(box.min.y, 0, accuracy: epsilon, "the figure stands on the floor")
        XCTAssertLessThanOrEqual(box.max.x - box.min.x, 0.5)
        XCTAssertLessThanOrEqual(box.max.z - box.min.z, 0.5)
    }

    func testFloorSignChalkAndThreadStackInThatOrder() {
        let signTop = SignMesh.pieces(glyph: .two, layout: RoomLayout(roomSize: 1.2))
            .filter { $0.centre.y < FloorLayers.signTop }
            .flatMap { $0.corners }.map { $0.y }.max() ?? 0
        XCTAssertEqual(signTop, FloorLayers.signTop, accuracy: epsilon)
        XCTAssertLessThan(FloorLayers.signTop, FloorLayers.chalkTop)
        XCTAssertLessThan(FloorLayers.chalkTop, FloorLayers.threadTop)
        XCTAssertTrue(ChalkMesh.pieces(count: 5).allSatisfy { $0.material == .chalk })
        XCTAssertTrue(ThreadMesh.pieces().allSatisfy { $0.material == .prop })
    }

    func testLanternIsSmallAndStandsOnTheFloor() {
        let box = bounds(standard.mesh(for: PropKeys.lantern))
        XCTAssertLessThanOrEqual(box.max.y, 0.35)
        XCTAssertEqual(box.min.y, 0, accuracy: epsilon)
    }

    func testKeyIsAFlatKeyLengthOnTheOrigin() {
        let box = bounds(standard.mesh(for: PropKeys.key))
        let length = box.max.x - box.min.x
        XCTAssertGreaterThanOrEqual(length, 0.2)
        XCTAssertLessThanOrEqual(length, 0.3)
        XCTAssertLessThanOrEqual(box.max.y, 0.021, "key is 2 cm thick")
        XCTAssertEqual((box.min.x + box.max.x) / 2, 0, accuracy: 1e-4, "key is centred along its length")
    }

    func testLockIsWaistHighWithTheKeyholeOnItsPlate() {
        let box = bounds(standard.mesh(for: PropKeys.lock))
        XCTAssertGreaterThanOrEqual(box.max.y, 0.85)
        XCTAssertLessThanOrEqual(box.max.y, 0.95)
        XCTAssertLessThanOrEqual(box.max.z - box.min.z, 0.2, "the plate is 20 cm across")
        XCTAssertLessThanOrEqual(box.max.x - box.min.x, 0.26, "the plate is as long as the keyhole")
    }

    func testKeyStandRunsFromTheFloorToTheHeightTheKeyRestsAt() {
        let box = bounds(standard.mesh(for: PropKeys.keyStand))
        XCTAssertEqual(box.min.y, 0, accuracy: epsilon, "the stand stands on the floor")
        XCTAssertEqual(box.max.y, KeyStandMesh.height, accuracy: epsilon, "the flat top is where the key lies")
        XCTAssertLessThanOrEqual(box.max.x - box.min.x, 0.2, "a thin stand, not a table")
        XCTAssertEqual(KeyStandMesh.height, 1.0, accuracy: epsilon, "the level puts the key at this height")
    }

    func testPillarRingIsFlatAndSurroundsThePillarsFoot() {
        let box = bounds(standard.mesh(for: PropKeys.pillarRing))
        XCTAssertLessThanOrEqual(box.max.y, 0.004, "chalk on the floor")
        XCTAssertEqual(box.min.x, -PillarRingMesh.outerHalf, accuracy: epsilon)
        XCTAssertEqual(box.max.x, PillarRingMesh.outerHalf, accuracy: epsilon)
        XCTAssertEqual(box.min.z, -PillarRingMesh.outerHalf, accuracy: epsilon)
        XCTAssertEqual(box.max.z, PillarRingMesh.outerHalf, accuracy: epsilon)
        let inside = PillarRingMesh.outerHalf - PillarRingMesh.lineWidth
        XCTAssertGreaterThanOrEqual(inside, Float(RoomLayout.pillarSide / 2) + 0.05,
                                    "floor shows between the pillar and the ring, so the pillar does not hide it")
        XCTAssertTrue(PillarRingMesh.pieces().allSatisfy { $0.material == .chalk },
                      "white chalk in every room, not the room's own sign colour")
    }

    func testBeaconIsAboutOneAndAHalfMetresTall() {
        let box = bounds(standard.mesh(for: PropKeys.beacon))
        XCTAssertGreaterThanOrEqual(box.max.y, 1.5)
        XCTAssertLessThanOrEqual(box.max.y, 1.7)
    }

    func testThreadSpansExactlyOneMetreAlongX() {
        let box = bounds(standard.mesh(for: PropKeys.thread))
        XCTAssertEqual(box.min.x, 0, accuracy: 1e-6)
        XCTAssertEqual(box.max.x, 1, accuracy: 1e-6)
        XCTAssertLessThanOrEqual(box.max.z - box.min.z, 0.02)
        XCTAssertEqual(box.max.y, FloorLayers.threadTop, accuracy: epsilon)
    }

    func testChalkStrokesAreSixteenCentimetresLong() {
        for count in 1...PropKeys.maximumChalkCount {
            let box = bounds(standard.mesh(for: PropKeys.chalk(count)))
            XCTAssertEqual(box.max.y, FloorLayers.chalkTop, accuracy: epsilon)
            XCTAssertLessThanOrEqual(box.max.z - box.min.z, 0.17, "\(count) strokes")
        }
    }

    // MARK: Chirality

    func testFigureLanternKeyAndLockAreNotMirrorSymmetric() {
        XCTAssertNotEqual(signatures(FigureMesh.pieces()), signatures(FigureMesh.pieces().map(flipNorthSouth)))
        XCTAssertNotEqual(signatures(LanternMesh.pieces()), signatures(LanternMesh.pieces().map(flipNorthSouth)))
        XCTAssertNotEqual(signatures(KeyMesh.pieces()), signatures(KeyMesh.pieces().map(flipNorthSouth)))
        XCTAssertNotEqual(signatures(LockMesh.pieces()), signatures(LockMesh.pieces().map(flipNorthSouth)))
    }

    func testLockOutlineIsTheKeyOutlineFlippedNorthSouth() {
        let keyOutline = KeyMesh.pieces()
        let lockKeyhole = LockMesh.pieces().filter { $0.material == .sign }
        XCTAssertEqual(lockKeyhole.count, keyOutline.count)
        XCTAssertEqual(planSignatures(lockKeyhole), planSignatures(keyOutline.map(flipNorthSouth)))
        XCTAssertNotEqual(planSignatures(lockKeyhole), planSignatures(keyOutline))
    }

    // MARK: Figure

    func testFigureHoldsItsPhoneRaisedOnItsRightHand() {
        let phones = FigureMesh.pieces().filter { $0.material == .prop }
        XCTAssertEqual(phones.count, 1)
        let phone = phones[0]
        XCTAssertGreaterThan(phone.centre.z, 0, "the figure's right is the south side (+z) when facing east")
        XCTAssertGreaterThan(phone.centre.y, FigureMesh.legTop * FigureMesh.scale, "the phone is held up, above the hips")
    }

    func testMirroredFigureHoldsThePhoneOnTheOtherSide() {
        let phone = FigureMesh.pieces().first { $0.material == .prop }!
        let mirrored = flipNorthSouth(phone)
        XCTAssertLessThan(mirrored.centre.z, 0, "the mirrored figure holds its phone on the north side")
        XCTAssertEqual(mirrored.centre.y, phone.centre.y, accuracy: epsilon)
    }

    func testPhoneIsOneAndAHalfTimesItsFormerSize() {
        let phone = FigureMesh.pieces().first { $0.material == .prop }!
        XCTAssertEqual(phone.halfSize.y, 0.08 * 1.5, accuracy: epsilon, "the phone was 16 cm tall")
        XCTAssertEqual(phone.halfSize.z, 0.05 * 1.5, accuracy: epsilon, "the phone was 10 cm wide")
    }

    func testFigureHeadTorsoAndLimbsHaveSeparateTones() {
        let pieces = FigureMesh.pieces()
        let head = pieces.filter { $0.material == .figureHead }
        let limbs = pieces.filter { $0.material == .figureLimb }
        let torso = pieces.filter { $0.material == .figure }
        XCTAssertEqual(head.count, 1)
        XCTAssertEqual(limbs.count, 4, "two legs, the hanging arm and the raised arm")
        XCTAssertEqual(torso.count, 2, "the torso and the neck")
        XCTAssertEqual(head.first?.centre.y ?? 0, pieces.map { $0.centre.y }.max() ?? 0, accuracy: 0.2, "the head is the top of the figure")
    }

    // MARK: Chalk

    func testChalkCountsStrokesAndTheFifthCrossesOnADiagonal() {
        for count in 1...PropKeys.maximumChalkCount {
            XCTAssertEqual(ChalkMesh.pieces(count: count).count, count, "stroke count for \(count)")
        }
        let five = ChalkMesh.pieces(count: 5)
        let yawed = five.filter { $0.yaw != 0 }
        XCTAssertEqual(yawed.count, 1)
        XCTAssertNotEqual(yawed.first?.yaw ?? 0, 0)
    }

    // MARK: Helpers

    /// Mirror across the plan's north–south line (z → −z). Yaw is negated to match.
    private func flipNorthSouth(_ piece: CardPiece) -> CardPiece {
        var flipped = piece
        flipped.centre.z = -piece.centre.z
        flipped.yaw = -piece.yaw
        return flipped
    }

    /// Whole-piece signatures, rounded to 0.1 mm, sorted so that equal sets compare equal.
    private func signatures(_ pieces: [CardPiece]) -> [String] {
        pieces.map { signature($0, planOnly: false) }.sorted()
    }

    /// Plan-view signatures only (no height), for comparing pieces at different heights.
    private func planSignatures(_ pieces: [CardPiece]) -> [String] {
        pieces.map { signature($0, planOnly: true) }.sorted()
    }

    private func signature(_ piece: CardPiece, planOnly: Bool) -> String {
        func r(_ v: Float) -> Int { Int((v * 10_000).rounded()) }
        let c = piece.centre
        let h = piece.halfSize
        if planOnly {
            return "\(r(c.x)) \(r(c.z)) \(r(h.x)) \(r(h.z)) \(r(piece.yaw))"
        }
        return "\(r(c.x)) \(r(c.y)) \(r(c.z)) \(r(h.x)) \(r(h.y)) \(r(h.z)) \(r(piece.yaw))"
    }
}
