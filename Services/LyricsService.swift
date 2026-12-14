import Foundation
import SwiftUI
import Combine

struct LRCLIBResult: Identifiable, Equatable, Sendable {
    let id: Int?
    let trackName: String
    let artistName: String
    let albumName: String
    let duration: Double
    let syncedLyrics: String?
    let plainLyrics: String?
    let instrumental: Bool

    var bestText: String? {
        if let syncedLyrics, !syncedLyrics.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            return syncedLyrics
        }
        if let plainLyrics, !plainLyrics.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            return plainLyrics
        }
        return nil
    }
}

@MainActor
final class LyricsService: ObservableObject {
    @Published private(set) var document: LyricsDocument?
    @Published private(set) var sourceLabel: String = ""
    @Published private(set) var isLoading = false
    @Published var errorMessage: String?
    @Published private(set) var searchResults: [LRCLIBResult] = []
    @Published private(set) var loadedTrackID: UUID?

    private let cacheDirectory: URL
    private let session: URLSession

    init() {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("Horizon", isDirectory: true)
            .appendingPathComponent("Lyrics", isDirectory: true)
        try? FileManager.default.createDirectory(at: base, withIntermediateDirectories: true)
        cacheDirectory = base
        let configuration = URLSessionConfiguration.default
        configuration.timeoutIntervalForRequest = 12
        configuration.timeoutIntervalForResource = 18
        session = URLSession(configuration: configuration)
    }

    func reset() {
        document = nil
        sourceLabel = ""
        errorMessage = nil
        searchResults = []
        loadedTrackID = nil
        isLoading = false
    }

    func load(
        track: PlayableTrack,
        customLyrics: String?,
        embeddedLyrics: String?,
        sidecarLyrics: String?,
        offset: TimeInterval,
        allowOnline: Bool
    ) async {
        loadedTrackID = track.id
        errorMessage = nil
        searchResults = []

        if let custom = nonEmpty(customLyrics) {
            document = LRCParser.parse(custom)
            sourceLabel = "Manual"
            return
        }
        if let embedded = nonEmpty(embeddedLyrics) {
            document = LRCParser.parse(embedded)
            sourceLabel = "Embedded"
            return
        }
        if let sidecar = nonEmpty(sidecarLyrics) {
            document = LRCParser.parse(sidecar)
            sourceLabel = "Sidecar .lrc"
            return
        }
        if let cached = readCache(trackID: track.id) {
            document = LRCParser.parse(cached)
            sourceLabel = "Cached"
            return
        }

        document = nil
        sourceLabel = ""
        guard allowOnline else { return }
        await searchOnline(track: track, title: track.title, artist: track.artist, album: track.album, duration: track.duration, chooseFirst: true)
    }

    func searchOnline(
        track: PlayableTrack,
        title: String,
        artist: String,
        album: String,
        duration: Double,
        chooseFirst: Bool = false
    ) async {
        isLoading = true
        errorMessage = nil
        defer { isLoading = false }

        do {
            var results: [LRCLIBResult] = []
            if let exact = try await fetchExact(title: title, artist: artist, album: album, duration: duration) {
                results.append(exact)
            }
            let search = try await search(title: title, artist: artist, album: album)
            for item in search where !results.contains(where: { $0.id == item.id }) {
                results.append(item)
            }
            searchResults = results
            guard let best = results.first(where: { $0.bestText != nil }) else {
                errorMessage = "No lyrics found on LRCLIB."
                return
            }
            if chooseFirst || results.count == 1 {
                apply(result: best, trackID: track.id)
            }
        } catch {
            errorMessage = "Lyrics lookup failed: \(error.localizedDescription)"
        }
    }

    func apply(result: LRCLIBResult, trackID: UUID) {
        guard let text = result.bestText else { return }
        document = LRCParser.parse(text)
        sourceLabel = "LRCLIB"
        writeCache(text: text, trackID: trackID)
        errorMessage = nil
    }

    func loadCachedIfAvailable(trackID: UUID) -> Bool {
        guard let cached = readCache(trackID: trackID) else { return false }
        document = LRCParser.parse(cached)
        sourceLabel = "Cached"
        loadedTrackID = trackID
        return true
    }

