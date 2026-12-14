import XCTest
@testable import Horizon

final class PlaylistParsersTests: XCTestCase {
    func testM3UParsesExtInfAndPaths() {
        let content = """
        #EXTM3U
        #EXTINF:201,Artist Name - Song Title
        Music/Artist/Song.flac
        # a comment
        #EXTINF:-1,Another Song
        /external/Another.mp3
        """
        let entries = M3UParser.parse(content)
        XCTAssertEqual(entries.count, 2)
        XCTAssertEqual(entries[0].path, "Music/Artist/Song.flac")
        XCTAssertEqual(entries[0].duration, 201)
        XCTAssertEqual(entries[0].artist, "Artist Name")
        XCTAssertEqual(entries[0].title, "Song Title")
        XCTAssertEqual(entries[1].path, "/external/Another.mp3")
        XCTAssertNil(entries[1].duration)
        XCTAssertEqual(entries[1].title, "Another Song")
    }

    func testM3UExport() {
        let exported = M3UParser.export(paths: ["a.flac", "b.mp3"], titles: ["A", "B"], durations: [120, 180])
        XCTAssertTrue(exported.hasPrefix("#EXTM3U"))
        XCTAssertTrue(exported.contains("#EXTINF:120,A"))
        XCTAssertTrue(exported.contains("b.mp3"))
    }

    func testCUEParserReadsTracksAndIndexTimes() {
        let cue = """
        REM GENRE Rock
        PERFORMER "Album Artist"
        TITLE "Album Title"
        FILE "album.flac" WAVE
          TRACK 01 AUDIO
            TITLE "Track One"
            PERFORMER "Artist One"
            INDEX 01 00:00:00
          TRACK 02 AUDIO
            TITLE "Track Two"
            INDEX 00 03:10:00
            INDEX 01 03:12:30
        """
        let sheet = CUESheetParser.parse(cue)
        XCTAssertEqual(sheet.file, "album.flac")
        XCTAssertEqual(sheet.title, "Album Title")
        XCTAssertEqual(sheet.performer, "Album Artist")
        XCTAssertEqual(sheet.tracks.count, 2)
        XCTAssertEqual(sheet.tracks[0].title, "Track One")
        XCTAssertEqual(sheet.tracks[0].performer, "Artist One")
        XCTAssertEqual(sheet.tracks[0].startTime, 0, accuracy: 0.001)
        XCTAssertEqual(sheet.tracks[1].number, 2)
        XCTAssertEqual(sheet.tracks[1].performer, "Album Artist")
        XCTAssertEqual(sheet.tracks[1].startTime, 192.4, accuracy: 0.01)
    }
}
