#if canImport(CoreVideo) && canImport(CoreGraphics)
import BentUI
import XCTest

final class PlayAnnouncerTests: XCTestCase {
    func testOnlyAChangeIsSaid() {
        var announcer = PlayAnnouncer()
        XCTAssertEqual(announcer.speech(notice: nil, objective: "Find the lantern", message: nil, passing: nil),
                       [PlayAnnouncer.Speech(text: "Find the lantern", urgent: false)])
        XCTAssertEqual(announcer.speech(notice: nil, objective: "Find the lantern", message: nil, passing: nil), [],
                       "the same objective, frame after frame, is said once")
    }

    func testANoticeIsUrgentAndComesBeforeTheOtherWordsInTheSameFrame() {
        var announcer = PlayAnnouncer()
        let said = announcer.speech(notice: "Slow down", objective: "Find the lantern",
                                    message: "Four doors, and you're not home.", passing: "That's you, from behind.")
        XCTAssertEqual(said.map(\.text), ["Slow down", "Find the lantern", "Four doors, and you're not home.",
                                          "That's you, from behind."])
        XCTAssertEqual(said.map(\.urgent), [true, false, false, false])
    }

    func testANoticeIsSaidAgainWhenItReturnsAfterClearing() {
        var announcer = PlayAnnouncer()
        XCTAssertEqual(announcer.speech(notice: "Slow down", objective: nil, message: nil, passing: nil).map(\.text),
                       ["Slow down"])
        XCTAssertEqual(announcer.speech(notice: nil, objective: nil, message: nil, passing: nil), [])
        XCTAssertEqual(announcer.speech(notice: "Slow down", objective: nil, message: nil, passing: nil).map(\.text),
                       ["Slow down"], "a notice that came back is new speech")
    }

    func testTheSameTextIsNotSaidTwiceInARow() {
        var announcer = PlayAnnouncer()
        _ = announcer.speech(notice: nil, objective: "Walk round the ringed pillar", message: nil, passing: nil)
        let said = announcer.speech(notice: "Walk round the ringed pillar", objective: nil, message: nil, passing: nil)
        XCTAssertEqual(said, [], "the same words from another channel are not said twice in a row")
    }

    func testTheCardLineAndBuildingAreSaidOnceEach() {
        var announcer = PlayAnnouncer()
        XCTAssertEqual(announcer.speech(notice: nil, objective: nil, message: nil, passing: nil,
                                        card: "Home again.", building: "Building the rooms…").map(\.text),
                       ["Home again.", "Building the rooms…"])
        XCTAssertEqual(announcer.speech(notice: nil, objective: nil, message: nil, passing: nil,
                                        card: "Home again.", building: nil), [])
    }

    func testAClearedLineIsNotSaid() {
        var announcer = PlayAnnouncer()
        _ = announcer.speech(notice: nil, objective: nil, message: "Five doors, and you're home.", passing: nil)
        XCTAssertEqual(announcer.speech(notice: nil, objective: nil, message: nil, passing: nil), [],
                       "a message going away is not announced")
    }
}

final class WayDirectionTests: XCTestCase {
    func testEachDirectionTakesTheNinetyDegreesCentredOnIt() {
        XCTAssertEqual(Words.direction(radians: 0), "ahead")
        XCTAssertEqual(Words.direction(radians: Double.pi / 2), "turn right")
        XCTAssertEqual(Words.direction(radians: Double.pi), "turn round")
        XCTAssertEqual(Words.direction(radians: 3 * Double.pi / 2), "turn left")
    }

    func testEachWordTakesTheFortyFiveDegreesCentredOnIt() {
        let edge = Double.pi / 8
        XCTAssertEqual(Words.direction(radians: edge - 0.01), "ahead")
        XCTAssertEqual(Words.direction(radians: edge + 0.01), "bear right")
        XCTAssertEqual(Words.direction(radians: -edge - 0.01), "bear left")
        XCTAssertEqual(Words.direction(radians: Double.pi - edge - 0.01), "turn right")
        XCTAssertEqual(Words.direction(radians: -Double.pi + edge + 0.01), "turn left")
    }

    func testAnglesWrapAroundTheCircle() {
        XCTAssertEqual(Words.direction(radians: -Double.pi / 2), "turn left")
        XCTAssertEqual(Words.direction(radians: 2 * Double.pi + 0.1), "ahead")
        XCTAssertEqual(Words.direction(radians: 5 * Double.pi), "turn round")
    }
}
#endif
