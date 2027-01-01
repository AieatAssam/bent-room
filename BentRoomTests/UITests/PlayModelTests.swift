#if canImport(CoreVideo) && canImport(CoreGraphics)
import BentAR
import BentLevels
import BentRender
import BentUI
import BentWorld
import CoreGraphics
import XCTest

/// A wall clock the test moves by hand.
@MainActor
private final class TestClock {
    var now = 0.0
}

@MainActor
final class PlayModelTests: XCTestCase {
    private let viewport = CGSize(width: 390, height: 844)

    func testTheRoomsGoWhenNoPoseHasArrivedForAQuarterSecond() async {
        let walk = ScriptedWalk(level: .loop)
        let clock = TestClock()
        let play = PlayModel(level: .loop, space: walk.space, mode: .story, feed: FakeCameraFeed(), script: walk,
                             playSound: { _ in }, onComplete: { _ in }, clock: { clock.now })
        play.markReady()
        var last = walk.poses[0]
        for pose in walk.poses {
            clock.now = pose.time
            play.receive(pose)
            last = pose
        }
        XCTAssertGreaterThan(play.content(viewportSize: viewport).sceneOpacity, 0, "the rooms show while poses arrive")
        clock.now = last.time + 0.3
        XCTAssertEqual(play.content(viewportSize: viewport).sceneOpacity, 0,
                       "no pose for 0.3 s of wall time, so the rooms go")
    }

    func testPeekingHidesTheRoomsAndTheRoomsReturnWhenLetGo() async {
        let walk = ScriptedWalk(level: .loop)
        let clock = TestClock()
        let play = PlayModel(level: .loop, space: walk.space, mode: .story, feed: FakeCameraFeed(), script: walk,
                             playSound: { _ in }, onComplete: { _ in }, clock: { clock.now })
        play.markReady()
        func receive(_ poses: ArraySlice<PoseFrame>) {
            for pose in poses {
                clock.now = pose.time
                play.receive(pose)
            }
        }
        receive(walk.poses.prefix(120))
        XCTAssertGreaterThan(play.content(viewportSize: viewport).sceneOpacity, 0)
        play.setPeeking(true)
        // The rooms fade out over a quarter second of poses, so hold for longer than that.
        receive(walk.poses[120..<150])
        XCTAssertEqual(play.content(viewportSize: viewport).sceneOpacity, 0, "holding the screen shows the real room")
        play.setPeeking(false)
        receive(walk.poses[150..<180])
        XCTAssertGreaterThan(play.content(viewportSize: viewport).sceneOpacity, 0,
                             "the rooms come back once the screen is let go")
    }

    func testTheFloorGridIsDrawnBeforeTheLevelStarts() async {
        let clock = TestClock()
        let play = PlayModel(level: .loop, space: PlaySpace.scripted(area: loopArea), mode: .story,
                             feed: FakeCameraFeed(), playSound: { _ in }, onComplete: { _ in }, clock: { clock.now })
        play.markReady()
        // Outside the grid, so the player is not yet placed in a room.
        play.receive(cameraPose(Vec2(-1, 0.6), time: 0))
        XCTAssertFalse(play.roomsShowing)
        XCTAssertNotNil(play.content(viewportSize: viewport).floorGrid)
    }

    func testATapReachesTheLevelThroughTheModel() async {
        let clock = TestClock()
        let play = PlayModel(level: .loop, space: PlaySpace.scripted(area: loopArea), mode: .story,
                             feed: FakeCameraFeed(), playSound: { _ in }, onComplete: { _ in }, clock: { clock.now })
        play.markReady()
        play.receive(cameraPose(Vec2(0.6, 0.6), time: 0))
        XCTAssertEqual(play.hud?.objective, Words.objective(.putDownLantern))
        XCTAssertEqual(play.hud?.action, Words.verb(.putDownLantern))
        play.tap(.primary)
        clock.now = 1.0 / 60
        play.receive(cameraPose(Vec2(0.6, 0.6), time: 1.0 / 60))
        XCTAssertEqual(play.hud?.objective, Words.objective(.findLantern), "the tap put the lantern down")
    }

