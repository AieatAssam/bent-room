import XCTest
import BentWorld

final class D4Tests: XCTestCase {
    /// All eight symmetries of the square.
    private var allElements: [D4] {
        (0..<4).flatMap { turns in [false, true].map { D4(quarterTurns: turns, mirrored: $0) } }
    }

    private let sampleVectors = [Vec2(1, 0), Vec2(0, 1), Vec2(1, 2), Vec2(-3, 0.5)]

    func testComposedAppliesOtherFirst() {
        for a in allElements {
            for b in allElements {
                for v in sampleVectors {
                    XCTAssertEqual(a.composed(with: b).apply(v), a.apply(b.apply(v)),
                                   "a=\(a) b=\(b) v=\(v)")
                }
            }
        }
    }

    func testComposedAgreesOnEdges() {
        for a in allElements {
            for b in allElements {
                for edge in Edge.allCases {
                    XCTAssertEqual(a.composed(with: b).apply(edge), a.apply(b.apply(edge)),
                                   "a=\(a) b=\(b) edge=\(edge)")
                }
            }
        }
    }

    func testInverseUndoesApplyOnVectorsAndEdges() {
        for a in allElements {
            XCTAssertEqual(a.composed(with: a.inverse), .identity, "a=\(a)")
            XCTAssertEqual(a.inverse.composed(with: a), .identity, "a=\(a)")
            for v in sampleVectors {
                XCTAssertEqual(a.inverse.apply(a.apply(v)), v, "a=\(a) v=\(v)")
            }
            for edge in Edge.allCases {
                XCTAssertEqual(a.inverse.apply(a.apply(edge)), edge, "a=\(a) edge=\(edge)")
            }
        }
    }

    func testEdgeActionAgreesWithDirectionAction() {
        for a in allElements {
            for edge in Edge.allCases {
                XCTAssertEqual(a.apply(edge).direction, a.apply(edge.direction),
                               "a=\(a) edge=\(edge)")
            }
        }
    }
}
