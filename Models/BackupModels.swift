import Foundation

struct BackupTrackState: Codable, Equatable, Sendable {
    let filename: String
    let title: String
    let artist: String
    let album: String
    let duration: Double
    let isFavorite: Bool
    let rating: Int
    let playCount: Int
    let skipCount: Int
    let lastPlayedAt: Date?
    let customLyrics: String?
    let lyricsOffset: Double
    let customTagsJSON: String
}

struct BackupPlaylist: Codable, Equatable, Sendable {
    let name: String
    let notes: String
    let pinned: Bool
    let tracks: [BackupTrackState]
}

struct BackupBookmark: Codable, Equatable, Sendable {
    let track: BackupTrackState
    let name: String
    let time: TimeInterval
    let createdAt: Date
}

struct BackupLoop: Codable, Equatable, Sendable {
    let track: BackupTrackState
    let name: String
    let startTime: TimeInterval
    let endTime: TimeInterval
}

struct BackupSmartPlaylist: Codable, Equatable, Sendable {
    let name: String
    let rulesJSON: String
    let limit: Int?
}

struct BackupArchive: Codable, Equatable, Sendable {
    static let currentVersion = 1
    let version: Int
    let createdAt: Date
    let settings: [String: String]
    let tracks: [BackupTrackState]
    let playlists: [BackupPlaylist]
    let smartPlaylists: [BackupSmartPlaylist]
    let bookmarks: [BackupBookmark]
    let loops: [BackupLoop]
    let eqPresets: [EQPreset]

    init(
        version: Int = BackupArchive.currentVersion,
        createdAt: Date = Date(),
        settings: [String: String],
        tracks: [BackupTrackState],
        playlists: [BackupPlaylist],
        smartPlaylists: [BackupSmartPlaylist] = [],
        bookmarks: [BackupBookmark],
        loops: [BackupLoop],
        eqPresets: [EQPreset]
    ) {
        self.version = version
        self.createdAt = createdAt
        self.settings = settings
        self.tracks = tracks
        self.playlists = playlists
        self.smartPlaylists = smartPlaylists
        self.bookmarks = bookmarks
        self.loops = loops
        self.eqPresets = eqPresets
    }
}

struct BackupMatchCandidate: Equatable, Sendable {
    let id: UUID
    let filename: String
    let title: String
    let artist: String
    let album: String
    let duration: Double
}

enum BackupMatcher {
    static func filename(_ path: String) -> String {
        URL(fileURLWithPath: path).lastPathComponent
    }

    static func score(reference: BackupTrackState, candidate: BackupMatchCandidate) -> Int {
        var points = 0
        let refFilename = TextNormalizer.folded(reference.filename)
        let candidateFilename = TextNormalizer.folded(candidate.filename)
        if !refFilename.isEmpty && refFilename == candidateFilename {
            points += 100
        }

        let durationDifference = abs(reference.duration - candidate.duration)
        if durationDifference <= 0.25 {
            points += 40
        } else if durationDifference <= 1.0 {
            points += 30
        } else if durationDifference <= 3.0 {
            points += 10
        } else if durationDifference > 8.0 {
            points -= 60
        }

        let refTitle = TextNormalizer.folded(reference.title)
        let candidateTitle = TextNormalizer.folded(candidate.title)
        if !refTitle.isEmpty && refTitle == candidateTitle {
            points += 60
        } else if !refTitle.isEmpty && !candidateTitle.isEmpty &&
                    (refTitle.contains(candidateTitle) || candidateTitle.contains(refTitle)) {
            points += 25
        }

        let refArtist = TextNormalizer.folded(reference.artist)
        let candidateArtist = TextNormalizer.folded(candidate.artist)
        if !refArtist.isEmpty && refArtist == candidateArtist {
            points += 40
        } else if !refArtist.isEmpty && !candidateArtist.isEmpty &&
                    (refArtist.contains(candidateArtist) || candidateArtist.contains(refArtist)) {
            points += 15
        }

        let refAlbum = TextNormalizer.folded(reference.album)
        let candidateAlbum = TextNormalizer.folded(candidate.album)
        if !refAlbum.isEmpty && refAlbum == candidateAlbum {
            points += 20
        }

        return points
    }

    static func match(references: [BackupTrackState], candidates: [BackupMatchCandidate]) -> [Int: UUID] {
        struct Pair {
            let refIndex: Int
            let candidateID: UUID
            let score: Int
        }

        var pairs: [Pair] = []
        for (index, reference) in references.enumerated() {
            for candidate in candidates {
                let points = score(reference: reference, candidate: candidate)
                if points >= 90 {
                    pairs.append(Pair(refIndex: index, candidateID: candidate.id, score: points))
                }
            }
        }

        pairs.sort { left, right in
            if left.score != right.score { return left.score > right.score }
            if left.refIndex != right.refIndex { return left.refIndex < right.refIndex }
            return left.candidateID.uuidString < right.candidateID.uuidString
        }

        var result: [Int: UUID] = [:]
        var matchedRefs = Set<Int>()
        var used = Set<UUID>()
        for pair in pairs where !matchedRefs.contains(pair.refIndex) && !used.contains(pair.candidateID) {
            result[pair.refIndex] = pair.candidateID
            matchedRefs.insert(pair.refIndex)
            used.insert(pair.candidateID)
        }
        return result
    }
}
