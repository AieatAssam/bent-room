#if canImport(CoreVideo) && canImport(CoreGraphics)
import BentAR
import BentLevels
import BentRender
@testable import BentUI
import BentWorld
import XCTest

@MainActor
final class AppModelTests: XCTestCase {
    /// Places the setup's square of `side` metres through the app's camera, and returns the setup to confirm.
    @discardableResult
    private func setUpSquare(_ app: AppModel, feed: FakeCameraFeed, side: Double) throws -> SetupModel {
        guard case .setup(let setup)? = app.route else {
            XCTFail("expected the setup screen")
            throw CancellationError()
        }
        placeSquare(setup, side: side, send: feed.emit)
        return setup
    }

    func testFirstRunIsShownOnceThenTheTourThenTheLevelList() async throws {
        let defaults = makeDefaults()
        let app = AppModel(feed: FakeCameraFeed(), progress: makeProgress(defaults: defaults, firstRunSeen: false))
        app.start()
        guard case .firstRun? = app.route else { return XCTFail("expected the first-run note") }
        app.dismissFirstRun()
        guard case .tour(let tour)? = app.route else { return XCTFail("expected the tour after the note") }
        for _ in TourCard.allCases {
            tour.next()
        }
        guard case .levels? = app.route else { return XCTFail("expected the level list after the tour") }

        let relaunched = AppModel(feed: FakeCameraFeed(), progress: ProgressStore(defaults: defaults))
        relaunched.start()
        guard case .levels? = relaunched.route else { return XCTFail("the note and tour should not be shown again") }
    }

    func testTheTourCanBeSkippedAndReplayedFromTheLevelList() async throws {
        let app = AppModel(feed: FakeCameraFeed(), progress: makeProgress())
        app.start()
        guard case .levels? = app.route else { return XCTFail("expected the level list") }
        app.openTour()
        guard case .tour(let tour)? = app.route else { return XCTFail("expected the tour") }
        tour.next()
        tour.skip()
        guard case .levels? = app.route else { return XCTFail("skipping should return to the list") }
    }

    func testTheLevelListGoesThroughSetupAndIntoPlay() async throws {
        let feed = FakeCameraFeed()
        let app = AppModel(feed: feed, progress: makeProgress())
        app.start()
        app.chooseLevel(.loop, mode: .story)
        XCTAssertEqual(feed.worldsStarted, 1, "a setup starts a new world")
        XCTAssertTrue(feed.isRunning)

        let setup = try setUpSquare(app, feed: feed, side: 3)
        XCTAssertEqual(setup.screen.instruction, Words.confirmQuestion)
        setup.perform(.itsClear)

        guard case .play(let play)? = app.route else { return XCTFail("expected the play screen") }
        XCTAssertEqual(play.level, .loop)
        try await waitUntil { play.isReady }
        XCTAssertEqual(feed.worldsStarted, 1, "the level starts on the same world, so the origin does not move")
    }

    func testTheNextLevelAfterLoopPlaysOnTheSameSpaceWithoutPlacingAgain() async throws {
        let feed = FakeCameraFeed()
        let app = AppModel(feed: feed, progress: makeProgress())
        app.start()
        app.chooseLevel(.loop, mode: .story)
        try setUpSquare(app, feed: feed, side: 2.4).perform(.itsClear)
        guard case .play(let loop)? = app.route else { return XCTFail("expected the play screen") }
        try await waitUntil { loop.isReady }

        app.playNext(after: loop)

        guard case .play(let flip)? = app.route else { return XCTFail("expected Flip on the play screen") }
        XCTAssertEqual(flip.level, .flip)
        XCTAssertEqual(flip.space, loop.space, "the 2 by 2 space of Loop fits Flip, so it is kept")
        XCTAssertEqual(feed.worldsStarted, 1, "no new world: ARKit keeps the placed square")
        XCTAssertTrue(feed.isRunning, "the camera keeps running through the next level")
    }