    func testTheHeldKeyIsInTheContent() async {
        let walk = ScriptedWalk(level: .flip)
        let clock = TestClock()
        let play = PlayModel(level: .flip, space: walk.space, mode: .story, feed: FakeCameraFeed(), script: walk,
                             playSound: { _ in }, onComplete: { _ in }, clock: { clock.now })
        play.markReady()
        var heldWhileWalking = false
        for pose in walk.poses {
            clock.now = pose.time
            play.receive(pose)
            if play.content(viewportSize: viewport).heldItem == PropKeys.key {
                heldWhileWalking = true
                break
            }
        }
        XCTAssertTrue(heldWhileWalking, "the key the player picks up is drawn in the content")

        play.requestLeave {}
        XCTAssertTrue(play.showsLeaveCard)
        XCTAssertNil(play.content(viewportSize: viewport).heldItem, "the leave card comes up over the key's corner")
        XCTAssertFalse(play.showsHeldKey, "VoiceOver does not read a key that is not drawn")
        play.keepPlaying()
        XCTAssertEqual(play.content(viewportSize: viewport).heldItem, PropKeys.key)

        play.receive(cameraPose(Vec2(20, 20), time: clock.now + 1 / 60))
        XCTAssertTrue(play.needsRecheck)
        XCTAssertNil(play.content(viewportSize: viewport).heldItem)
        XCTAssertFalse(play.showsHeldKey, "nothing of the level is drawn while the space must be checked")
    }

    func testTheRoomsFadeWithTheCameraNearTheEdge() async {
        let clock = TestClock()
        let play = PlayModel(level: .loop, space: PlaySpace.scripted(area: loopArea), mode: .story,
                             feed: FakeCameraFeed(), playSound: { _ in }, onComplete: { _ in }, clock: { clock.now })
        play.markReady()
        // Stand in the middle of the room (the middle of cell (1, 1), where the level starts) until the rooms have
        // faded in, then walk east to within 0.2 m of the edge. The body is 0.4 m behind the phone, so the stand
        // must be that far from every edge too: at (1.8, 1.8) facing east the body is 1.0 m from the walls.
        var time = 0.0
        func receive(_ pose: PoseFrame) {
            clock.now = pose.time
            play.receive(pose)
        }
        for _ in 0..<60 {
            time += 1.0 / 60
            receive(cameraPose(Vec2(1.8, 1.8), time: time))
        }
        XCTAssertEqual(play.content(viewportSize: viewport).sceneOpacity, 1, accuracy: 1e-9)
        // At x = 2.2 the phone is 0.2 m from the east edge and walking out at 0.4 m/s, so the fade is
        // 1 - 0.2 / (0.4 + 0.4 * 0.5) = 1 - 2/3, and the opacity is 1/3.
        for pose in walk(from: Vec2(1.8, 1.8), to: Vec2(2.2, 1.8), speed: 0.4, startTime: time + 1.0 / 60) {
            receive(pose)
        }
        let edge = play.content(viewportSize: viewport).sceneOpacity
        XCTAssertLessThan(edge, 0.8, "the live camera takes over within 0.4 m of the edge")
        XCTAssertGreaterThan(edge, 0.2)
    }

    /// A level that has started, then a position jump: the player must check the grid.
    private func jumpedPlay(clock: TestClock) -> (PlayModel, PoseFrame) {
        let play = PlayModel(level: .loop, space: PlaySpace.scripted(area: loopArea), mode: .story,
                             feed: FakeCameraFeed(), playSound: { _ in }, onComplete: { _ in }, clock: { clock.now })
        play.markReady()
        var last = cameraPose(Vec2(0.6, 0.6), time: 0)
        for pose in walk(from: Vec2(0.6, 0.6), to: Vec2(0.6, 1.0), speed: 0.5) {
            clock.now = pose.time
            play.receive(pose)
            last = pose
        }
        let jump = cameraPose(Vec2(0.6, 1.6), time: last.time + 1.0 / 60)
        clock.now = jump.time
        play.receive(jump)
        return (play, jump)
    }

    func testAJumpAsksToCheckTheSpaceWithNoRoomsAndNoActions() async {
        let clock = TestClock()
        let (play, _) = jumpedPlay(clock: clock)
        XCTAssertTrue(play.needsRecheck)
        XCTAssertEqual(play.hud?.notice, Words.checkSpace)
        XCTAssertNil(play.hud?.returnArrow)
        XCTAssertNil(play.hud?.action, "no action while the space is checked")
        XCTAssertNil(play.hud?.hint, "no hint while the space is checked")
        XCTAssertEqual(play.content(viewportSize: viewport).sceneOpacity, 0, "the live camera only, no rooms")
        XCTAssertNotNil(play.content(viewportSize: viewport).floorGrid, "the grid is drawn to check")
    }