    func removeCachedLyrics(trackID: UUID) {
        let url = cacheURL(trackID)
        try? FileManager.default.removeItem(at: url)
        if loadedTrackID == trackID && sourceLabel == "Cached" {
            document = nil
            sourceLabel = ""
        }
    }

    func clearAllCache() {
        try? FileManager.default.removeItem(at: cacheDirectory)
        try? FileManager.default.createDirectory(at: cacheDirectory, withIntermediateDirectories: true)
    }

    func cacheSizeBytes() -> Int64 {
        ArtworkCache.directorySize(cacheDirectory)
    }

    private func fetchExact(title: String, artist: String, album: String, duration: Double) async throws -> LRCLIBResult? {
        var components = URLComponents(string: "https://lrclib.net/api/get")
        var items = [
            URLQueryItem(name: "track_name", value: title),
            URLQueryItem(name: "artist_name", value: artist)
        ]
        if !album.isEmpty { items.append(URLQueryItem(name: "album_name", value: album)) }
        if duration > 0 { items.append(URLQueryItem(name: "duration", value: String(Int(duration.rounded())))) }
        components?.queryItems = items
        guard let url = components?.url else { return nil }

        let request = makeRequest(url: url)
        let (data, response) = try await session.data(for: request)
        guard let http = response as? HTTPURLResponse else { return nil }
        guard http.statusCode == 200 else { return nil }
        return try JSONDecoder().decode(LRCLIBResult.self, from: data)
    }

    private func search(title: String, artist: String, album: String) async throws -> [LRCLIBResult] {
        var components = URLComponents(string: "https://lrclib.net/api/search")
        var items: [URLQueryItem] = []
        if !title.isEmpty { items.append(URLQueryItem(name: "track_name", value: title)) }
        if !artist.isEmpty { items.append(URLQueryItem(name: "artist_name", value: artist)) }
        if !album.isEmpty { items.append(URLQueryItem(name: "album_name", value: album)) }
        if items.isEmpty { items.append(URLQueryItem(name: "q", value: title)) }
        components?.queryItems = items
        guard let url = components?.url else { return [] }

        let (data, response) = try await session.data(for: makeRequest(url: url))
        guard let http = response as? HTTPURLResponse, (200..<300).contains(http.statusCode) else { return [] }
        return try JSONDecoder().decode([LRCLIBResult].self, from: data)
    }

    private func makeRequest(url: URL) -> URLRequest {
        var request = URLRequest(url: url)
        request.httpMethod = "GET"
        request.setValue("Horizon/0.1.0 (https://github.com/zatahta/horizon)", forHTTPHeaderField: "User-Agent")
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        return request
    }

    private func cacheURL(_ trackID: UUID) -> URL {
        cacheDirectory.appendingPathComponent("\(trackID.uuidString).lrc")
    }

    private func readCache(trackID: UUID) -> String? {
        let url = cacheURL(trackID)
        guard let data = try? Data(contentsOf: url), let text = String(data: data, encoding: .utf8) else { return nil }
        return nonEmpty(text)
    }

    private func writeCache(text: String, trackID: UUID) {
        try? text.data(using: .utf8)?.write(to: cacheURL(trackID), options: .atomic)
    }

    private func nonEmpty(_ value: String?) -> String? {
        guard let value else { return nil }
        let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? nil : trimmed
    }
}

extension LRCLIBResult: Decodable {
    enum CodingKeys: String, CodingKey {
        case id, trackName, artistName, albumName, duration, syncedLyrics, plainLyrics, instrumental
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        id = try container.decodeIfPresent(Int.self, forKey: .id)
        trackName = try container.decodeIfPresent(String.self, forKey: .trackName) ?? ""
        artistName = try container.decodeIfPresent(String.self, forKey: .artistName) ?? ""
        albumName = try container.decodeIfPresent(String.self, forKey: .albumName) ?? ""
        duration = try container.decodeIfPresent(Double.self, forKey: .duration) ?? 0
        syncedLyrics = try container.decodeIfPresent(String.self, forKey: .syncedLyrics)
        plainLyrics = try container.decodeIfPresent(String.self, forKey: .plainLyrics)
        instrumental = try container.decodeIfPresent(Bool.self, forKey: .instrumental) ?? false
    }
}
