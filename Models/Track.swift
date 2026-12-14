import Foundation
import SwiftData

@Model
final class Track: Identifiable {
    @Attribute(.unique) var id: UUID
    var title: String
    var artist: String
    var album: String
    var albumArtist: String
    var composer: String
    var genre: String
    var grouping: String
    var year: Int?
    var trackNumber: Int?
    var trackTotal: Int?
    var discNumber: Int?
    var discTotal: Int?
    var duration: Double
    var sampleRate: Double
    var bitDepth: Int?
    var bitrateKbps: Int?
    var channels: Int?
    var codec: String
    var relativePath: String?
    var bookmarkData: Data?
    var originalFilename: String
    var folderPath: String
    var isLinked: Bool
    var fileSize: Int64
    var addedAt: Date
    var modifiedAt: Date?

    var playCount: Int
    var skipCount: Int
    var rating: Int
    var isFavorite: Bool
    var isHidden: Bool
    var isAvailable: Bool
    var lastPlayedAt: Date?

    var artworkKey: String?
    var embeddedLyrics: String?
    var sidecarLyrics: String?
    var customLyrics: String?
    var lyricsOffset: Double
    var lyricsSource: String?
    var lyricsTranslation: String?

    var replayGainTrackGain: Double?
    var replayGainTrackPeak: Double?
    var customTagsJSON: String

    init(
        id: UUID = UUID(),
        title: String,
        artist: String,
        album: String,
        albumArtist: String,
        composer: String,
        genre: String,
        grouping: String,
        year: Int?,
        trackNumber: Int?,
        trackTotal: Int?,
        discNumber: Int?,
        discTotal: Int?,
        duration: Double,
        sampleRate: Double,
        bitDepth: Int?,
        bitrateKbps: Int?,
        channels: Int?,
        codec: String,
        relativePath: String?,
        bookmarkData: Data?,
        originalFilename: String,
        folderPath: String,
        isLinked: Bool,
        fileSize: Int64,
        addedAt: Date = Date(),
        modifiedAt: Date? = nil,
        artworkKey: String? = nil,
        embeddedLyrics: String? = nil,
        sidecarLyrics: String? = nil,
        customLyrics: String? = nil,
        lyricsOffset: Double = 0,
        lyricsSource: String? = nil,
        lyricsTranslation: String? = nil,
        replayGainTrackGain: Double? = nil,
        replayGainTrackPeak: Double? = nil,
        customTagsJSON: String = "[]"
    ) {
        self.id = id
        self.title = title
        self.artist = artist
        self.album = album
        self.albumArtist = albumArtist
        self.composer = composer
        self.genre = genre
        self.grouping = grouping
        self.year = year
        self.trackNumber = trackNumber
        self.trackTotal = trackTotal
        self.discNumber = discNumber
        self.discTotal = discTotal
        self.duration = duration
        self.sampleRate = sampleRate
        self.bitDepth = bitDepth
        self.bitrateKbps = bitrateKbps
        self.channels = channels
        self.codec = codec
        self.relativePath = relativePath
        self.bookmarkData = bookmarkData
        self.originalFilename = originalFilename
        self.folderPath = folderPath
        self.isLinked = isLinked
        self.fileSize = fileSize
        self.addedAt = addedAt
        self.modifiedAt = modifiedAt
        self.playCount = 0
        self.skipCount = 0
        self.rating = 0
        self.isFavorite = false
        self.isHidden = false
        self.isAvailable = true
        self.lastPlayedAt = nil
        self.artworkKey = artworkKey
        self.embeddedLyrics = embeddedLyrics
        self.sidecarLyrics = sidecarLyrics
        self.customLyrics = customLyrics
        self.lyricsOffset = lyricsOffset
        self.lyricsSource = lyricsSource
        self.lyricsTranslation = lyricsTranslation
        self.replayGainTrackGain = replayGainTrackGain
        self.replayGainTrackPeak = replayGainTrackPeak
        self.customTagsJSON = customTagsJSON
    }
}

extension Track {
    var formatBadge: String {
        var pieces: [String] = [codec.uppercased()]
        if let bitDepth, bitDepth > 0, sampleRate > 0 {
            pieces.append("\(bitDepth)-bit / \(formattedSampleRate)")
        } else if sampleRate > 0 {
            pieces.append(formattedSampleRate)
        }
        return pieces.joined(separator: " · ")
    }

    var formattedSampleRate: String {
        guard sampleRate > 0 else { return "" }
        let khz = sampleRate / 1000.0
        if khz == khz.rounded() {
            return "\(Int(khz)) kHz"
        }
        return String(format: "%.1f kHz", khz)
    }

    var isHiRes: Bool {
        sampleRate > 48000 || (bitDepth ?? 0) > 16
    }

    var isLossless: Bool {
        ["flac", "alac", "wav", "wave", "aiff", "aif", "ape", "wv", "tta", "dsf", "dff", "caf"].contains(codec.lowercased())
    }

    var formatSummary: String {
        var parts: [String] = []
        if bitrateKbps ?? 0 > 0, let bitrateKbps { parts.append("\(bitrateKbps) kbps") }
        if sampleRate > 0 { parts.append(formattedSampleRate) }
        if let channels { parts.append(channels == 1 ? "Mono" : channels == 2 ? "Stereo" : "\(channels) ch") }
        return parts.joined(separator: " · ")
    }

    var folderComponents: [String] {
        folderPath.split(separator: "/").map(String.init)
    }

    var searchableText: String {
        [
            title,
            artist,
            album,
            albumArtist,
            composer,
            genre,
            grouping,
            customLyrics ?? embeddedLyrics ?? sidecarLyrics ?? ""
        ].joined(separator: " ")
    }

    func applyBackup(_ state: BackupTrackState) {
        isFavorite = state.isFavorite
        rating = min(max(state.rating, 0), 5)
        playCount = max(playCount, state.playCount)
        skipCount = max(skipCount, state.skipCount)
        if let lastPlayedAt {
            if let backupDate = state.lastPlayedAt, backupDate > lastPlayedAt {
                self.lastPlayedAt = backupDate
            }
        } else {
            lastPlayedAt = state.lastPlayedAt
        }
        if let customLyrics = state.customLyrics, !customLyrics.isEmpty {
            self.customLyrics = customLyrics
        }
        if state.lyricsOffset != 0 {
            lyricsOffset = state.lyricsOffset
        }
        if !state.customTagsJSON.isEmpty, state.customTagsJSON != "[]" {
            customTagsJSON = state.customTagsJSON
        }
    }

    func backupState() -> BackupTrackState {
        BackupTrackState(
            filename: originalFilename,
            title: title,
            artist: artist,
            album: album,
            duration: duration,
            isFavorite: isFavorite,
            rating: rating,
            playCount: playCount,
            skipCount: skipCount,
            lastPlayedAt: lastPlayedAt,
            customLyrics: customLyrics,
            lyricsOffset: lyricsOffset,
            customTagsJSON: customTagsJSON
        )
    }
}