    func testAFingerHeldThroughNextLevelKeepsShowingTheRealRoom() async throws {
        let feed = FakeCameraFeed()
        let app = AppModel(feed: feed, progress: makeProgress())
        app.start()
        app.chooseLevel(.loop, mode: .story)
        try setUpSquare(app, feed: feed, side: 2.4).perform(.itsClear)
        guard case .play(let loop)? = app.route else { return XCTFail("expected the play screen") }
        try await waitUntil { loop.isReady }
        loop.setPeeking(true)

        app.playNext(after: loop)

        guard case .play(let flip)? = app.route else { return XCTFail("expected Flip on the play screen") }
        XCTAssertTrue(flip.peeking)
    }

    func testTheNextLevelAfterFlipGoesThroughSetupAgain() async throws {
        let feed = FakeCameraFeed()
        let app = AppModel(feed: feed, progress: makeProgress())
        app.start()
        app.chooseLevel(.flip, mode: .story)
        try setUpSquare(app, feed: feed, side: 2.4).perform(.itsClear)
        guard case .play(let flip)? = app.route else { return XCTFail("expected the play screen") }
        try await waitUntil { flip.isReady }

        app.playNext(after: flip)

        guard case .setup(let setup)? = app.route else { return XCTFail("Bent needs a 3 by 3 grid, so setup opens") }
        XCTAssertEqual(feed.worldsStarted, 1, "the kept space is in the same world, so no new world starts for Bent")
        feed.emit(cameraPose(Vec2(1, 1), time: 100))
        XCTAssertEqual(setup.screen.buttons.first?.action, .place, "2.4 m is too small for Bent, so a new square is aimed")
    }

    /// Plays Loop on a 3 m square and leaves it, so that the space is kept for the next level.
    private func playLoopOnThreeMetres(_ app: AppModel, feed: FakeCameraFeed) async throws {
        app.start()
        app.chooseLevel(.loop, mode: .story)
        try setUpSquare(app, feed: feed, side: 3).perform(.itsClear)
        guard case .play(let loop)? = app.route else { throw CancellationError() }
        try await waitUntil { loop.isReady }
        app.showLevels()
    }

    func testALevelAfterTheFirstOpensOnTheKeptGridWithoutANewWorld() async throws {
        let feed = FakeCameraFeed()
        let app = AppModel(feed: feed, progress: makeProgress())
        try await playLoopOnThreeMetres(app, feed: feed)

        // The camera stopped between levels and the player moved, so no trusted position is carried.
        // The player confirms the square by eye after one normal pose.
        app.chooseLevel(.flip, mode: .story)
        XCTAssertEqual(feed.worldsStarted, 1, "the second level starts on the kept world")
        XCTAssertTrue(feed.isRunning)
        guard case .setup(let setup)? = app.route else { return XCTFail("expected setup on the kept grid") }
        XCTAssertNil(setup.screen.instruction, "the question waits for a tracked pose, as every setup question does")
        feed.emit(cameraPose(Vec2(2, 2), time: 100))
        XCTAssertEqual(setup.screen.instruction, Words.confirmQuestion, "the square is asked about once tracking is good")
        setup.perform(.itsClear)

        guard case .play(let flip)? = app.route else { return XCTFail("expected Flip on the play screen") }
        XCTAssertEqual(flip.level, .flip)
        XCTAssertEqual(flip.space.area.cellSize, 1.5, accuracy: 0.01, "the refitted 2 by 2 grid keeps the 1.5 m cells of the space")
    }

    func testTheKeptSpaceIsRefittedToTheGridOfEachLevel() async throws {
        let feed = FakeCameraFeed()
        let app = AppModel(feed: feed, progress: makeProgress())
        try await playLoopOnThreeMetres(app, feed: feed)

        app.chooseLevel(.bent, mode: .story)
        guard case .setup(let setup)? = app.route else { return XCTFail("expected setup") }
        feed.emit(cameraPose(Vec2(0, 0), time: 100))
        setup.perform(.itsClear)

        guard case .play(let bent)? = app.route else { return XCTFail("expected Bent on the play screen") }
        XCTAssertEqual(bent.space.area.grid, PlayGrid(columns: 3, rows: 3))
        XCTAssertEqual(bent.space.area.cellSize, 1.0, accuracy: 0.01, "3 m divided into three 1.0 m cells")
        XCTAssertEqual(feed.worldsStarted, 1)
    }

