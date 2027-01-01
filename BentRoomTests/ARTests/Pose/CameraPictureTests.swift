import BentAR
import BentWorld
import Foundation
import XCTest

final class CameraPictureTests: XCTestCase {
    func testAPortraitViewOfTheSameShapeShowsTheWholeImage() {
        // A quarter turn with no enlargement: the image's width runs down the view.
        let share = CameraPicture.shownShare(a: 0, b: 1, c: -1, d: 0)
        XCTAssertEqual(share.width, 1, accuracy: 1e-9)
        XCTAssertEqual(share.height, 1, accuracy: 1e-9)
    }

    func testAnEnlargedImageShowsLessOfItself() {
        // The image's width is drawn twice as long as the view is tall, so half of it shows.
        let share = CameraPicture.shownShare(a: 0, b: 2, c: -1.25, d: 0)
        XCTAssertEqual(share.width, 0.5, accuracy: 1e-9)
        XCTAssertEqual(share.height, 0.8, accuracy: 1e-9)
    }

    func testTheLensAndTheProjectionGiveTheSameAngle() {
        let up = Double.pi / 3
        let projection = Mat4.perspective(verticalFieldOfView: Float(up), aspect: 0.75, near: 0.01, far: 30)
        // The same lens in pixels, for a picture 1440 pixels tall.
        let focal = 720 / tan(up / 2)
        XCTAssertEqual(CameraPicture.fieldOfView(projection: projection).up, 60, accuracy: 1e-3)
        XCTAssertEqual(CameraPicture.fieldOfView(projection: projection).across,
                       CameraPicture.fieldOfView(length: 1080, focal: focal), accuracy: 1e-3)
    }
}
