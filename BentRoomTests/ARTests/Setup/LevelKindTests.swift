import BentAR
import XCTest

final class LevelKindTests: XCTestCase {
    func testMinimumClearSidesMatchTheBrief() {
        XCTAssertEqual(LevelKind.loop.minimumClearSide, 2.0, accuracy: 1e-12)
        XCTAssertEqual(LevelKind.flip.minimumClearSide, 2.0, accuracy: 1e-12)
        XCTAssertEqual(LevelKind.bent.minimumClearSide, 2.7, accuracy: 1e-12)
    }

    func testGridSidesMatchTheLevelTable() {
        XCTAssertEqual(LevelKind.loop.gridSide, 2)
        XCTAssertEqual(LevelKind.flip.gridSide, 2)
        XCTAssertEqual(LevelKind.bent.gridSide, 3)
    }
}