    func testAKeptSpaceTooSmallForBentIsStillThereForTheLevelsItFits() async throws {
        let feed = FakeCameraFeed()
        let app = AppModel(feed: feed, progress: makeProgress())
        app.start()
        app.chooseLevel(.loop, mode: .story)
        try setUpSquare(app, feed: feed, side: 2.4).perform(.itsClear)
        app.showLevels()

        app.chooseLevel(.bent, mode: .story)
        guard case .setup(let bent)? = app.route else { return XCTFail("expected setup") }
        feed.emit(cameraPose(Vec2(0, 0), time: 100))
        XCTAssertEqual(bent.screen.buttons.first?.action, .place)
        app.showLevels()

        app.chooseLevel(.flip, mode: .story)
        guard case .setup(let flip)? = app.route else { return XCTFail("expected setup") }
        XCTAssertEqual(flip.screen.buttons.first?.action, .itsClear, "the square of Loop is still there")
        XCTAssertEqual(feed.worldsStarted, 1)
    }

    func testWanderingFromTheSmallestBentKeepsItsSpace() async throws {
        let feed = FakeCameraFeed()
        let app = AppModel(feed: feed, progress: makeProgress())
        app.start()
        app.chooseLevel(.bent, mode: .story)
        try setUpSquare(app, feed: feed, side: 2.7).perform(.itsClear)
        guard case .play(let bent)? = app.route else { return XCTFail("expected Bent on the play screen") }
        app.wander(after: bent)
        guard case .play(let wander)? = app.route else { return XCTFail("the smallest square still fits Bent") }
        XCTAssertEqual(wander.space, bent.space)
    }

    func testLeavingSetupAtTheGridKeepsTheSpace() async throws {
        let feed = FakeCameraFeed()
        let app = AppModel(feed: feed, progress: makeProgress())
        try await playLoopOnThreeMetres(app, feed: feed)

        app.chooseLevel(.flip, mode: .story)
        app.showLevels()
        app.chooseLevel(.flip, mode: .story)
        XCTAssertEqual(feed.worldsStarted, 1, "leaving the question with X does not drop the space")
    }

    func testMirrorHandsInBetweenNeedsANewSquare() async throws {
        let feed = FakeCameraFeed()
        let app = AppModel(feed: feed, progress: makeProgress())
        try await playLoopOnThreeMetres(app, feed: feed)

        app.openMirrorHands()
        app.showLevels()
        app.chooseLevel(.flip, mode: .story)
        XCTAssertEqual(feed.worldsStarted, 3, "Mirror Hands started its world, so the square is placed again")
        guard case .setup(let setup)? = app.route else { return XCTFail("expected setup") }
        XCTAssertEqual(setup.screen.buttons.first?.action, .place)
    }

    func testRelocalisingInMirrorHandsDropsTheKeptSpace() async throws {
        let feed = FakeCameraFeed()
        let app = AppModel(feed: feed, progress: makeProgress())
        try await playLoopOnThreeMetres(app, feed: feed)
        app.openMirrorHands()
        feed.emit(cameraPose(Vec2(1, 1), time: 100, tracking: .lost(.relocalising)))
        XCTAssertEqual(feed.worldsStarted, 3, "Mirror Hands opened a world, then started another when relocalising")

        app.showLevels()
        app.chooseLevel(.flip, mode: .story)
        XCTAssertEqual(feed.worldsStarted, 4, "the space from before the relocalising world is not kept")
    }

