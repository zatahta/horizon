import XCTest
@testable import Horizon

final class QueueLogicTests: XCTestCase {
    private let a = UUID()
    private let b = UUID()
    private let c = UUID()

    func testAdvancePrefersManualUpNextThenContext() {
        var snapshot = QueueSnapshot(context: [a, b, c], contextIndex: 0, upNext: [c], currentTrackID: a)
        let next = QueueEngine.advance(snapshot: &snapshot, repeatMode: .off, stopAfterCurrent: false)
        XCTAssertEqual(next, c)
        XCTAssertEqual(snapshot.history, [a])
        XCTAssertTrue(snapshot.upNext.isEmpty)

        let following = QueueEngine.advance(snapshot: &snapshot, repeatMode: .off, stopAfterCurrent: false)
        XCTAssertEqual(following, b)
        XCTAssertEqual(snapshot.history, [a, c])
        XCTAssertEqual(snapshot.contextIndex, 1)
    }

    func testRepeatAllWrapsAndRepeatOffStops() {
        var snapshot = QueueSnapshot(context: [a, b], contextIndex: 1, currentTrackID: b)
        let wrapped = QueueEngine.advance(snapshot: &snapshot, repeatMode: .all, stopAfterCurrent: false)
        XCTAssertEqual(wrapped, a)
        XCTAssertEqual(snapshot.contextIndex, 0)

        var ending = QueueSnapshot(context: [a], contextIndex: 0, currentTrackID: a)
        XCTAssertNil(QueueEngine.advance(snapshot: &ending, repeatMode: .off, stopAfterCurrent: false))
    }

    func testStopAfterCurrentStopsWithoutAdvancing() {
        var snapshot = QueueSnapshot(context: [a, b], contextIndex: 0, upNext: [c], currentTrackID: a, stopAfterCurrent: true)
        XCTAssertNil(QueueEngine.advance(snapshot: &snapshot, repeatMode: .all, stopAfterCurrent: true))
        XCTAssertFalse(snapshot.stopAfterCurrent)
        XCTAssertEqual(snapshot.upNext, [c])
    }

    func testSmartShuffleHonorsFirstContainsAllAndAvoidsBackToBackArtist() {
        let ids = (0..<12).map { _ in UUID() }
        var metadata: [UUID: ShuffleMetadata] = [:]
        for (index, id) in ids.enumerated() {
            metadata[id] = ShuffleMetadata(
                artist: index % 2 == 0 ? "Artist A" : "Artist B",
                playCount: index % 3,
                rating: index % 5
            )
        }
        let first = ids[3]
        let shuffled = SmartShufflePlanner.shuffled(
            trackIDs: ids,
            firstID: first,
            metadata: metadata,
            weightlessPlayedHigherRated: true,
            avoidBackToBackArtist: true,
            seed: 42
        )
        XCTAssertEqual(shuffled.count, ids.count)
        XCTAssertEqual(Set(shuffled), Set(ids))
        XCTAssertEqual(shuffled.first, first)
        for index in 1..<shuffled.count {
            let previous = metadata[shuffled[index - 1]]?.artist
            let current = metadata[shuffled[index]]?.artist
            XCTAssertNotEqual(previous, current, "Same artist appeared back-to-back at index \(index)")
        }
    }

    func testPreviousRestoresHistoryAndPushesCurrentToUpNext() {
        var snapshot = QueueSnapshot(context: [a, b], contextIndex: 1, history: [a], currentTrackID: b)
        let previous = QueueEngine.previous(snapshot: &snapshot)
        XCTAssertEqual(previous, a)
        XCTAssertEqual(snapshot.currentTrackID, a)
        XCTAssertEqual(snapshot.upNext, [b])
        XCTAssertTrue(snapshot.history.isEmpty)
    }
}
