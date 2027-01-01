#if canImport(CoreVideo) && canImport(CoreGraphics)
import BentAR
import BentLevels
@testable import BentUI
import BentWorld
import CoreGraphics
import XCTest

@MainActor
final class SetupModelTests: XCTestCase {
    private let screenSize = CGSize(width: 390, height: 844)
    private let aimingButtons: [SetupModel.Screen.Action] = [.place]
    private let placedButtons: [SetupModel.Screen.Action] = [.itsClear, .moveIt]

    /// A setup, the camera that feeds it, and what it told the app.
    @MainActor
    private final class Rig {
        let feed = FakeCameraFeed()
        private(set) var setup: SetupModel!
        private(set) var dropped = 0
        private(set) var confirmed: SetupGuide.Confirmation?
        private(set) var said: [String] = []

        init(level: LevelKind = .loop, kept: KeptSpace? = nil) {
            setup = SetupModel(level: level, kept: kept, feed: feed,
                               startNewWorld: { [feed] in feed.startNewWorld() },
                               dropSpace: { [weak self] in self?.dropped += 1 },
                               onReady: { [weak self] in self?.confirmed = $0 })
            setup.onSpeech = { [weak self] in self?.said.append($0.text) }
        }

        func send(_ plan: Vec2, time: Double, tracking: TrackingQuality = .normal) {
            setup.receive(cameraPose(plan, time: time, tracking: tracking))
        }

        func place(side: Double = 2) {
            placeSquare(setup, side: side, send: setup.receive)
        }
    }

    /// The square kept from a level played on `side` metres.
    private func keptSpace(level: LevelKind = .loop, side: Double) throws -> KeptSpace {
        let rig = Rig(level: level)
        rig.place(side: side)
        rig.setup.perform(.itsClear)
        return try XCTUnwrap(rig.confirmed).kept
    }

    private func enabled(_ screen: SetupModel.Screen) -> [Bool] { screen.buttons.map(\.enabled) }

    // MARK: From the camera screen to play

    func testOneTurnAndTwoPressesReachPlayWithNoPlaneFound() {
        let rig = Rig()
        rig.send(.zero, time: 0)
        XCTAssertEqual(rig.setup.screen.instruction, Words.aimSquare)
        XCTAssertNil(rig.setup.screen.problem)
        XCTAssertEqual(rig.setup.screen.size, .init(side: "2.0 m", canShrink: false, canGrow: true),
                       "the square starts at the level's starting size")
        XCTAssertEqual(rig.setup.screen.buttons.map(\.action), aimingButtons)
        XCTAssertNotNil(rig.setup.content(viewportSize: screenSize).floorGrid, "the square is drawn while aiming")

        rig.setup.perform(.place)
        XCTAssertEqual(rig.setup.screen.instruction, Words.confirmQuestion)
        XCTAssertNil(rig.setup.screen.size)
        XCTAssertEqual(rig.setup.screen.buttons.map(\.action), placedButtons)
        XCTAssertEqual(enabled(rig.setup.screen), [true, true])
        XCTAssertNotNil(rig.setup.content(viewportSize: screenSize).floorGrid, "and once it is placed")

        rig.setup.perform(.itsClear)
        XCTAssertNotNil(rig.confirmed)
    }

    func testPlaceMoveAndPlaceAgainPlaysOnTheSecondSquare() throws {
        let rig = Rig()
        rig.place(side: 2.4)
        rig.setup.perform(.moveIt)
        XCTAssertEqual(rig.setup.screen.instruction, Words.aimSquare)
        XCTAssertEqual(rig.setup.screen.size?.side, "2.4 m", "the size the player chose stays")
        XCTAssertEqual(rig.feed.worldsStarted, 0, "the world is fine, so it is kept")
        rig.send(Vec2(5, 1), time: 1)
        rig.setup.perform(.place)
        rig.setup.perform(.itsClear)
        let frame = try XCTUnwrap(rig.confirmed).space.frame
        XCTAssertEqual((frame.origin - Vec2(3.8, 1)).length, 0, accuracy: 1e-5)
    }

