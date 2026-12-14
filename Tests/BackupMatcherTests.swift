import XCTest
@testable import Horizon

final class BackupMatcherTests: XCTestCase {
    private func state(
        filename: String,
        title: String,
        artist: String,
        album: String = "Album",
        duration: Double,
        favorite: Bool = false,
        rating: Int = 0,
        playCount: Int = 0
    ) -> BackupTrackState {
        BackupTrackState(
            filename: filename,
            title: title,
            artist: artist,
            album: album,
            duration: duration,
            isFavorite: favorite,
            rating: rating,
            playCount: playCount,
            skipCount: 0,
            lastPlayedAt: nil,
            customLyrics: nil,
            lyricsOffset: 0,
            customTagsJSON: "[]"
        )
    }

    private func candidate(id: UUID = UUID(), filename: String, title: String, artist: String, album: String = "Album", duration: Double) -> BackupMatchCandidate {
        BackupMatchCandidate(id: id, filename: filename, title: title, artist: artist, album: album, duration: duration)
    }

    func testFilenameAndDurationMatchAfterReinstall() {
        let reference = state(filename: "01 Track.flac", title: "Track", artist: "Artist", duration: 210.0)
        let target = candidate(filename: "01 Track.flac", title: "Track", artist: "Artist", duration: 210.1)
        let match = BackupMatcher.match(references: [reference], candidates: [target])
        XCTAssertEqual(match[0], target.id)
    }

    func testTitleArtistDurationFallbackWhenFilenameChanges() {
        let reference = state(filename: "old-name.flac", title: "Track", artist: "Artist", duration: 210.0)
        let target = candidate(filename: "new-name.flac", title: "Track", artist: "Artist", duration: 210.2)
        let match = BackupMatcher.match(references: [reference], candidates: [target])
        XCTAssertEqual(match[0], target.id)
    }

    func testMismatchedDurationRejectsCandidate() {
        let reference = state(filename: "Track.flac", title: "Track", artist: "Artist", duration: 210.0)
        let target = candidate(filename: "Track.flac", title: "Different", artist: "Other", duration: 500.0)
        let match = BackupMatcher.match(references: [reference], candidates: [target])
        XCTAssertNil(match[0])
    }

    func testCandidateCannotBeReusedForTwoReferences() {
        let first = state(filename: "Same.flac", title: "Same", artist: "Artist", duration: 100.0)
        let second = state(filename: "Same.flac", title: "Same", artist: "Artist", duration: 100.0)
        let target = candidate(filename: "Same.flac", title: "Same", artist: "Artist", duration: 100.0)
        let match = BackupMatcher.match(references: [first, second], candidates: [target])
        XCTAssertEqual(match[0], target.id)
        XCTAssertNil(match[1])
    }

    func testBackupArchiveRoundTrip() throws {
        let archive = BackupArchive(
            settings: ["horizon.appearance": "oled"],
            tracks: [state(filename: "a.flac", title: "A", artist: "Artist", duration: 123.0, favorite: true, rating: 5, playCount: 7)],
            playlists: [BackupPlaylist(name: "Mix", notes: "Notes", pinned: true, tracks: [state(filename: "a.flac", title: "A", artist: "Artist", duration: 123.0)])],
            smartPlaylists: [BackupSmartPlaylist(name: "Favs", rulesJSON: "[]", limit: 25)],
            bookmarks: [],
            loops: [],
            eqPresets: [EQPreset(name: "Warm", gains: Array(repeating: 1, count: 10), preamp: -2)]
        )
        let data = try JSONEncoder().encode(archive)
        let decoded = try JSONDecoder().decode(BackupArchive.self, from: data)
        XCTAssertEqual(decoded, archive)
    }
}
