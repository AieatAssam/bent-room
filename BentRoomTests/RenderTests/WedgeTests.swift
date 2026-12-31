import XCTest
import BentWorld
import BentRender

final class WedgeTests: XCTestCase {
    /// The first quadrant: from east (right) anticlockwise to north (left).
    private let firstQuadrant = Wedge.sector(right: Vec2(1, 0), left: Vec2(0, 1))

    /// How many random sectors and directions the random tests check.
    private let randomWedgeCount = 200
    private let randomDirectionCount = 50

    func testContainsInsideAndOutsideSector() {
        XCTAssertTrue(firstQuadrant.contains(Vec2(1, 1)))
        XCTAssertTrue(firstQuadrant.contains(Vec2(0.01, 5)))
        XCTAssertFalse(firstQuadrant.contains(Vec2(-1, 1)))
        XCTAssertFalse(firstQuadrant.contains(Vec2(0, -1)))
        XCTAssertFalse(firstQuadrant.contains(Vec2(1, -0.1)))
        XCTAssertFalse(firstQuadrant.contains(Vec2(-1, -1)))
    }

    func testContainsIncludesBoundaries() {
        XCTAssertTrue(firstQuadrant.contains(Vec2(1, 0)))
        XCTAssertTrue(firstQuadrant.contains(Vec2(0, 1)))
    }

    func testFullContainsEverything() {
        for direction in [Vec2(1, 0), Vec2(-3, 2), Vec2(0, -0.5)] {
            XCTAssertTrue(Wedge.full.contains(direction))
        }
    }

    func testIntersectionWithFullIsTheOther() {
        XCTAssertEqual(Wedge.full.intersection(firstQuadrant), firstQuadrant)
        XCTAssertEqual(firstQuadrant.intersection(.full), firstQuadrant)
        XCTAssertEqual(Wedge.full.intersection(.full), .full)
    }

    func testNestedIntersectionKeepsInnerBoundaries() {
        // Sector from about 27 to 63 degrees, lying wholly inside the first quadrant.
        let nested = Wedge.sector(right: Vec2(1, 0.5), left: Vec2(0.5, 1))
        XCTAssertEqual(firstQuadrant.intersection(nested), nested)
        XCTAssertEqual(nested.intersection(firstQuadrant), nested)
    }

    func testPartialOverlapTakesLaterRightAndEarlierLeft() {
        // Sector from 0 to 90 degrees, and from 45 to 135 degrees.
        let other = Wedge.sector(right: Vec2(1, 1), left: Vec2(-1, 1))
        XCTAssertEqual(firstQuadrant.intersection(other),
                       .sector(right: Vec2(1, 1), left: Vec2(0, 1)))
        XCTAssertEqual(other.intersection(firstQuadrant),
                       .sector(right: Vec2(1, 1), left: Vec2(0, 1)))
    }

    func testDisjointSectorsGiveNil() {
        let lowAngles = Wedge.sector(right: Vec2(1, 0), left: Vec2(1, 0.5))
        let highAngles = Wedge.sector(right: Vec2(-1, 1), left: Vec2(-1, 2))
        XCTAssertNil(lowAngles.intersection(highAngles))
        XCTAssertNil(highAngles.intersection(lowAngles))
    }

    func testSectorsThatOnlyTouchGiveNil() {
        // First quadrant and the second quadrant share only the north ray.
        let secondQuadrant = Wedge.sector(right: Vec2(0, 1), left: Vec2(-1, 0))
        XCTAssertNil(firstQuadrant.intersection(secondQuadrant))
        XCTAssertNil(secondQuadrant.intersection(firstQuadrant))
    }

    func testThroughSeesDoorwayFromNearSide() {
        // An east doorway at x = 1 spanning y from -0.5 to 0.5, seen from the origin.
        let wedge = Wedge.through(from: .zero, left: Vec2(1, 0.5), right: Vec2(1, -0.5))
        XCTAssertEqual(wedge, .sector(right: Vec2(1, -0.5), left: Vec2(1, 0.5)))
        XCTAssertTrue(wedge?.contains(Vec2(1, 0)) ?? false)
        XCTAssertFalse(wedge?.contains(Vec2(-1, 0)) ?? true)
    }

    func testThroughIsNilOnFarSide() {
        XCTAssertNil(Wedge.through(from: Vec2(2, 0), left: Vec2(1, 0.5), right: Vec2(1, -0.5)))
    }

    func testThroughIsNilOnTheLine() {
        XCTAssertNil(Wedge.through(from: Vec2(1, 0), left: Vec2(1, 0.5), right: Vec2(1, -0.5)))
    }

    func testThroughIsNilWhenJamsAreSwapped() {
        // Swapping the jams gives the wrong orientation from the near side.
        XCTAssertNil(Wedge.through(from: .zero, left: Vec2(1, -0.5), right: Vec2(1, 0.5)))
    }

    func testFullHasNoClipNormals() {
        XCTAssertNil(Wedge.full.clipNormals)
    }

    func testClipNormalsAreUnitAndInward() {
        guard let normals = firstQuadrant.clipNormals else {
            XCTFail("a sector must have clip normals")
            return
        }
        let (first, second) = normals
        XCTAssertEqual(first.length, 1, accuracy: 1e-12)
        XCTAssertEqual(second.length, 1, accuracy: 1e-12)
        XCTAssertTrue(first.dot(Vec2(1, 1)) > 0)
        XCTAssertTrue(second.dot(Vec2(1, 1)) > 0)
    }

    func testClipNormalsAgreeWithContainsForRandomWedges() {
        var rng = SplitMix64(seed: 1)
        var checked = 0
        while checked < randomWedgeCount {
            let eye = Vec2(Double.random(in: -1...1, using: &rng), Double.random(in: -1...1, using: &rng))
            let left = Vec2(Double.random(in: -2...2, using: &rng), Double.random(in: -2...2, using: &rng))
            let right = Vec2(Double.random(in: -2...2, using: &rng), Double.random(in: -2...2, using: &rng))
            guard let wedge = Wedge.through(from: eye, left: left, right: right),
                  let normals = wedge.clipNormals else {
                continue
            }
            let (first, second) = normals
            checked += 1
            for _ in 0..<randomDirectionCount {
                let point = Vec2(Double.random(in: -3...3, using: &rng), Double.random(in: -3...3, using: &rng))
                let relative = point - eye
                let clipped = first.dot(relative) >= 0 && second.dot(relative) >= 0
                XCTAssertEqual(clipped, wedge.contains(relative), "eye=\(eye) point=\(point)")
            }
        }
    }
}