    func testPlaceAgainFromPlayStartsANewWorld() async throws {
        let feed = FakeCameraFeed()
        let app = AppModel(feed: feed, progress: makeProgress())
        try await playLoopOnThreeMetres(app, feed: feed)
        app.chooseLevel(.flip, mode: .story)
        guard case .setup(let setup)? = app.route else { return XCTFail("expected setup") }
        feed.emit(cameraPose(Vec2(0, 0), time: 100))
        setup.perform(.itsClear)
        guard case .play(let flip)? = app.route else { return XCTFail("expected Flip on the play screen") }

        flip.placeAgain()

        guard case .setup(let again)? = app.route else { return XCTFail("expected setup") }
        XCTAssertEqual(feed.worldsStarted, 2, "Place again starts a new world")
        XCTAssertEqual(again.screen.buttons.first?.action, .place)
    }

    func testMoveItInSetupDropsTheKeptSpace() async throws {
        let feed = FakeCameraFeed()
        let app = AppModel(feed: feed, progress: makeProgress())
        try await playLoopOnThreeMetres(app, feed: feed)
        app.chooseLevel(.flip, mode: .story)
        guard case .setup(let setup)? = app.route else { return XCTFail("expected setup") }

        // The world is fine, so it is kept, but the placed square is not.
        setup.perform(.moveIt)
        XCTAssertEqual(feed.worldsStarted, 1, "the world is kept")
        app.showLevels()
        app.chooseLevel(.flip, mode: .story)
        XCTAssertEqual(feed.worldsStarted, 2, "with the space gone, the next level starts in a new world")
    }

    func testAJumpInSetupDropsTheKeptSpace() async throws {
        let feed = FakeCameraFeed()
        let app = AppModel(feed: feed, progress: makeProgress())
        try await playLoopOnThreeMetres(app, feed: feed)
        app.chooseLevel(.flip, mode: .story)
        guard case .setup(let setup)? = app.route else { return XCTFail("expected setup") }
        feed.emit(cameraPose(Vec2(0, 0), time: 100))
        feed.emit(cameraPose(Vec2(2, 2), time: 100 + 1.0 / 60))
        XCTAssertEqual(setup.screen.buttons.first?.action, .place, "the jump took the square away")

        app.showLevels()
        app.chooseLevel(.flip, mode: .story)
        XCTAssertEqual(feed.worldsStarted, 2, "the grid from before the jump is not brought back")
    }

    func testACameraProblemDropsTheKeptSpace() async throws {
        let feed = FakeCameraFeed()
        let app = AppModel(feed: feed, progress: makeProgress())
        try await playLoopOnThreeMetres(app, feed: feed)
        app.chooseLevel(.flip, mode: .story)
        feed.onProblem?(.denied)
        app.showLevels()
        app.chooseLevel(.flip, mode: .story)
        XCTAssertEqual(feed.worldsStarted, 2, "after a camera problem the square is placed again")
    }

    func testWanderingAfterBentPlaysBentFreelyOnTheSameSpace() async throws {
        let feed = FakeCameraFeed()
        let progress = makeProgress()
        let app = AppModel(feed: feed, progress: progress)
        app.start()
        app.chooseLevel(.bent, mode: .story)
        try setUpSquare(app, feed: feed, side: 3).perform(.itsClear)
        guard case .play(let bent)? = app.route else { return XCTFail("expected Bent on the play screen") }
        try await waitUntil { bent.isReady }

        app.wander(after: bent)

        guard case .play(let wander)? = app.route else { return XCTFail("expected Bent to wander on the play screen") }
        XCTAssertEqual(wander.level, .bent)
        XCTAssertEqual(wander.space, bent.space, "wandering starts on the space Bent was played on")
        XCTAssertEqual(feed.worldsStarted, 1, "no new world: the space and its tracking carry over")
        XCTAssertFalse(wander.hasProgress, "free wandering has nothing to lose")
        XCTAssertFalse(progress.progress.hasCompleted(.bent), "wandering saves nothing")
    }

