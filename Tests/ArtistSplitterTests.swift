import XCTest
@testable import Horizon

final class ArtistSplitterTests: XCTestCase {
    func testSplitsCommonDelimiters() {
        let splitter = ArtistSplitter.standard
        XCTAssertEqual(splitter.split("Artist A; Artist B"), ["Artist A", "Artist B"])
        XCTAssertEqual(splitter.split("Artist A feat. Artist B"), ["Artist A", "Artist B"])
        XCTAssertEqual(splitter.split("Artist A & Artist B"), ["Artist A", "Artist B"])
        XCTAssertEqual(splitter.split("Artist A / Artist B"), ["Artist A", "Artist B"])
    }

    func testWhitelistProtectsNames() {
        let splitter = ArtistSplitter.standard
        XCTAssertEqual(splitter.split("AC/DC"), ["AC/DC"])
        XCTAssertEqual(splitter.split("Simon & Garfunkel"), ["Simon & Garfunkel"])
        XCTAssertEqual(splitter.split("Earth, Wind & Fire"), ["Earth, Wind & Fire"])
    }

    func testWhitelistInsideLargerStringAndDeduplication() {
        let splitter = ArtistSplitter.standard
        XCTAssertEqual(splitter.split("AC/DC; AC/DC"), ["AC/DC"])
        XCTAssertEqual(splitter.split("Simon & Garfunkel feat. Someone"), ["Simon & Garfunkel", "Someone"])
    }

    func testTextNormalizerFoldAndSortTitle() {
        XCTAssertEqual(TextNormalizer.sortTitle("The Beatles"), "beatles")
        XCTAssertEqual(TextNormalizer.sortTitle("A Perfect Circle"), "perfect circle")
        XCTAssertEqual(TextNormalizer.folded("Beyoncé"), "beyonce")
        XCTAssertTrue(TextNormalizer.matches("cafe", in: "Café"))
    }
}
