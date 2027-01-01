#if canImport(CoreVideo) && canImport(CoreGraphics)
import BentAR
import BentLevels
import BentUI
import BentWorld
import XCTest

/// The wall clock for the play model, moved by hand.
@MainActor
private final class PassingClock {
    var now = 0.0
}

@MainActor
final class PlayPassingLineTests: XCTestCase {
    private func makePlay(level: LevelKind, mode: GameSession.Mode, hasPeeked: Bool,
                          clock: PassingClock) -> PlayModel {
        let play = PlayModel(level: level, space: PlaySpace.scripted(area: loopArea), mode: mode,
                             hasPeeked: hasPeeked, feed: FakeCameraFeed(), playSound: { _ in },
                             onComplete: { _ in }, clock: { clock.now })
        play.markReady()
        return play
    }

    /// Feeds one pose per 1/60 s from `from` to `to`, seconds, with the phone still in the room's middle.
    private func feed(_ play: PlayModel, clock: PassingClock, from: Double, to: Double) {
        var index = Int(from * 60)
        while Double(index) / 60 <= to + 1e-9 {
            let pose = cameraPose(Vec2(0.6, 0.6), time: Double(index) / 60)
            clock.now = pose.time
            play.receive(pose)
            index += 1
        }
    }

    func testLoopOpensWithTheFromBehindLineAndThenTheHoldHint() {
        let clock = PassingClock()
        let play = makePlay(level: .loop, mode: .story, hasPeeked: false, clock: clock)
        feed(play, clock: clock, from: 0, to: 0.5)
        XCTAssertEqual(play.passingLine, .fromBehind)
        feed(play, clock: clock, from: 0.5, to: 4.5)
        XCTAssertEqual(play.passingLine, .holdToPeek, "the hold hint follows the line after four seconds")
    }

    func testFlipShowsOnlyTheHoldHint() {
        let clock = PassingClock()
        let play = makePlay(level: .flip, mode: .story, hasPeeked: false, clock: clock)
        feed(play, clock: clock, from: 0, to: 0.5)
        XCTAssertEqual(play.passingLine, .holdToPeek)
    }

    func testAPlayerWhoHasPeekedBeforeSeesNoHoldHint() {
        let clock = PassingClock()
        let play = makePlay(level: .loop, mode: .story, hasPeeked: true, clock: clock)
        feed(play, clock: clock, from: 0, to: 4.5)
        XCTAssertNil(play.passingLine, "the hold hint is retired once the player has held the screen")
    }

    func testHoldingTheScreenRetiresTheHoldHintForGood() {
        let clock = PassingClock()
        let play = makePlay(level: .loop, mode: .story, hasPeeked: false, clock: clock)
        feed(play, clock: clock, from: 0, to: 4.5)
        XCTAssertEqual(play.passingLine, .holdToPeek)
        clock.now = 4.5
        play.setPeeking(true)
        feed(play, clock: clock, from: 4.5, to: 5.2)
        clock.now = 5.2
        XCTAssertTrue(play.setPeeking(false), "a long hold with the rooms showing is a peek")
        XCTAssertNil(play.passingLine, "the hint goes at once")
        feed(play, clock: clock, from: 5.2, to: 12)
        XCTAssertNil(play.passingLine, "and does not come back in this level")
    }

    func testAWanderLevelSaysNothingIsToFindBeforeTheHoldHint() {
        let clock = PassingClock()
        let play = makePlay(level: .loop, mode: .wander, hasPeeked: false, clock: clock)
        feed(play, clock: clock, from: 0, to: 3.9)
        XCTAssertEqual(play.passingLine, .wander)
        feed(play, clock: clock, from: 4.2, to: 4.6)
        XCTAssertEqual(play.passingLine, .holdToPeek, "and never the figure's line, which is for the story")
    }

    func testAWanderLevelThatHasBeenPeekedAtShowsOnlyItsLine() {
        let clock = PassingClock()
        let play = makePlay(level: .bent, mode: .wander, hasPeeked: true, clock: clock)
        feed(play, clock: clock, from: 0, to: 0.5)
        XCTAssertEqual(play.passingLine, .wander)
        feed(play, clock: clock, from: 4.2, to: 6)
        XCTAssertNil(play.passingLine)
    }
}
#endif
