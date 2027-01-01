import BentAR
import XCTest

final class LevelKindTests: XCTestCase {
    func testGridSidesMatchTheLevelTable() {
        XCTAssertEqual(LevelKind.loop.gridSide, 2)
        XCTAssertEqual(LevelKind.flip.gridSide, 2)
        XCTAssertEqual(LevelKind.bent.gridSide, 3)
    }
}