    func testTheSizeButtonsChangeTheSquareThatIsDrawnAndStopAtTheLimits() {
        let rig = Rig(level: .bent)
        rig.send(.zero, time: 0)
        var sides = [rig.setup.screen.size?.side]
        while rig.setup.screen.size?.canGrow == true {
            rig.setup.perform(.larger)
            sides.append(rig.setup.screen.size?.side)
        }
        XCTAssertEqual(sides, ["2.7 m", "3.0 m", "3.3 m", "3.6 m", "3.9 m", "4.2 m", "4.5 m"])
        XCTAssertEqual(rig.setup.content(viewportSize: screenSize).floorGrid?.area.cellSize ?? 0, 1.5, accuracy: 1e-9)
        rig.setup.perform(.smaller)
        XCTAssertEqual(rig.setup.screen.size, .init(side: "4.2 m", canShrink: true, canGrow: true))
    }

    // MARK: Tracking

    func testEachReasonForPoorTrackingShowsAloneAndTheButtonsStayWhereTheyAre() {
        for loss in TrackingLoss.allCases where loss != .relocalising {
            let rig = Rig()
            rig.send(.zero, time: 0, tracking: .lost(loss))
            XCTAssertNil(rig.setup.screen.instruction, "\(loss)")
            XCTAssertEqual(rig.setup.screen.problem, Words.tracking(loss))
            XCTAssertEqual(rig.setup.screen.size, .init(side: "2.0 m", canShrink: false, canGrow: false))
            XCTAssertEqual(rig.setup.screen.buttons.map(\.action), aimingButtons)
            XCTAssertEqual(enabled(rig.setup.screen), [false])

            rig.place()
            rig.send(Vec2(1, 0), time: 2, tracking: .lost(loss))
            XCTAssertNil(rig.setup.screen.instruction, "\(loss)")
            XCTAssertEqual(rig.setup.screen.problem, Words.tracking(loss))
            XCTAssertEqual(rig.setup.screen.buttons.map(\.action), placedButtons)
            XCTAssertEqual(enabled(rig.setup.screen), [false, true], "Move it always works")
        }
    }

    func testAJumpAfterPlacingAsksForTheSquareAgainUntilItIsPlaced() {
        let rig = Rig()
        rig.place()
        rig.send(Vec2(1.5, 0), time: 1)
        XCTAssertEqual(rig.setup.screen.problem, Words.trackingJumped)
        XCTAssertEqual(rig.setup.screen.instruction, Words.aimSquare)
        XCTAssertEqual(rig.setup.screen.buttons.map(\.action), aimingButtons)
        XCTAssertEqual(rig.dropped, 1, "a square kept from before the jump is not on its ground either")

        rig.send(Vec2(1.5, 0), time: 2, tracking: .lost(.tooFast))
        XCTAssertEqual(rig.setup.screen.problem, Words.tracking(.tooFast), "poor tracking shows alone")
        rig.send(Vec2(1.5, 0), time: 3)
        XCTAssertEqual(rig.setup.screen.problem, Words.trackingJumped, "the reason stays")
        rig.setup.perform(.place)
        XCTAssertNil(rig.setup.screen.problem)
        XCTAssertEqual(rig.setup.screen.instruction, Words.confirmQuestion)
    }

    func testRelocalisingWhileAimingStartsOneNewWorldAndNeverAsksForTheOldView() {
        let rig = Rig()
        rig.send(.zero, time: 0)
        rig.setup.perform(.larger)
        for time in [1.0, 2, 30] {
            rig.send(.zero, time: time, tracking: .lost(.relocalising))
            XCTAssertEqual(rig.setup.screen.problem, Words.tracking(.starting))
        }
        XCTAssertEqual(rig.feed.worldsStarted, 1, "one new world for the whole relocalising")
        rig.send(.zero, time: 31)
        XCTAssertEqual(rig.setup.screen.size?.side, "2.2 m", "the size the player chose stays")
        XCTAssertEqual(rig.setup.screen.instruction, Words.aimSquare)
        rig.send(.zero, time: 32, tracking: .lost(.relocalising))
        XCTAssertEqual(rig.feed.worldsStarted, 2, "a later relocalising starts a new world again")
    }