    func testItsFineIsEnabledOnlyWhileTheNewestPoseIsTrackedAndConfirmsTheSpace() async {
        let clock = TestClock()
        let (play, jump) = jumpedPlay(clock: clock)
        XCTAssertTrue(play.canConfirmSpace, "the newest pose is tracked")

        let lost = cameraPose(Vec2(0.6, 1.6), time: jump.time + 1.0 / 60, tracking: .lost(.limited))
        clock.now = lost.time
        play.receive(lost)
        XCTAssertFalse(play.canConfirmSpace, "a pose without tracking cannot confirm the space")
        play.confirmSpace()
        XCTAssertTrue(play.needsRecheck, "confirming while tracking is limited does nothing")

        let back = cameraPose(Vec2(0.6, 1.6), time: lost.time + 1.0 / 60)
        clock.now = back.time
        play.receive(back)
        XCTAssertTrue(play.canConfirmSpace)
        play.confirmSpace()
        XCTAssertFalse(play.needsRecheck, "the level goes on once the space is confirmed")
        XCTAssertFalse(play.canConfirmSpace)
    }

    func testRelocalisingTakesTheRoomsAwayAndOffersPlaceAgainAfterTenSeconds() async {
        let clock = TestClock()
        let play = PlayModel(level: .loop, space: PlaySpace.scripted(area: loopArea), mode: .story,
                             feed: FakeCameraFeed(), playSound: { _ in }, onComplete: { _ in }, clock: { clock.now })
        play.markReady()
        for index in 0..<60 {
            let pose = cameraPose(Vec2(0.6, 0.6), time: Double(index) / 60)
            clock.now = pose.time
            play.receive(pose)
        }
        XCTAssertGreaterThan(play.content(viewportSize: viewport).sceneOpacity, 0)

        for time in [1.0, 5.0, 10.9] {
            let pose = cameraPose(Vec2(0.6, 0.6), time: time, tracking: .lost(.relocalising))
            clock.now = pose.time
            play.receive(pose)
        }
        XCTAssertEqual(play.hud?.notice, Words.tracking(.relocalising))
        XCTAssertEqual(play.content(viewportSize: viewport).sceneOpacity, 0, "the rooms go at once")
        XCTAssertNil(play.hud?.action, "no action while the old view is sought")
        XCTAssertEqual(play.hud?.offersPlaceAgain, false, "not yet after 10 s")

        let pose = cameraPose(Vec2(0.6, 0.6), time: 11.0, tracking: .lost(.relocalising))
        clock.now = pose.time
        play.receive(pose)
        XCTAssertEqual(play.hud?.offersPlaceAgain, true, "Place again after 10 s of relocalising")
    }

    /// A level that has started and is showing its rooms, with the wall clock at the start of the walk.
    private func showingPlay(clock: TestClock) -> PlayModel {
        let play = PlayModel(level: .loop, space: PlaySpace.scripted(area: loopArea), mode: .story,
                             feed: FakeCameraFeed(), playSound: { _ in }, onComplete: { _ in }, clock: { clock.now })
        play.markReady()
        for index in 0..<60 {
            let pose = cameraPose(Vec2(0.6, 0.6), time: Double(index) / 60)
            clock.now = pose.time
            play.receive(pose)
        }
        return play
    }

    func testAPressMadeWhileHoldingLongIsRefusedAndTheNextTapWorks() async {
        let clock = TestClock()
        let play = showingPlay(clock: clock)
        var fired = 0
        clock.now = 1.0
        play.setPeeking(true)
        clock.now = 1.6
        play.press { fired += 1 }
        XCTAssertEqual(fired, 0, "a button under a long hold does not fire")
        play.setPeeking(false)
        clock.now = 1.7
        play.press { fired += 1 }
        XCTAssertEqual(fired, 1, "a tap straight after that hold still works")
    }

    func testTheReleaseOfALongHoldRefusesTheButtonItEndedOnceAndNoMore() async {
        let clock = TestClock()
        let play = showingPlay(clock: clock)
        var fired = 0
        clock.now = 1.0
        play.setPeeking(true)
        clock.now = 2.0
        play.setPeeking(false)
        play.press { fired += 1 }
        XCTAssertEqual(fired, 0, "the action that comes with the release is refused")
        play.press { fired += 1 }
        XCTAssertEqual(fired, 1, "the next press is not refused")
    }

