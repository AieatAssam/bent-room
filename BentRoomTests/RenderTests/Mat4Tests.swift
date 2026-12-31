import XCTest
import BentWorld
import BentRender

final class Mat4Tests: XCTestCase {
    private func assertClose(_ a: Mat4, _ b: Mat4, accuracy: Float = 1e-4, line: UInt = #line) {
        for c in 0..<4 { for r in 0..<4 {
            XCTAssertEqual(a.columns[c][r], b.columns[c][r], accuracy: accuracy, "column \(c) row \(r)", line: line)
        } }
    }

    func testInverseUndoesAMixedTransform() {
        let m = Mat4.translation(SIMD3(1, -2, 3)) * .rotationY(0.7) * .rotationX(-0.3) * .scale(SIMD3(2, 1, -1))
        assertClose(m * m.inverse, .identity)
        let p = Mat4.perspective(verticalFieldOfView: 1.1, aspect: 0.5, near: 0.01, far: 30)
        assertClose(p * p.inverse, .identity, accuracy: 1e-3)
    }

    func testPerspectiveMapsNearToZeroAndFarToOne() {
        let p = Mat4.perspective(verticalFieldOfView: 1, aspect: 1, near: 0.01, far: 30)
        let near = p * SIMD4<Float>(0, 0, -0.01, 1)
        let far = p * SIMD4<Float>(0, 0, -30, 1)
        XCTAssertEqual(near.z / near.w, 0, accuracy: 1e-5)
        XCTAssertEqual(far.z / far.w, 1, accuracy: 1e-5)
    }

    func testPlacementMatrixAgreesWithPlanView() {
        for turns in 0..<4 { for mirrored in [false, true] {
            let placement = Placement(transform: D4(quarterTurns: turns, mirrored: mirrored), offset: Vec2(1.5, -2))
            let plan = placement.apply(Vec2(0.3, 0.4))
            let p = Mat4(placement).transformPoint(SIMD3(0.3, 1.2, -0.4))
            XCTAssertEqual(p.x, Float(plan.x), accuracy: 1e-5)
            XCTAssertEqual(p.y, 1.2, accuracy: 1e-5)
            XCTAssertEqual(p.z, Float(-plan.y), accuracy: 1e-5)
        } }
    }

    func testRotationYTurnsAnticlockwiseInPlan() {
        // A quarter turn takes plan east (+x) to plan north (−z).
        let p = Mat4.rotationY(.pi / 2).transformPoint(SIMD3(1, 0, 0))
        XCTAssertEqual(p.x, 0, accuracy: 1e-6)
        XCTAssertEqual(p.z, -1, accuracy: 1e-6)
    }
}
