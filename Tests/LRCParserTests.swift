import XCTest
@testable import Horizon

final class LRCParserTests: XCTestCase {
    func testParsesStandardTimestampsAndSortsLines() {
        let lrc = """
        [ti:Song]
        [ar:Artist]
        [00:12.50]Second line
        [00:02.00]First line
        [00:20.000]Third line
        """
        let document = LRCParser.parse(lrc)
        XCTAssertTrue(document.isSynced)
        XCTAssertFalse(document.isEnhanced)
        XCTAssertEqual(document.lines.map(\.text), ["First line", "Second line", "Third line"])
        XCTAssertEqual(document.lines[0].time, 2.0, accuracy: 0.001)
        XCTAssertEqual(document.lines[1].time, 12.5, accuracy: 0.001)
        XCTAssertEqual(document.lines[2].time, 20.0, accuracy: 0.001)
    }

    func testMultipleTimestampsOnOneLineCreateMultipleLines() {
        let lrc = "[00:05.00][00:15.00]Chorus"
        let document = LRCParser.parse(lrc)
        XCTAssertEqual(document.lines.count, 2)
        XCTAssertEqual(document.lines[0].time, 5.0, accuracy: 0.001)
        XCTAssertEqual(document.lines[1].time, 15.0, accuracy: 0.001)
        XCTAssertEqual(document.lines.map(\.text), ["Chorus", "Chorus"])
    }

    func testOffsetMetadataShiftsTimestamps() {
        let lrc = """
        [offset:500]
        [00:10.00]Shifted
        """
        let document = LRCParser.parse(lrc)
        XCTAssertEqual(document.lines.first?.time ?? 0, 10.5, accuracy: 0.001)
    }

    func testEnhancedWordTimestamps() {
        let lrc = "[00:10.00]<00:10.00>Hello <00:10.50>world"
        let document = LRCParser.parse(lrc)
        XCTAssertTrue(document.isEnhanced)
        XCTAssertEqual(document.lines.count, 1)
        XCTAssertEqual(document.lines[0].text, "Hello world")
        XCTAssertEqual(document.lines[0].words.count, 2)
        XCTAssertEqual(document.lines[0].words[1].time, 10.5, accuracy: 0.001)
    }

    func testPlainLyricsRemainPlain() {
        let document = LRCParser.parse("Just plain lyrics\nSecond line")
        XCTAssertFalse(document.isSynced)
        XCTAssertEqual(document.plainText, "Just plain lyrics\nSecond line")
    }

    func testActiveLineLookupAndExportRoundTrip() {
        let document = LRCParser.parse("[00:01.00]One\n[00:05.00]Two")
        XCTAssertNil(document.activeLineIndex(at: 0.5))
        XCTAssertEqual(document.activeLineIndex(at: 1.0), 0)
        XCTAssertEqual(document.activeLineIndex(at: 4.9), 0)
        XCTAssertEqual(document.activeLineIndex(at: 7.0), 1)

        let exported = LRCExporter.export(document, offset: 1.0)
        let reparsed = LRCParser.parse(exported)
        XCTAssertEqual(reparsed.lines.count, 2)
        XCTAssertEqual(reparsed.lines[0].time, 2.0, accuracy: 0.02)
        XCTAssertEqual(reparsed.lines[1].time, 6.0, accuracy: 0.02)
    }

    func testTranslationPairsByTimestampOrLineIndex() {
        let document = LRCParser.parse("[00:01.00]Hello\n[00:05.00]World")
        let syncedTranslation = document.appending(translation: "[00:01.00]Hola\n[00:05.00]Mundo")
        XCTAssertEqual(syncedTranslation.lines.map(\.translation), ["Hola", "Mundo"])
        let plainTranslation = document.appending(translation: "Hola\nMundo")
        XCTAssertEqual(plainTranslation.lines.map(\.translation), ["Hola", "Mundo"])
    }
}