    func testTheRefusalAfterALongHoldExpiresWithoutAPress() async {
        let clock = TestClock()
        let play = showingPlay(clock: clock)
        var fired = 0
        clock.now = 1.0
        play.setPeeking(true)
        clock.now = 2.0
        play.setPeeking(false)
        clock.now = 2.0 + PlayModel.peekHold
        play.press { fired += 1 }
        XCTAssertEqual(fired, 1, "a press well after the hold is not refused")
    }

    func testATapJustAfterALongHoldWorks() async {
        let clock = TestClock()
        let play = showingPlay(clock: clock)
        var fired = 0
        clock.now = 1.0
        play.setPeeking(true)
        clock.now = 3.0
        play.setPeeking(false)
        clock.now = 3.2
        play.press { fired += 1 }
        XCTAssertEqual(fired, 1, "a tap 0.2 s after a 2 s hold is a new tap, not the hold's release")
    }

    func testAShortTapAndAnActivationWithNoTouchAlwaysWork() async {
        let clock = TestClock()
        let play = showingPlay(clock: clock)
        var fired = 0
        clock.now = 1.0
        play.setPeeking(true)
        clock.now = 1.2
        XCTAssertFalse(play.setPeeking(false), "a short tap is not a peek")
        play.press { fired += 1 }
        XCTAssertEqual(fired, 1)
        clock.now = 5.0
        play.press { fired += 1 }
        XCTAssertEqual(fired, 2, "an activation with no touch, as VoiceOver sends, always works")
    }

    func testOnlyALongHoldWithTheRoomsShowingCountsAsPeeked() async {
        let clock = TestClock()
        let play = showingPlay(clock: clock)
        clock.now = 1.0
        play.setPeeking(true)
        clock.now = 2.0
        XCTAssertTrue(play.setPeeking(false), "a long hold with the rooms showing is a peek")

        let unstarted = PlayModel(level: .loop, space: PlaySpace.scripted(area: loopArea), mode: .story,
                                  feed: FakeCameraFeed(), playSound: { _ in }, onComplete: { _ in }, clock: { clock.now })
        unstarted.markReady()
        clock.now = 3.0
        unstarted.setPeeking(true)
        clock.now = 4.0
        XCTAssertFalse(unstarted.setPeeking(false), "the rooms were not showing, so it is not a peek")
    }

    func testWhileTheSpaceCannotBeConfirmedTheReasonReplacesTheQuestion() async {
        let clock = TestClock()
        let (play, jump) = jumpedPlay(clock: clock)
        XCTAssertEqual(play.noticeText, Words.checkSpace, "tracking is good, so the question is asked")

        let lost = cameraPose(Vec2(0.6, 1.6), time: jump.time + 1.0 / 60, tracking: .lost(.limited))
        clock.now = lost.time
        play.receive(lost)
        XCTAssertFalse(play.canConfirmSpace)
        XCTAssertEqual(play.noticeText, Words.tracking(.limited), "It's fine is disabled, so the question gives way")
        XCTAssertEqual(play.hud?.notice, Words.checkSpace, "the engine still holds the question")

        let back = cameraPose(Vec2(0.6, 1.6), time: lost.time + 1.0 / 60)
        clock.now = back.time
        play.receive(back)
        XCTAssertEqual(play.noticeText, Words.checkSpace)
    }

    func testEachReasonForPoorTrackingReachesTheScreenInPlayAndWhileTheSquareIsChecked() async {
        for loss in TrackingLoss.allCases {
            let clock = TestClock()
            let play = showingPlay(clock: clock)
            play.receive(cameraPose(Vec2(0.6, 0.6), time: 1, tracking: .lost(loss)))
            XCTAssertEqual(play.noticeText, Words.tracking(loss))
            play.receive(cameraPose(Vec2(0.6, 0.6), time: 1.5))
            XCTAssertEqual(play.noticeText, Words.tracking(loss), "the same words for a second after it returns")
            play.receive(cameraPose(Vec2(0.6, 0.6), time: 2.6))
            XCTAssertNotEqual(play.noticeText, Words.tracking(loss))

            let (checked, jump) = jumpedPlay(clock: clock)
            checked.receive(cameraPose(Vec2(0.6, 1.6), time: jump.time + 1, tracking: .lost(loss)))
            XCTAssertEqual(checked.noticeText, Words.tracking(loss))
        }
    }

