import BentAR
import BentLevels
@testable import BentUI
import XCTest

@MainActor
final class ProgressStoreTests: XCTestCase {
    /// A fresh, empty defaults database, so tests never touch the app's own values.
    private func makeDefaults() -> UserDefaults {
        let name = "ProgressStoreTests-\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: name)!
        defaults.removePersistentDomain(forName: name)
        return defaults
    }

    func testProgressSurvivesARelaunch() async {
        let defaults = makeDefaults()
        let first = ProgressStore(defaults: defaults)
        first.complete(.loop)
        first.complete(.flip)

        let relaunched = ProgressStore(defaults: defaults)
        XCTAssertTrue(relaunched.progress.hasCompleted(.loop))
        XCTAssertTrue(relaunched.progress.hasCompleted(.flip))
        XCTAssertFalse(relaunched.progress.hasCompleted(.bent))
        XCTAssertFalse(relaunched.progress.wanderingUnlocked)
    }

    func testFinishingBentUnlocksWandering() async {
        let defaults = makeDefaults()
        ProgressStore(defaults: defaults).complete(.bent)
        XCTAssertTrue(ProgressStore(defaults: defaults).progress.wanderingUnlocked)
    }

    func testCorruptProgressReadsAsNone() async {
        let defaults = makeDefaults()
        defaults.set(Data("not json".utf8), forKey: ProgressStore.progressKey)
        let store = ProgressStore(defaults: defaults)
        XCTAssertEqual(store.progress, BentLevels.Progress())
    }

    func testFirstRunNoteIsShownOnce() async {
        let defaults = makeDefaults()
        let store = ProgressStore(defaults: defaults)
        XCTAssertFalse(store.firstRunSeen)
        store.markFirstRunSeen()
        XCTAssertTrue(ProgressStore(defaults: defaults).firstRunSeen)
    }

    func testTheGuideIsOnAtFirstAndRemembersWhenTurnedOff() async {
        let defaults = makeDefaults()
        let store = ProgressStore(defaults: defaults)
        XCTAssertTrue(store.guideOn)
        store.setGuideOn(false)
        XCTAssertFalse(ProgressStore(defaults: defaults).guideOn)
        store.setGuideOn(true)
        XCTAssertTrue(ProgressStore(defaults: defaults).guideOn)
    }

    func testPeekHintStopsAfterThePlayerPeeks() async {
        let defaults = makeDefaults()
        let store = ProgressStore(defaults: defaults)
        XCTAssertFalse(store.hasPeeked)
        store.markPeeked()
        XCTAssertTrue(ProgressStore(defaults: defaults).hasPeeked)
    }
}