    func testLevelsAreGuidedUntilTheSwitchIsOffAndTheEndCardPlaysOnceWithoutIt() async throws {
        let feed = FakeCameraFeed()
        let progress = makeProgress()
        let app = AppModel(feed: feed, progress: progress)
        app.start()
        app.chooseLevel(.loop, mode: .story)
        try setUpSquare(app, feed: feed, side: 2.4).perform(.itsClear)
        guard case .play(let first)? = app.route else { return XCTFail("expected the play screen") }
        XCTAssertTrue(first.guided, "the first play of a level is guided")

        app.playAgainWithoutGuide(after: first)
        guard case .play(let again)? = app.route, again !== first else { return XCTFail("expected a new play screen") }
        XCTAssertEqual(again.level, .loop)
        XCTAssertEqual(again.space, first.space)
        XCTAssertFalse(again.guided)
        XCTAssertTrue(progress.guideOn, "only this play is without the guide")

        progress.guideOn = false
        app.playNext(after: again)
        guard case .play(let next)? = app.route else { return XCTFail("expected Flip on the play screen") }
        XCTAssertFalse(next.guided, "the switch holds for every level")
    }

    func testTrackingNotGoodDisablesTheMainButtonAndSaysWhy() async throws {
        let feed = FakeCameraFeed()
        let app = AppModel(feed: feed, progress: makeProgress())
        app.start()
        app.chooseLevel(.loop, mode: .story)
        guard case .setup(let setup)? = app.route else { return XCTFail("expected the setup screen") }
        feed.emit(cameraPose(Vec2(0, 0), time: 0, tracking: .lost(.limited)))
        XCTAssertEqual(setup.screen.problem, Words.tracking(.limited))
        XCTAssertEqual(setup.screen.buttons.first?.enabled, false)
    }

    func testCameraTroubleShowsTheProblemAndAWayBack() async throws {
        let feed = FakeCameraFeed()
        let app = AppModel(feed: feed, progress: makeProgress())
        app.start()
        app.chooseLevel(.loop, mode: .story)
        feed.onProblem?(.denied)
        guard case .cameraProblem(.denied)? = app.route else { return XCTFail("expected the camera problem") }
        XCTAssertFalse(feed.isRunning, "the camera stops on a problem")
        app.showLevels()
        guard case .levels? = app.route else { return XCTFail("expected the way back to the list") }
    }

    func testLeavingStopsTheFeed() async throws {
        let feed = FakeCameraFeed()
        let app = AppModel(feed: feed, progress: makeProgress())
        app.start()
        app.openMirrorHands()
        XCTAssertTrue(feed.isRunning)
        app.showLevels()
        XCTAssertFalse(feed.isRunning)
    }

    func testTheNextLevelAfterEachIsTheNextInStoryOrder() async {
        XCTAssertEqual(AppModel.nextLevel(after: .loop), .flip)
        XCTAssertEqual(AppModel.nextLevel(after: .flip), .bent)
        XCTAssertNil(AppModel.nextLevel(after: .bent))
    }

    func testMirrorHandsDropsOnWalkingAndOnLostTrackingAndComesBackOnRequest() async throws {
        let feed = FakeCameraFeed()
        let app = AppModel(feed: feed, progress: makeProgress())
        app.start()
        app.openMirrorHands()
        guard case .mirrorHands(let mirror)? = app.route else { return XCTFail("expected Mirror Hands") }

        feed.emit(cameraPose(Vec2(1, 1), time: 0))
        XCTAssertTrue(mirror.flipped)

        feed.emit(cameraPose(Vec2(1.5, 1), time: 1.0 / 60))
        XCTAssertFalse(mirror.flipped, "walking half a metre drops the flip")
        XCTAssertTrue(mirror.offersAgain)

        feed.emit(cameraPose(Vec2(1.5, 1), time: 2.0 / 60, tracking: .lost(.limited)))
        mirror.mirrorAgain()
        XCTAssertFalse(mirror.flipped, "the flip does not come back while tracking is lost")

        feed.emit(cameraPose(Vec2(1.5, 1), time: 3.0 / 60))
        mirror.mirrorAgain()
        XCTAssertTrue(mirror.flipped, "the flip comes back when the player asks, and tracking is normal")
        XCTAssertFalse(mirror.offersAgain)
    }