    func testPlaceAgainSaysItRestartsOnlyWhenItWouldThrowAwayProgress() async {
        let walk = ScriptedWalk(level: .loop)
        let play = PlayModel(level: .loop, space: walk.space, mode: .story, feed: FakeCameraFeed(), script: walk,
                             playSound: { _ in }, onComplete: { _ in })
        play.markReady()
        XCTAssertEqual(play.placeAgainTitle, Words.placeAgain, "nothing to lose yet")

        for pose in walk.poses where !play.hasProgress {
            play.receive(pose)
        }
        XCTAssertTrue(play.hasProgress)
        XCTAssertEqual(play.placeAgainTitle, Words.placeAgainAndRestart)
    }

    func testTheLeaveCardWaitsWhileTheSpaceMustBeChecked() async {
        let walk = ScriptedWalk(level: .loop)
        let clock = TestClock()
        let play = PlayModel(level: .loop, space: walk.space, mode: .story, feed: FakeCameraFeed(), script: walk,
                             playSound: { _ in }, onComplete: { _ in }, clock: { clock.now })
        play.markReady()
        var last = walk.poses[0]
        for pose in walk.poses where !play.hasProgress {
            clock.now = pose.time
            play.receive(pose)
            last = pose
        }
        play.requestLeave {}
        XCTAssertTrue(play.confirmingLeave, "the level has progress, so the card is wanted")
        XCTAssertTrue(play.showsLeaveCard)
        XCTAssertEqual(play.cardLine, Words.leaveQuestion, "VoiceOver says the question the card asks")

        // A jump of half a metre in one frame, towards the middle of the area, asks the player to check the space.
        let x = last.planPosition.x < 1.2 ? last.planPosition.x + 0.5 : last.planPosition.x - 0.5
        let jump = cameraPose(Vec2(x, last.planPosition.y), time: last.time + 1.0 / 60)
        clock.now = jump.time
        play.receive(jump)
        XCTAssertTrue(play.needsRecheck)
        XCTAssertFalse(play.showsLeaveCard, "only the recheck question shows while the space is checked")
    }

    func testLeavingAStoryLevelAsksOnceTheLevelHasProgress() async {
        let walk = ScriptedWalk(level: .loop)
        let play = PlayModel(level: .loop, space: walk.space, mode: .story, feed: FakeCameraFeed(), script: walk,
                             playSound: { _ in }, onComplete: { _ in })
        play.markReady()
        var left = 0
        play.requestLeave { left += 1 }
        XCTAssertEqual(left, 1, "no progress yet, so the X leaves at once")

        for pose in walk.poses where !play.hasProgress {
            play.receive(pose)
        }
        XCTAssertTrue(play.hasProgress, "the lantern is put down, so the objective has moved on")
        play.requestLeave { left += 1 }
        XCTAssertEqual(left, 1, "with progress, the X asks instead")
        XCTAssertTrue(play.confirmingLeave)

        play.keepPlaying()
        XCTAssertFalse(play.confirmingLeave, "keeping playing closes the card")
        play.requestLeave { left += 1 }
        XCTAssertEqual(left, 1, "the card is up again when the X is pressed again")
        XCTAssertTrue(play.confirmingLeave)
    }

    func testTheLeaveCardIsClearedWhenTheLevelEnds() async {
        let walk = ScriptedWalk(level: .loop)
        let play = PlayModel(level: .loop, space: walk.space, mode: .story, feed: FakeCameraFeed(), script: walk,
                             playSound: { _ in }, onComplete: { _ in })
        play.markReady()
        for pose in walk.poses where !play.hasProgress {
            play.receive(pose)
        }
        play.requestLeave {}
        XCTAssertTrue(play.confirmingLeave)

        for pose in walk.poses {
            play.receive(pose)
        }
        XCTAssertTrue(play.completed)
        XCTAssertFalse(play.confirmingLeave, "a finished level has nothing to lose")
        XCTAssertFalse(play.hasProgress, "a finished level has no progress to lose")
    }

    func testWanderingNeverAsksToLeave() async {
        let walk = ScriptedWalk(level: .loop)
        let play = PlayModel(level: .loop, space: walk.space, mode: .wander, feed: FakeCameraFeed(),
                             playSound: { _ in }, onComplete: { _ in })
        play.markReady()
        for pose in walk.poses {
            play.receive(pose)
        }
        XCTAssertFalse(play.hasProgress, "free wandering has no objective to move on from")
        var left = false
        play.requestLeave { left = true }
        XCTAssertTrue(left)
    }
}
#endif
