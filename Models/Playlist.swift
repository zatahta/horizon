import Foundation
import SwiftData

@Model
final class Playlist: Identifiable {
    @Attribute(.unique) var id: UUID
    var name: String
    var notes: String
    var createdAt: Date
    var updatedAt: Date
    var pinned: Bool
    var trackOrderJSON: String

    init(
        id: UUID = UUID(),
        name: String,
        notes: String = "",
        createdAt: Date = Date(),
        updatedAt: Date = Date(),
        pinned: Bool = false,
        trackIDs: [UUID] = []
    ) {
        self.id = id
        self.name = name
        self.notes = notes
        self.createdAt = createdAt
        self.updatedAt = updatedAt
        self.pinned = pinned
        self.trackOrderJSON = Playlist.encode(trackIDs)
    }

    var trackIDs: [UUID] {
        get { Playlist.decode(trackOrderJSON) }
        set {
            trackOrderJSON = Playlist.encode(newValue)
            updatedAt = Date()
        }
    }

    static func encode(_ ids: [UUID]) -> String {
        guard let data = try? JSONEncoder().encode(ids),
              let string = String(data: data, encoding: .utf8) else {
            return "[]"
        }
        return string
    }

    static func decode(_ json: String) -> [UUID] {
        guard let data = json.data(using: .utf8),
              let ids = try? JSONDecoder().decode([UUID].self, from: data) else {
            return []
        }
        return ids
    }
}

@Model
final class SmartPlaylist: Identifiable {
    @Attribute(.unique) var id: UUID
    var name: String
    var rulesJSON: String
    var limit: Int?
    var createdAt: Date

    init(id: UUID = UUID(), name: String, rulesJSON: String = "[]", limit: Int? = nil, createdAt: Date = Date()) {
        self.id = id
        self.name = name
        self.rulesJSON = rulesJSON
        self.limit = limit
        self.createdAt = createdAt
    }

    var rules: [SmartRule] {
        get {
            guard let data = rulesJSON.data(using: .utf8),
                  let rules = try? JSONDecoder().decode([SmartRule].self, from: data) else { return [] }
            return rules
        }
        set {
            if let data = try? JSONEncoder().encode(newValue), let string = String(data: data, encoding: .utf8) {
                rulesJSON = string
            }
        }
    }

    func matches(_ track: Track) -> Bool {
        rules.allSatisfy { $0.matches(track) }
    }
}

struct SmartRule: Codable, Equatable, Identifiable, Sendable {
    enum Field: String, Codable, CaseIterable, Sendable {
        case title, artist, album, genre, isFavorite, rating, minRating, lossless, hiRes, minPlayCount, notPlayedRecently
    }

    enum Comparison: String, Codable, CaseIterable, Sendable {
        case contains, equals, atLeast, atMost, isTrue
    }

    let id: UUID
    var field: Field
    var comparison: Comparison
    var value: String
    var numberValue: Double

    init(id: UUID = UUID(), field: Field, comparison: Comparison, value: String = "", numberValue: Double = 0) {
        self.id = id
        self.field = field
        self.comparison = comparison
        self.value = value
        self.numberValue = numberValue
    }

    func matches(_ track: Track) -> Bool {
        switch field {
        case .title:
            return compareText(track.title)
        case .artist:
            return compareText(track.artist)
        case .album:
            return compareText(track.album)
        case .genre:
            return compareText(track.genre)
        case .isFavorite:
            return track.isFavorite
        case .rating:
            return compareNumber(Double(track.rating))
        case .minRating:
            return Double(track.rating) >= numberValue
        case .lossless:
            return track.isLossless
        case .hiRes:
            return track.isHiRes
        case .minPlayCount:
            return Double(track.playCount) >= numberValue
        case .notPlayedRecently:
            guard let lastPlayedAt = track.lastPlayedAt else { return true }
            return Date().timeIntervalSince(lastPlayedAt) >= numberValue * 86_400
        }
    }

    private func compareText(_ text: String) -> Bool {
        let foldedText = TextNormalizer.folded(text)
        let foldedValue = TextNormalizer.folded(value)
        switch comparison {
        case .equals: return foldedText == foldedValue
        default: return foldedText.contains(foldedValue)
        }
    }

    private func compareNumber(_ number: Double) -> Bool {
        switch comparison {
        case .atMost: return number <= numberValue
        case .equals: return number == numberValue
        default: return number >= numberValue
        }
    }

    var summary: String {
        switch field {
        case .isFavorite: return "Favorite is true"
        case .lossless: return "Lossless is true"
        case .hiRes: return "Hi-Res is true"
        default:
            let comparisonText: String
            switch comparison {
            case .contains: comparisonText = "contains"
            case .equals: comparisonText = "is"
            case .atLeast: comparisonText = "≥"
            case .atMost: comparisonText = "≤"
            case .isTrue: comparisonText = "is"
            }
            let displayValue = [.rating, .minRating, .minPlayCount, .notPlayedRecently].contains(field) ? String(format: "%.0f", numberValue) : value
            return "\(field.rawValue) \(comparisonText) \(displayValue)"
        }
    }
}

@Model
final class PlayEvent: Identifiable {
    @Attribute(.unique) var id: UUID
    var trackID: UUID
    var title: String
    var artist: String
    var album: String
    var playedAt: Date
    var secondsPlayed: Double
    var completed: Bool
    var skipped: Bool

    init(
        id: UUID = UUID(),
        trackID: UUID,
        title: String,
        artist: String,
        album: String,
        playedAt: Date = Date(),
        secondsPlayed: Double,
        completed: Bool,
        skipped: Bool
    ) {
        self.id = id
        self.trackID = trackID
        self.title = title
        self.artist = artist
        self.album = album
        self.playedAt = playedAt
        self.secondsPlayed = secondsPlayed
        self.completed = completed
        self.skipped = skipped
    }
}

@Model
final class SavedBookmark: Identifiable {
    @Attribute(.unique) var id: UUID
    var trackID: UUID
    var name: String
    var time: TimeInterval
    var createdAt: Date

    init(id: UUID = UUID(), trackID: UUID, name: String, time: TimeInterval, createdAt: Date = Date()) {
        self.id = id
        self.trackID = trackID
        self.name = name
        self.time = time
        self.createdAt = createdAt
    }
}

@Model
final class SavedLoop: Identifiable {
    @Attribute(.unique) var id: UUID
    var trackID: UUID
    var name: String
    var startTime: TimeInterval
    var endTime: TimeInterval
    var createdAt: Date

    init(id: UUID = UUID(), trackID: UUID, name: String, startTime: TimeInterval, endTime: TimeInterval, createdAt: Date = Date()) {
        self.id = id
        self.trackID = trackID
        self.name = name
        self.startTime = startTime
        self.endTime = endTime
        self.createdAt = createdAt
    }
}