    func testMirrorHandsSaysWhatTrackingNeedsThenStillWhileFlipped() async throws {
        let feed = FakeCameraFeed()
        let app = AppModel(feed: feed, progress: makeProgress())
        app.start()
        app.openMirrorHands()
        guard case .mirrorHands(let mirror)? = app.route else { return XCTFail("expected Mirror Hands") }

        feed.emit(cameraPose(Vec2(1, 1), time: 0, tracking: .lost(.limited)))
        XCTAssertEqual(mirror.message, Words.tracking(.limited))
        XCTAssertFalse(mirror.offersAgain)

        feed.emit(cameraPose(Vec2(1, 1), time: 1.0 / 60))
        XCTAssertTrue(mirror.flipped)
        XCTAssertEqual(mirror.message, Words.mirrorHandsStill, "the flip replaces the tracking line")

        feed.emit(cameraPose(Vec2(1, 1), time: 2.0 / 60, tracking: .lost(.limited)))
        XCTAssertEqual(mirror.message, Words.tracking(.limited))
        feed.emit(cameraPose(Vec2(1, 1), time: 3.0 / 60))
        XCTAssertFalse(mirror.flipped)
        mirror.mirrorAgain()
        XCTAssertTrue(mirror.flipped)
        XCTAssertEqual(mirror.message, Words.mirrorHandsStill, "Mirror again keeps a line on screen")
    }

    func testAPictureLossGivesNoRoomsAndAnOpacityOfZero() async throws {
        let feed = FakeCameraFeed()
        feed.hasPicture = false
        let play = PlayModel(level: .loop, space: PlaySpace.scripted(area: loopArea), mode: .story, feed: feed,
                             script: nil, playSound: { _ in }, onComplete: { _ in })
        play.markReady()
        play.receive(cameraPose(Vec2(0.6, 0.6), time: 0))
        let content = play.content(viewportSize: CGSize(width: 390, height: 844))
        XCTAssertEqual(content.sceneOpacity, 0)
        XCTAssertNil(content.scene)
    }

    func testTheEngineSeesEveryPoseAndAgreesWithADirectRun() async throws {
        let walk = ScriptedWalk(level: .loop)
        let feed = FakeCameraFeed()
        var reference = PlayEngine(level: .loop, space: walk.space, mode: .story)
        let play = PlayModel(level: .loop, space: walk.space, mode: .story, feed: feed, script: walk,
                             playSound: { _ in }, onComplete: { _ in })
        play.markReady()
        for (index, pose) in walk.poses.enumerated() {
            reference.update(pose, peeking: false, actions: walk.actions(at: index))
            play.receive(pose)
            XCTAssertEqual(play.hud, reference.hud, "the screen words differ at pose \(index)")
        }
        XCTAssertEqual(play.completed, reference.completed)
        XCTAssertTrue(play.completed, "the scripted walk finishes Loop")
    }

    func testCompletingALevelReportsItOnceAndTheEngineKeepsRunning() async throws {
        let walk = ScriptedWalk(level: .loop)
        var reports = 0
        let play = PlayModel(level: .loop, space: walk.space, mode: .story, feed: FakeCameraFeed(), script: walk,
                             playSound: { _ in }, onComplete: { _ in reports += 1 })
        play.markReady()
        for pose in walk.poses {
            play.receive(pose)
        }
        XCTAssertTrue(play.completed)
        play.receive(walk.poses.last!)
        XCTAssertEqual(reports, 1)
    }

