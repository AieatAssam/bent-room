import BentAR
@testable import BentUI
import BentWorld
import XCTest

/// The floor grid's strips, checked on the floor itself: a point is on a line when some light
/// strip covers it. Projection to the screen is tested with the renderer.
final class FloorGridStripsTests: XCTestCase {
    /// Two-by-two cells of one metre: outline at 0 and 2 m, one cell line at 1 m each way.
    private let strips = FloorGridStrips(area: PlayArea(grid: PlayGrid(columns: 2, rows: 2), cellSize: 1))

    /// Whether plan point (x, y) lies inside any triangle of `triangles`, seen from above.
    private func covers(_ triangles: [SIMD3<Float>], x: Float, y: Float) -> Bool {
        triangleCount(triangles, x: x, y: y) > 0
    }

    /// How many triangles of `triangles` contain plan point (x, y), seen from above.
    private func triangleCount(_ triangles: [SIMD3<Float>], x: Float, y: Float) -> Int {
        stride(from: 0, to: triangles.count, by: 3).filter { index in
            let a = SIMD2(triangles[index].x, -triangles[index].z)
            let b = SIMD2(triangles[index + 1].x, -triangles[index + 1].z)
            let c = SIMD2(triangles[index + 2].x, -triangles[index + 2].z)
            let p = SIMD2(x, y)
            let s1 = cross(b - a, p - a)
            let s2 = cross(c - b, p - b)
            let s3 = cross(a - c, p - c)
            let hasNegative = s1 < 0 || s2 < 0 || s3 < 0
            let hasPositive = s1 > 0 || s2 > 0 || s3 > 0
            return !(hasNegative && hasPositive)
        }.count
    }

    private func cross(_ u: SIMD2<Float>, _ v: SIMD2<Float>) -> Float {
        u.x * v.y - u.y * v.x
    }

    func testPointsOnCellLinesAreLit() {
        XCTAssertTrue(covers(strips.light, x: 1, y: 0.5))
        XCTAssertTrue(covers(strips.light, x: 0.5, y: 1))
    }

    func testPointsBetweenLinesAreNotLit() {
        XCTAssertFalse(covers(strips.light, x: 0.5, y: 0.5))
        XCTAssertFalse(covers(strips.light, x: 1.5, y: 1.5))
        XCTAssertFalse(covers(strips.dark, x: 0.5, y: 0.5))
    }

    func testOutlineIsLitOnItsEdges() {
        XCTAssertTrue(covers(strips.light, x: 0, y: 0.5))
        XCTAssertTrue(covers(strips.light, x: 2, y: 1.5))
        XCTAssertTrue(covers(strips.light, x: 0.5, y: 2))
    }

    func testOutlineIsWiderThanCellLines() {
        let inside = FloorGridStrips.outlineWidth / 2 - 0.005
        XCTAssertTrue(covers(strips.light, x: inside, y: 0.5))
        XCTAssertFalse(covers(strips.light, x: 1 + FloorGridStrips.cellLineWidth / 2 + 0.005, y: 0.5))
    }

    func testDarkEdgeShowsBesideEachLightLine() {
        let beyondLight = FloorGridStrips.cellLineWidth / 2 + 0.005
        XCTAssertFalse(covers(strips.light, x: 1 + beyondLight, y: 0.5))
        XCTAssertTrue(covers(strips.dark, x: 1 + beyondLight, y: 0.5))
    }

    func testStripsLieOnTheFloor() {
        XCTAssertTrue((strips.surface + strips.light + strips.dark).allSatisfy { $0.y == 0 })
    }

    func testTheSurfaceCoversThePlayAreaOnceAndNothingOutside() {
        // Steps that miss the diagonal the two triangles share, where a point is in both.
        for x in stride(from: Float(-0.25), through: 2.25, by: 0.31) {
            for y in stride(from: Float(-0.23), through: 2.25, by: 0.29) {
                let inside = x > 0 && x < 2 && y > 0 && y < 2
                XCTAssertEqual(triangleCount(strips.surface, x: x, y: y), inside ? 1 : 0, "(\(x), \(y))")
            }
        }
    }
}
