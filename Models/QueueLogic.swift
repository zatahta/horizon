import Foundation

enum RepeatMode: String, Codable, CaseIterable, Sendable {
    case off
    case all
    case one

    var title: String {
        switch self {
        case .off: return "Repeat Off"
        case .all: return "Repeat All"
        case .one: return "Repeat One"
        }
    }

    var symbolName: String {
        switch self {
        case .off: return "repeat"
        case .all: return "repeat"
        case .one: return "repeat.1"
        }
    }
}

enum OnTapTrackBehavior: String, Codable, CaseIterable, Sendable {
    case replaceContext
    case playNext
    case addToQueue
    case ask

    var title: String {
        switch self {
        case .replaceContext: return "Replace Queue"
        case .playNext: return "Play Next"
        case .addToQueue: return "Add to Queue"
        case .ask: return "Ask"
        }
    }
}

struct ShuffleMetadata: Equatable, Sendable {
    let artist: String
    let playCount: Int
    let rating: Int

    init(artist: String, playCount: Int = 0, rating: Int = 0) {
        self.artist = artist
        self.playCount = playCount
        self.rating = rating
    }
}

struct SeededRandomNumberGenerator: RandomNumberGenerator {
    private var state: UInt64

    init(seed: UInt64) {
        state = seed == 0 ? 0x9E3779B97F4A7C15 : seed
    }

    mutating func next() -> UInt64 {
        state = state &* 6364136223846793005 &+ 1442695040888963407
        return state
    }
}

enum SmartShufflePlanner {
    static func shuffled(
        trackIDs: [UUID],
        firstID: UUID? = nil,
        metadata: [UUID: ShuffleMetadata],
        weightlessPlayedHigherRated: Bool,
        avoidBackToBackArtist: Bool,
        seed: UInt64? = nil
    ) -> [UUID] {
        guard trackIDs.count > 1 else { return trackIDs }
        var rng: any RandomNumberGenerator = seed.map { SeededRandomNumberGenerator(seed: $0) } ?? SystemRandomNumberGenerator()

        var remaining = trackIDs
        var result: [UUID] = []

        if let firstID, let index = remaining.firstIndex(of: firstID) {
            remaining.remove(at: index)
            result.append(firstID)
        }

        while !remaining.isEmpty {
            var candidates = Array(remaining.indices)
            if avoidBackToBackArtist, let last = result.last,
               let lastArtist = metadata[last]?.artist.lowercased(), !lastArtist.isEmpty {
                let allowed = candidates.filter { index in
                    let artist = metadata[remaining[index]]?.artist.lowercased() ?? ""
                    return artist != lastArtist
                }
                if !allowed.isEmpty {
                    candidates = allowed
                }
            }

            var weights: [Double] = []
            for index in candidates {
                let meta = metadata[remaining[index]] ?? ShuffleMetadata(artist: "")
                var weight = 1.0
                if weightlessPlayedHigherRated {
                    weight += Double(max(0, meta.rating)) * 1.4
                    weight += 1.0 / Double(meta.playCount + 1)
                }
                weights.append(max(0.01, weight))
            }

            let total = weights.reduce(0, +)
            var roll = Double.random(in: 0..<total, using: &rng)
            var chosenCandidatePosition = candidates.count - 1
            for (position, weight) in weights.enumerated() {
                roll -= weight
                if roll <= 0 {
                    chosenCandidatePosition = position
                    break
                }
            }
            let chosenIndex = candidates[chosenCandidatePosition]
            result.append(remaining.remove(at: chosenIndex))
        }
        return result
    }
}

struct QueueSnapshot: Codable, Equatable, Sendable {
    var context: [UUID] = []
    var contextIndex: Int?
    var upNext: [UUID] = []
    var history: [UUID] = []
    var currentTrackID: UUID?
    var position: TimeInterval = 0
    var repeatMode: RepeatMode = .off
    var isShuffled: Bool = false
    var stopAfterCurrent: Bool = false
}

enum QueueEngine {
    static func advance(
        snapshot: inout QueueSnapshot,
        repeatMode: RepeatMode,
        stopAfterCurrent: Bool
    ) -> UUID? {
        guard let current = snapshot.currentTrackID else { return nil }
        if stopAfterCurrent {
            snapshot.stopAfterCurrent = false
            return nil
        }
        if !snapshot.upNext.isEmpty {
            let next = snapshot.upNext.removeFirst()
            snapshot.history.append(current)
            snapshot.currentTrackID = next
            return next
        }
        guard repeatMode != .one else {
            snapshot.history.append(current)
            snapshot.position = 0
            return current
        }
        guard let index = snapshot.contextIndex, index + 1 < snapshot.context.count else {
            if repeatMode == .all, !snapshot.context.isEmpty {
                snapshot.contextIndex = 0
                snapshot.history.append(current)
                let next = snapshot.context[0]
                snapshot.currentTrackID = next
                return next
            }
            return nil
        }
        snapshot.history.append(current)
        snapshot.contextIndex = index + 1
        let next = snapshot.context[index + 1]
        snapshot.currentTrackID = next
        return next
    }

    static func previous(snapshot: inout QueueSnapshot) -> UUID? {
        guard !snapshot.history.isEmpty else { return nil }
        let previous = snapshot.history.removeLast()
        if let current = snapshot.currentTrackID {
            snapshot.upNext.insert(current, at: 0)
        }
        snapshot.currentTrackID = previous
        snapshot.position = 0
        return previous
    }
}