    func testLeavingBeforeTheRoomsAreBakedCancelsTheBake() async throws {
        let feed = FakeCameraFeed()
        let held = HeldBake()
        let app = AppModel(feed: feed, progress: makeProgress(), bake: held.bake)
        app.start()
        app.chooseLevel(.loop, mode: .story)
        try setUpSquare(app, feed: feed, side: 2.4).perform(.itsClear)
        guard case .play(let play)? = app.route else { return XCTFail("expected the play screen") }
        let build = try XCTUnwrap(app.buildTask)
        try await waitUntil { held.entered == 1 }
        XCTAssertFalse(play.isReady, "the bake is held open, so the rooms are not ready yet")

        app.showLevels()
        held.release()
        await build.value

        XCTAssertEqual(held.sawCancellation, [true], "leaving the level cancelled its bake")
        XCTAssertFalse(play.isReady, "the rooms are not baked into a level the player has left")
    }

    func testChoosingAnotherLevelWhileTheFirstBakesCancelsItsBake() async throws {
        let feed = FakeCameraFeed()
        let held = HeldBake()
        let app = AppModel(feed: feed, progress: makeProgress(), bake: held.bake)
        app.start()
        app.chooseLevel(.loop, mode: .story)
        try setUpSquare(app, feed: feed, side: 2.4).perform(.itsClear)
        guard case .play(let loop)? = app.route else { return XCTFail("expected the play screen") }
        let build = try XCTUnwrap(app.buildTask)
        try await waitUntil { held.entered == 1 }

        app.chooseLevel(.flip, mode: .story)
        guard case .setup? = app.route else { return XCTFail("expected setup for Flip") }
        held.release()
        await build.value

        XCTAssertEqual(held.sawCancellation, [true], "choosing Flip cancelled the bake of Loop")
        XCTAssertFalse(loop.isReady, "Loop is not baked into a level the player has moved on from")
    }

    /// Chooses `level` from the list, sets the space up on a `side` metre square, walks to the scripted start,
    /// and plays the scripted walk with its taps, as a new app on `defaults` would. Returns once the level is complete.
    private func finishLevelFromSetup(_ level: LevelKind, side: Double, defaults: UserDefaults) async throws {
        let scripted = ScriptedWalk(level: level)
        let feed = FakeCameraFeed()
        let app = AppModel(feed: feed, progress: ProgressStore(defaults: defaults))
        app.start()
        app.chooseLevel(level, mode: .story)
        let setup = try setUpSquare(app, feed: feed, side: side)
        XCTAssertEqual(setup.screen.instruction, Words.confirmQuestion)
        // The scripted walk starts in the room, not at the edge the square was placed from. The player walks there
        // first, so the first scripted pose is not a jump. The scripted times then follow on from that walk.
        let setupEnd = cameraPose(Vec2(side / 2, 0), time: 0)
        let approach = walk(from: setupEnd.planPosition, to: scripted.poses[0].planPosition, speed: 1,
                            startTime: setupEnd.time + 1.0 / 60)
        for pose in approach {
            feed.emit(pose)
        }
        setup.perform(.itsClear)
        guard case .play(let play)? = app.route else { return XCTFail("expected \(level) on the play screen") }
        XCTAssertEqual(play.level, level)
        try await waitUntil { play.isReady }
        let shift = approach.last!.time + 1.0 / 60 - scripted.poses[0].time
        for (index, pose) in scripted.poses.enumerated() {
            for action in scripted.actions(at: index) {
                play.tap(action)
            }
            feed.emit(PoseFrame(time: pose.time + shift, cameraToDevice: pose.cameraToDevice,
                                tracking: pose.tracking))
            if play.completed { break }
        }
        XCTAssertTrue(play.completed, "the walk finishes \(level) on the placed square")
        guard case .play(let endCard)? = app.route, endCard === play else {
            return XCTFail("the end card stays on the play screen")
        }
    }

