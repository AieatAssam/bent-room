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
        XCTAssertTrue((strips.light + strips.dark).allSatisfy { $0.y == 0 })
    }

    /// Two points make one segment, which is two triangles of light and two of dark. Repeated points add nothing.
    func testPathHasOneSegmentPerDistinctStep() {
        let path = FloorPathStrips(points: [Vec2(0.5, 0.5), Vec2(0.5, 0.5), Vec2(1.5, 0.5), Vec2(1.5, 0.5)])
        XCTAssertEqual(path.light.count, 6)
        XCTAssertEqual(path.dark.count, 6)
        XCTAssertTrue((path.light + path.dark).allSatisfy { $0.x.isFinite && $0.z.isFinite })
    }

    /// Points every 5 cm round a corner. The dark edge is drawn at partial opacity, so a floor point under two
    /// dark strips would darken twice: a bead at each point. No sampled floor point may be under two.
    func testWalkedPathDarkEdgesDoNotOverlapAroundACorner() {
        var points: [Vec2] = []
        for step in 0...20 {
            points.append(Vec2(Double(step) * 0.05, 0))
        }
        for step in 1...20 {
            points.append(Vec2(1, Double(step) * 0.05))
        }
        let dark = FloorPathStrips(points: points).dark
        var deepest = 0
        // A step that is not a multiple of the 5 cm spacing, so that no sample lies exactly on a joint's edge.
        for x in stride(from: -0.0487, through: 1.06, by: 0.00537) {
            for y in stride(from: -0.0493, through: 1.06, by: 0.00537) {
                deepest = max(deepest, triangleCount(dark, x: Float(x), y: Float(y)))
            }
        }
        XCTAssertLessThanOrEqual(deepest, 1)
    }

    /// Every point of the walked line is lit by some light strip, joints included.
    func testWalkedPathLightIsLitAlongItsLengthAndAtItsBend() {
        let points = [Vec2(0, 0), Vec2(0.5, 0), Vec2(0.5, 0.5)]
        let light = FloorPathStrips(points: points).light
        XCTAssertTrue(covers(light, x: 0.25, y: 0))
        XCTAssertTrue(covers(light, x: 0.5, y: 0.25))
        XCTAssertTrue(covers(light, x: 0.5, y: 0))
        XCTAssertFalse(covers(light, x: 0.25, y: 0.2))
        let outside = FloorGridStrips.outlineWidth / 2 - 0.002
        XCTAssertTrue(covers(light, x: 0.5 + outside, y: -outside), "the outer corner of the newest bend is filled")
    }

    /// A player who stands still trembles, so the newest step can point straight back. The line must stay a line.
    func testASharpStepBackDrawsNoSpike() {
        let reach = (FloorGridStrips.outlineWidth / 2 + FloorLineStrips.edgeWidth) * 1.5
        for degrees in stride(from: 90.0, through: 270, by: 1) {
            let angle = degrees * .pi / 180
            let newest = Vec2(0.5 + 0.01 * cos(angle), 0.01 * sin(angle))
            let path = FloorPathStrips(points: [Vec2(0, 0), Vec2(0.5, 0), newest])
            for vertex in path.light + path.dark {
                XCTAssertTrue(vertex.x < 0.5 + reach && abs(vertex.z) < reach, "a spike at \(degrees) degrees: \(vertex)")
            }
        }
    }

    func testPathWithOnePointHasNoStrips() {
        let path = FloorPathStrips(points: [Vec2(0.5, 0.5)])
        XCTAssertTrue(path.light.isEmpty && path.dark.isEmpty)
    }
}