    func testRelocalisingOncePlacedAsksForTheOldViewAndMoveItStartsANewWorld() {
        let rig = Rig()
        rig.feed.horizontalPlanes = [HorizontalPlane(height: 0.4, area: 4)]
        rig.place()
        for time in [1.0, 30] {
            rig.send(.zero, time: time, tracking: .lost(.relocalising))
            XCTAssertEqual(rig.setup.screen.problem, Words.tracking(.relocalising))
            XCTAssertEqual(rig.setup.screen.buttons.map(\.action), placedButtons)
            XCTAssertEqual(enabled(rig.setup.screen), [false, true])
        }
        XCTAssertEqual(rig.feed.worldsStarted, 0)

        // ARKit forgets the planes of the old world when it starts a new one.
        rig.feed.horizontalPlanes = []
        rig.setup.perform(.moveIt)
        XCTAssertEqual(rig.feed.worldsStarted, 1)
        XCTAssertEqual(rig.setup.screen.problem, Words.tracking(.starting))
        rig.send(.zero, time: 31, tracking: .lost(.relocalising))
        XCTAssertEqual(rig.feed.worldsStarted, 1, "a late pose from the old world starts no second one")

        // The new world's origin is elsewhere, which is not a jump, and the old floor is forgotten.
        rig.send(Vec2(4, 4), time: 32)
        XCTAssertNil(rig.setup.screen.problem)
        XCTAssertEqual(rig.setup.content(viewportSize: screenSize).floorGrid?.camera.eye.y ?? 0, 1.3, accuracy: 1e-5)
    }

    // MARK: A kept square

    func testAKeptSquareThatFitsIsShownAsPlacedAndWaitsForTracking() throws {
        let rig = Rig(level: .bent, kept: try keptSpace(side: 3))
        XCTAssertNil(rig.setup.screen.instruction, "the question waits for a trusted pose")
        XCTAssertEqual(rig.setup.screen.buttons.map(\.action), placedButtons)
        rig.send(Vec2(1, 1), time: 100, tracking: .lost(.relocalising))
        XCTAssertEqual(rig.setup.screen.problem, Words.tracking(.relocalising), "the old square is worth finding")
        XCTAssertEqual(rig.feed.worldsStarted, 0)
        rig.send(Vec2(1, 1), time: 101)
        XCTAssertEqual(rig.setup.screen.instruction, Words.confirmQuestion)
        rig.setup.perform(.itsClear)
        let area = try XCTUnwrap(rig.confirmed).space.area
        XCTAssertEqual(area.grid, PlayGrid(columns: 3, rows: 3))
        XCTAssertEqual(area.cellSize, 1, accuracy: 1e-9)
        XCTAssertEqual(rig.dropped, 0)
    }

    func testMoveItOnAKeptSquareDropsItAndStartsAtTheLevelsStartingSize() throws {
        let rig = Rig(level: .flip, kept: try keptSpace(side: 2.8))
        rig.send(Vec2(1, 1), time: 100)
        rig.setup.perform(.moveIt)
        XCTAssertEqual(rig.dropped, 1)
        XCTAssertEqual(rig.setup.screen.size?.side, "2.4 m", "it starts at the flip's starting size")
    }

    func testAKeptSquareTooSmallForTheLevelOpensAimingInTheSameWorldAndIsNotDropped() throws {
        let rig = Rig(level: .bent, kept: try keptSpace(side: 2.4))
        rig.send(Vec2(1, 1), time: 100)
        XCTAssertEqual(rig.setup.screen.instruction, Words.aimSquare)
        XCTAssertEqual(rig.setup.screen.size?.side, "2.7 m")
        XCTAssertEqual(rig.feed.worldsStarted, 0)
        XCTAssertEqual(rig.dropped, 0, "it still serves the smaller levels")
    }

    // MARK: VoiceOver

    func testEachNewLineIsSaidOnceAndTheSizeOnlyWhenItChanges() {
        let rig = Rig()
        rig.send(.zero, time: 0)
        rig.send(.zero, time: 1)
        XCTAssertEqual(rig.said, [Words.aimSquare])
        rig.setup.perform(.larger)
        rig.setup.perform(.smaller)
        rig.send(.zero, time: 2, tracking: .lost(.tooPlain))
        rig.send(.zero, time: 3)
        rig.setup.perform(.place)
        rig.send(.zero, time: 4)
        XCTAssertEqual(rig.said, [Words.aimSquare, "2.2 m", "2.0 m", Words.tracking(.tooPlain), Words.aimSquare,
                                  Words.confirmQuestion])
    }
}
#endif