    func testEveryStoryLevelFromSetupToItsEndCardSavesItsProgress() async throws {
        let defaults = makeDefaults()
        _ = makeProgress(defaults: defaults)
        // Loop and Flip use 1.2 m cells on a 2 by 2 grid, and Bent 1.0 m cells on a 3 by 3 grid. Each needs
        // its clear side: 2.4 m and 3 m, which are the scripted space's own sides.
        let levels: [(LevelKind, Double)] = [(.loop, 2.4), (.flip, 2.4), (.bent, 3)]
        for (level, side) in levels {
            let before = ProgressStore(defaults: defaults).progress
            XCTAssertFalse(before.hasCompleted(level), "\(level) is not finished before it is played")
            XCTAssertFalse(before.wanderingUnlocked, "wandering is not unlocked before Bent is finished")

            try await finishLevelFromSetup(level, side: side, defaults: defaults)

            let saved = ProgressStore(defaults: defaults).progress
            XCTAssertTrue(saved.hasCompleted(level), "finishing \(level) saves it")
            XCTAssertEqual(saved.wanderingUnlocked, level == .bent,
                           "wandering is unlocked by Bent alone, so it is unlocked only after Bent")
        }
    }

    /// Every screen's words reach VoiceOver through the app, with nothing read between the poses: on a phone
    /// several poses can arrive before the screen is drawn again.
    func testEveryScreenSpeaksAndNoLineIsLostBetweenPoses() async throws {
        let feed = FakeCameraFeed()
        var said: [PlayAnnouncer.Speech] = []
        let app = AppModel(feed: feed, progress: makeProgress(), say: { said.append($0) })
        app.start()
        app.chooseLevel(.loop, mode: .story)
        let setup = try setUpSquare(app, feed: feed, side: 2.4)
        XCTAssertTrue(said.contains(.init(text: Words.confirmQuestion, urgent: false)))
        setup.perform(.itsClear)
        guard case .play(let play)? = app.route else { return XCTFail("expected the play screen") }
        try await waitUntil { play.isReady }
        said = []
        let end = cameraPose(Vec2(1.2, 0), time: 0)
        feed.emit(cameraPose(end.planPosition, time: end.time + 1, tracking: .lost(.limited)))
        feed.emit(cameraPose(end.planPosition, time: end.time + 1.02, tracking: .lost(.limited)))
        XCTAssertEqual(said.filter(\.urgent), [.init(text: Words.tracking(.limited), urgent: true)])

        app.showLevels()
        said = []
        app.openMirrorHands()
        feed.emit(cameraPose(Vec2(0.6, 0.6), time: 0))
        feed.emit(cameraPose(Vec2(0.6, 0.6), time: 0.02))
        XCTAssertEqual(said, [.init(text: Words.mirrorHandsStill, urgent: false)])
    }

    func testAScriptedWalkSavesNoProgress() async throws {
        let progress = makeProgress()
        let app = AppModel.scripted(level: .loop, progress: progress)
        app.start()
        guard case .play(let play)? = app.route else { return XCTFail("expected the scripted level") }
        try await waitUntil { play.isReady }
        let feed = try XCTUnwrap(app.feed as? ScriptedFeed)
        feed.advance(to: 1_000)
        XCTAssertTrue(play.completed)
        XCTAssertFalse(progress.progress.hasCompleted(.loop), "a scripted walk saves nothing")
    }
}

/// Stands in for a level's bake. It holds the bake open until the test releases it, and records whether the
/// bake's task was cancelled by the time it is released.
@MainActor
private final class HeldBake {
    private(set) var entered = 0
    private(set) var sawCancellation: [Bool] = []
    private var released = false
    private var waiting: CheckedContinuation<Void, Never>?

    /// The bake step the app runs in place of the stage's own bake.
    func bake(_ stage: StageRenderer, _ layout: RoomLayout, _ meshes: [MeshKey]) async throws {
        entered += 1
        if !released {
            await withCheckedContinuation { waiting = $0 }
        }
        sawCancellation.append(Task.isCancelled)
    }

    func release() {
        released = true
        waiting?.resume()
        waiting = nil
    }
}
#endif
