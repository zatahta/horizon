import AVFAudio
import Combine
import Foundation
import SFBAudioEngine
import SwiftData

enum ImportMode: String, CaseIterable, Identifiable, Sendable {
    case copy
    case link

    var id: String { rawValue }

    var title: String {
        switch self {
        case .copy: return "Copy into Horizon"
        case .link: return "Link in Place"
        }
    }

    var detail: String {
        switch self {
        case .copy: return "Files are copied into the app's private library."
        case .link: return "Files stay where they are and are accessed with bookmarks."
        }
    }
}

struct ImportProgress: Equatable, Sendable {
    var isImporting = false
    var total = 0
    var completed = 0
    var currentName = ""
    var errors: [String] = []

    var fraction: Double {
        guard total > 0 else { return 0 }
        return min(1, Double(completed) / Double(total))
    }
}

struct ImportSummary: Equatable, Sendable {
    var imported = 0
    var skipped = 0
    var failed = 0
    var errors: [String] = []
}

struct ImportError: Error, Sendable {
    let message: String
}

struct TrackDraft: Sendable {
    let id: UUID
    let title: String
    let artist: String
    let album: String
    let albumArtist: String
    let composer: String
    let genre: String
    let grouping: String
    let year: Int?
    let trackNumber: Int?
    let trackTotal: Int?
    let discNumber: Int?
    let discTotal: Int?
    let duration: Double
    let sampleRate: Double
    let bitDepth: Int?
    let bitrateKbps: Int?
    let channels: Int?
    let codec: String
    let relativePath: String?
    let bookmarkData: Data?
    let originalFilename: String
    let folderPath: String
    let isLinked: Bool
    let fileSize: Int64
    let modifiedAt: Date?
    let artworkKey: String?
    let embeddedLyrics: String?
    let sidecarLyrics: String?
    let replayGainTrackGain: Double?
    let replayGainTrackPeak: Double?
}

@ModelActor
actor LibraryImportActor {
    func insert(_ drafts: [TrackDraft]) throws {
        for draft in drafts {
            let track = Track(
                id: draft.id,
                title: draft.title,
                artist: draft.artist,
                album: draft.album,
                albumArtist: draft.albumArtist,
                composer: draft.composer,
                genre: draft.genre,
                grouping: draft.grouping,
                year: draft.year,
                trackNumber: draft.trackNumber,
                trackTotal: draft.trackTotal,
                discNumber: draft.discNumber,
                discTotal: draft.discTotal,
                duration: draft.duration,
                sampleRate: draft.sampleRate,
                bitDepth: draft.bitDepth,
                bitrateKbps: draft.bitrateKbps,
                channels: draft.channels,
                codec: draft.codec,
                relativePath: draft.relativePath,
                bookmarkData: draft.bookmarkData,
                originalFilename: draft.originalFilename,
                folderPath: draft.folderPath,
                isLinked: draft.isLinked,
                fileSize: draft.fileSize,
                modifiedAt: draft.modifiedAt,
                artworkKey: draft.artworkKey,
                embeddedLyrics: draft.embeddedLyrics,
                sidecarLyrics: draft.sidecarLyrics,
                replayGainTrackGain: draft.replayGainTrackGain,
                replayGainTrackPeak: draft.replayGainTrackPeak
            )
            modelContext.insert(track)
        }
        try modelContext.save()
    }
}

struct StorageBreakdown: Equatable, Sendable {
    var mediaBytes: Int64 = 0
    var artworkBytes: Int64 = 0
    var waveformBytes: Int64 = 0
    var backupBytes: Int64 = 0

    var totalBytes: Int64 { mediaBytes + artworkBytes + waveformBytes + backupBytes }
}

@MainActor
final class LibraryService: ObservableObject {
    let container: ModelContainer
    let context: ModelContext
    let diagnostics: DiagnosticsLog
    let appSupport: URL
    let mediaDirectory: URL
    let backupsDirectory: URL

    @Published var importProgress = ImportProgress()
    @Published var importSummary: ImportSummary?
    @Published var isWorking = false
    @Published var lastScanMessage: String?

    private var cancelRequested = false
    private var didInitialRescan = false

    init(container: ModelContainer, diagnostics: DiagnosticsLog) {
        self.container = container
        self.context = container.mainContext
        self.diagnostics = diagnostics

        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("Horizon", isDirectory: true)
        let media = base.appendingPathComponent("Media", isDirectory: true)
        let backups = base.appendingPathComponent("Backups", isDirectory: true)
        for url in [base, media, backups] {
            try? FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        }
        appSupport = base
        mediaDirectory = media
        backupsDirectory = backups
    }

    // MARK: - Lookups

    func allTracks() -> [Track] {
        (try? context.fetch(FetchDescriptor<Track>())) ?? []
    }

    func allPlaylists() -> [Playlist] {
        (try? context.fetch(FetchDescriptor<Playlist>())) ?? []
    }

    func fetchTrack(id: UUID) -> Track? {
        allTracks().first { $0.id == id }
    }

    func resolveURL(for track: Track) -> URL? {
        if let relativePath = track.relativePath {
            let url = appSupport.appendingPathComponent(relativePath)
            if FileManager.default.fileExists(atPath: url.path) {
                return url
            }
        }
        if let bookmark = track.bookmarkData {
            var stale = false
            if let url = try? URL(resolvingBookmarkData: bookmark, options: [.withoutUI], relativeTo: nil, bookmarkDataIsStale: &stale) {
                let scoped = url.startAccessingSecurityScopedResource()
                let exists = FileManager.default.fileExists(atPath: url.path)
                if scoped { url.stopAccessingSecurityScopedResource() }
                if exists { return url }
            }
        }
        return nil
    }

    func playableTrack(id: UUID) -> PlayableTrack? {
        guard let track = fetchTrack(id: id) else { return nil }
        return playableTrack(for: track)
    }

    func playableTrack(for track: Track) -> PlayableTrack? {
        guard let url = resolveURL(for: track) else {
            if track.isAvailable {
                track.isAvailable = false
                try? context.save()
            }
            return nil
        }
        let needsScope: Bool
        if let relativePath = track.relativePath,
           FileManager.default.fileExists(atPath: appSupport.appendingPathComponent(relativePath).path) {
            needsScope = false
        } else {
            needsScope = track.bookmarkData != nil
        }
        return PlayableTrack(
            id: track.id,
            url: url,
            needsSecurityScope: needsScope,
            title: track.title,
            artist: track.artist,
            album: track.album,
            albumArtist: track.albumArtist,
            genre: track.genre,
            duration: track.duration,
            sampleRate: track.sampleRate,
            bitDepth: track.bitDepth,
            bitrateKbps: track.bitrateKbps,
            channels: track.channels,
            codec: track.codec,
            artworkKey: track.artworkKey,
            embeddedLyrics: track.embeddedLyrics,
            replayGainTrackGain: track.replayGainTrackGain,
            replayGainTrackPeak: track.replayGainTrackPeak,
            filename: track.originalFilename,
            playCount: track.playCount,
            rating: track.rating
        )
    }

    // MARK: - Import

    func importFolder(at url: URL, mode: ImportMode) async {
        await performImport(pickedURLs: [url], mode: mode, rootFolder: url, avoidDuplicates: true)
    }

    func importFiles(_ urls: [URL], mode: ImportMode) async {
        await performImport(pickedURLs: urls, mode: mode, rootFolder: nil, avoidDuplicates: true)
    }

    func cancelImport() {
        cancelRequested = true
    }

    private func performImport(
        pickedURLs: [URL],
        mode: ImportMode,
        rootFolder: URL?,
        avoidDuplicates: Bool
    ) async {
        guard !importProgress.isImporting else { return }
        cancelRequested = false
        importSummary = nil
        importProgress = ImportProgress(isImporting: true, total: 0, completed: 0, currentName: "", errors: [])
        defer {
            importProgress.isImporting = false
            importProgress.currentName = ""
            cancelRequested = false
        }

        var scopedRoots: [URL] = []
        for url in pickedURLs where url.startAccessingSecurityScopedResource() {
            scopedRoots.append(url)
        }
        defer { for url in scopedRoots { url.stopAccessingSecurityScopedResource() } }

        var files: [URL] = []
        var preErrors: [String] = []
        for picked in pickedURLs {
            var isDirectory: ObjCBool = false
            guard FileManager.default.fileExists(atPath: picked.path, isDirectory: &isDirectory) else {
                preErrors.append("\(picked.lastPathComponent): file could not be reached")
                continue
            }
            if isDirectory.boolValue {
                files.append(contentsOf: collectAudioFiles(in: picked))
            } else {
                files.append(picked)
            }
        }

        let uniqueFiles = files.reduce(into: [URL]()) { result, url in
            if !result.contains(where: { $0.standardizedFileURL.path == url.standardizedFileURL.path }) {
                result.append(url)
            }
        }
        importProgress.total = uniqueFiles.count
        importProgress.errors = preErrors
        guard !uniqueFiles.isEmpty else {
            var summary = ImportSummary()
            summary.errors = preErrors.isEmpty ? ["No supported audio files were found."] : preErrors
            summary.failed = summary.errors.count
            importSummary = summary
            diagnostics.log("Import found no supported files", level: .warning)
            return
        }

        let existing = allTracks()
        var existingSignatures = Set(existing.map { "\($0.originalFilename.lowercased())|\($0.fileSize)" })
        let writer = LibraryImportActor(modelContainer: container)
        var draftsBatch: [TrackDraft] = []
        var summary = ImportSummary()
        summary.errors = preErrors

        for (index, fileURL) in uniqueFiles.enumerated() {
            if cancelRequested {
                summary.errors.append("Import cancelled.")
                break
            }
            importProgress.currentName = fileURL.lastPathComponent
            let folderPath = relativeFolder(for: fileURL, rootFolder: rootFolder)
            let mediaDir = mediaDirectory
            let appDir = appSupport
            let result: Result<TrackDraft, ImportError> = await Task.detached(priority: .userInitiated) { () -> Result<TrackDraft, ImportError> in
                do {
                    let draft = try Self.processFile(
                        sourceURL: fileURL,
                        appSupport: appDir,
                        mediaDirectory: mediaDir,
                        mode: mode,
                        folderPath: folderPath
                    )
                    return .success(draft)
                } catch let error as ImportError {
                    return .failure(error)
                } catch {
                    return .failure(ImportError(message: error.localizedDescription))
                }
            }.value

            switch result {
            case .success(let draft):
                let signature = "\(draft.originalFilename.lowercased())|\(draft.fileSize)"
                if avoidDuplicates && existingSignatures.contains(signature) {
                    summary.skipped += 1
                } else {
                    draftsBatch.append(draft)
                    existingSignatures.insert(signature)
                    summary.imported += 1
                    if draftsBatch.count >= 8 {
                        do {
                            try await writer.insert(draftsBatch)
                            draftsBatch.removeAll()
                        } catch {
                            summary.failed += draftsBatch.count
                            summary.imported -= draftsBatch.count
                            summary.errors.append("Library save failed: \(error.localizedDescription)")
                            draftsBatch.removeAll()
                        }
                    }
                }
            case .failure(let error):
                summary.failed += 1
                summary.errors.append("\(fileURL.lastPathComponent): \(error.message)")
                diagnostics.log("Import failed for \(fileURL.lastPathComponent): \(error.message)", level: .error)
            }
            importProgress.completed = index + 1
            importProgress.errors = summary.errors
        }

        if !draftsBatch.isEmpty {
            do {
                try await writer.insert(draftsBatch)
            } catch {
                summary.failed += draftsBatch.count
                summary.imported -= draftsBatch.count
                summary.errors.append("Library save failed: \(error.localizedDescription)")
            }
        }

        importSummary = summary
        importProgress.errors = summary.errors
        diagnostics.log("Import finished: \(summary.imported) imported, \(summary.skipped) skipped, \(summary.failed) failed")
    }

    private func collectAudioFiles(in folder: URL) -> [URL] {
        guard let enumerator = FileManager.default.enumerator(
            at: folder,
            includingPropertiesForKeys: [.isRegularFileKey],
            options: [.skipsHiddenFiles, .skipsPackageDescendants]
        ) else { return [] }
        var files: [URL] = []
        for case let url as URL in enumerator {
            let name = url.lastPathComponent
            if name.hasPrefix("._") || url.pathComponents.contains("__MACOSX") { continue }
            let ext = url.pathExtension.lowercased()
            if ext == "iso" { continue }
            if MetadataExtractor.isSupportedExtension(ext) {
                files.append(url)
            }
        }
        return files
    }

    private func relativeFolder(for fileURL: URL, rootFolder: URL?) -> String {
        let parent = fileURL.deletingLastPathComponent().standardizedFileURL
        if let rootFolder {
            let root = rootFolder.standardizedFileURL
            let rootPath = root.path
            let parentPath = parent.path
            if parentPath == rootPath {
                return root.lastPathComponent
            }
            if parentPath.hasPrefix(rootPath) {
                let relative = String(parentPath.dropFirst(rootPath.count))
                    .trimmingCharacters(in: CharacterSet(charactersIn: "/"))
                if !relative.isEmpty { return relative }
            }
        }
        return parent.lastPathComponent
    }

    private nonisolated static func regularFiles(under folder: URL) -> [URL] {
        guard let enumerator = FileManager.default.enumerator(
            at: folder,
            includingPropertiesForKeys: [.isRegularFileKey],
            options: [.skipsHiddenFiles, .skipsPackageDescendants]
        ) else { return [] }
        var files: [URL] = []
        for case let url as URL in enumerator {
            files.append(url)
        }
        return files
    }

    private nonisolated static func processFile(
        sourceURL: URL,
        appSupport: URL,
        mediaDirectory: URL,
        mode: ImportMode,
        folderPath: String
    ) throws -> TrackDraft {
        let ext = sourceURL.pathExtension.lowercased()
        if ext == "iso" {
            throw ImportError(message: "SACD .iso images are not supported. Extract tracks to DSF/DFF first.")
        }
        guard MetadataExtractor.isSupportedExtension(ext) else {
            throw ImportError(message: "Unsupported file type .\(ext)")
        }

        let values = try? sourceURL.resourceValues(forKeys: [.fileSizeKey, .contentModificationDateKey])
        let fileSize = Int64(values?.fileSize ?? 0)
        let modifiedAt = values?.contentModificationDate

        let metadata = MetadataExtractor.extract(from: sourceURL)
        let parentDirectory = sourceURL.deletingLastPathComponent()

        // Sidecar artwork
        var sidecarArtworkData: Data?
        if metadata.artworkData == nil,
           let siblings = try? FileManager.default.contentsOfDirectory(at: parentDirectory, includingPropertiesForKeys: nil, options: [.skipsHiddenFiles]) {
            let names = ["cover.jpg", "cover.jpeg", "folder.jpg", "folder.jpeg", "front.png", "front.jpg"]
            for candidateName in names {
                if let found = siblings.first(where: { $0.lastPathComponent.lowercased() == candidateName }) {
                    sidecarArtworkData = try? Data(contentsOf: found)
                    break
                }
            }
        }

        // Sidecar lyrics
        var sidecarLyrics: String?
        let lrcURL = parentDirectory.appendingPathComponent(sourceURL.deletingPathExtension().lastPathComponent + ".lrc")
        if let data = try? Data(contentsOf: lrcURL) {
            sidecarLyrics = String(data: data, encoding: .utf8) ?? String(data: data, encoding: .utf16)
        }
        let lyricsText = sidecarLyrics?.trimmingCharacters(in: .whitespacesAndNewlines)
        if lyricsText?.isEmpty == true { sidecarLyrics = nil }

        let artworkKey: String?
        if let artworkData = metadata.artworkData ?? sidecarArtworkData {
            artworkKey = ArtworkCache.shared.store(data: artworkData)
        } else {
            artworkKey = nil
        }

        let id = UUID()
        var relativePath: String?
        var bookmarkData: Data?

        let sourcePlayable = (try? AVAudioFile(forReading: sourceURL)) != nil
        if sourcePlayable {
            if mode == .copy {
                let destination = mediaDirectory.appendingPathComponent("\(id.uuidString).\(ext)")
                try FileManager.default.copyItem(at: sourceURL, to: destination)
                relativePath = "Media/\(destination.lastPathComponent)"
            } else {
                bookmarkData = try? sourceURL.bookmarkData(options: [], includingResourceValuesForKeys: nil, relativeTo: nil)
                if bookmarkData == nil {
                    throw ImportError(message: "Could not create a security-scoped bookmark for this file.")
                }
            }
        } else {
            let destination = mediaDirectory.appendingPathComponent("\(id.uuidString).flac")
            if FileManager.default.fileExists(atPath: destination.path) {
                try? FileManager.default.removeItem(at: destination)
            }
            do {
                try AudioConverter.convert(sourceURL, to: destination)
            } catch {
                throw ImportError(message: "This format could not be decoded (\(error.localizedDescription)).")
            }
            guard FileManager.default.fileExists(atPath: destination.path),
                  (try? AVAudioFile(forReading: destination)) != nil else {
                try? FileManager.default.removeItem(at: destination)
                throw ImportError(message: "Decoded audio could not be opened for playback.")
            }
            relativePath = "Media/\(destination.lastPathComponent)"
            if mode == .link {
                bookmarkData = try? sourceURL.bookmarkData(options: [], includingResourceValuesForKeys: nil, relativeTo: nil)
            }
        }

        let baseName = sourceURL.deletingPathExtension().lastPathComponent
        let title = metadata.title ?? baseName
        let artist = metadata.artist ?? "Unknown Artist"
        let album = metadata.album ?? "Unknown Album"
        let albumArtist = metadata.albumArtist ?? artist
        let genre = metadata.genre ?? "Unknown Genre"

        return TrackDraft(
            id: id,
            title: title,
            artist: artist,
            album: album,
            albumArtist: albumArtist,
            composer: metadata.composer ?? "",
            genre: genre,
            grouping: metadata.grouping ?? "",
            year: metadata.year,
            trackNumber: metadata.trackNumber,
            trackTotal: metadata.trackTotal,
            discNumber: metadata.discNumber,
            discTotal: metadata.discTotal,
            duration: metadata.duration,
            sampleRate: metadata.sampleRate,
            bitDepth: metadata.bitDepth,
            bitrateKbps: metadata.bitrateKbps,
            channels: metadata.channels,
            codec: metadata.codec,
            relativePath: relativePath,
            bookmarkData: bookmarkData,
            originalFilename: sourceURL.lastPathComponent,
            folderPath: folderPath,
            isLinked: mode == .link,
            fileSize: fileSize,
            modifiedAt: modifiedAt,
            artworkKey: artworkKey,
            embeddedLyrics: metadata.lyrics,
            sidecarLyrics: sidecarLyrics,
            replayGainTrackGain: metadata.replayGainTrackGain,
            replayGainTrackPeak: metadata.replayGainTrackPeak
        )
    }

    // MARK: - Mutations

    func toggleFavorite(_ track: Track) {
        track.isFavorite.toggle()
        try? context.save()
    }

    func setRating(_ rating: Int, for track: Track) {
        track.rating = min(max(rating, 0), 5)
        try? context.save()
    }

    func toggleHidden(_ track: Track) {
        track.isHidden.toggle()
        try? context.save()
    }

    func deleteTrack(_ track: Track) {
        if let relativePath = track.relativePath {
            let url = appSupport.appendingPathComponent(relativePath)
            try? FileManager.default.removeItem(at: url)
        }
        context.delete(track)
        try? context.save()
    }

    func updateMetadata(
        track: Track,
        title: String,
        artist: String,
        album: String,
        albumArtist: String,
        composer: String,
        genre: String,
        grouping: String,
        year: Int?,
        trackNumber: Int?,
        discNumber: Int?,
        rating: Int
    ) {
        track.title = title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? track.title : title
        track.artist = artist
        track.album = album
        track.albumArtist = albumArtist
        track.composer = composer
        track.genre = genre
        track.grouping = grouping
        track.year = year
        track.trackNumber = trackNumber
        track.discNumber = discNumber
        track.rating = min(max(rating, 0), 5)
        try? context.save()
    }

    func recordPlay(trackID: UUID, secondsPlayed: Double, completed: Bool, skipped: Bool) {
        guard let track = fetchTrack(id: trackID) else { return }
        let threshold = min(max(30, track.duration * 0.5), max(30, track.duration))
        let playedEnough = completed || secondsPlayed >= threshold
        if playedEnough && !skipped {
            track.playCount += 1
            track.lastPlayedAt = Date()
        }
        if skipped {
            track.skipCount += 1
        }
        let event = PlayEvent(
            trackID: track.id,
            title: track.title,
            artist: track.artist,
            album: track.album,
            secondsPlayed: secondsPlayed,
            completed: completed,
            skipped: skipped
        )
        context.insert(event)
        try? context.save()
    }

    // MARK: - Availability and maintenance

    func rescanAvailability() {
        let tracks = allTracks()
        var changed = false
        for track in tracks {
            let available = resolveURL(for: track) != nil
            if track.isAvailable != available {
                track.isAvailable = available
                changed = true
            }
        }
        if changed {
            try? context.save()
        }
        didInitialRescan = true
    }

    func rescanIfNeeded() {
        guard !didInitialRescan else { return }
        rescanAvailability()
    }

    func relinkFolder(at folderURL: URL) async -> Int {
        isWorking = true
        defer { isWorking = false }
        let scoped = folderURL.startAccessingSecurityScopedResource()
        defer { if scoped { folderURL.stopAccessingSecurityScopedResource() } }

        let files = Self.regularFiles(under: folderURL)
        var byName: [String: URL] = [:]
        for url in files {
            if url.lastPathComponent.hasPrefix("._") { continue }
            byName[url.lastPathComponent.lowercased()] = url
        }

        var updated = 0
        for track in allTracks() where track.isLinked {
            guard resolveURL(for: track) == nil else { continue }
            guard let match = byName[track.originalFilename.lowercased()] else { continue }
            if let data = try? match.bookmarkData(options: [], includingResourceValuesForKeys: nil, relativeTo: nil) {
                track.bookmarkData = data
                track.isAvailable = true
                updated += 1
            }
        }
        if updated > 0 {
            try? context.save()
        }
        lastScanMessage = updated > 0 ? "Relinked \(updated) track(s)." : "No offline tracks could be relinked from that folder."
        diagnostics.log(lastScanMessage ?? "Relink finished")
        return updated
    }

    func purgeUnavailableTracks() -> Int {
        let missing = allTracks().filter { resolveURL(for: $0) == nil }
        for track in missing {
            context.delete(track)
        }
        if !missing.isEmpty {
            try? context.save()
        }
        lastScanMessage = missing.isEmpty ? "No missing tracks found." : "Removed \(missing.count) missing track record(s)."
        return missing.count
    }

    func findCorruptTrackIDs() async -> [UUID] {
        let tracks = allTracks()
        var urls: [(UUID, URL)] = []
        for track in tracks {
            if let url = resolveURL(for: track) {
                urls.append((track.id, url))
            }
        }
        let corrupt = await Task.detached(priority: .utility) { () -> [UUID] in
            var ids: [UUID] = []
            for (id, url) in urls {
                let scoped = url.startAccessingSecurityScopedResource()
                defer { if scoped { url.stopAccessingSecurityScopedResource() } }
                if (try? AVAudioFile(forReading: url)) == nil {
                    ids.append(id)
                }
            }
            return ids
        }.value
        lastScanMessage = corrupt.isEmpty ? "No corrupt files detected." : "\(corrupt.count) file(s) could not be decoded."
        return corrupt
    }

    func storageBreakdown() -> StorageBreakdown {
        StorageBreakdown(
            mediaBytes: ArtworkCache.directorySize(mediaDirectory),
            artworkBytes: ArtworkCache.shared.sizeBytes(),
            waveformBytes: ArtworkCache.directorySize(FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask)[0].appendingPathComponent("Waveforms")),
            backupBytes: ArtworkCache.directorySize(backupsDirectory)
        )
    }

    func clearArtworkAndWaveformCaches() async {
        ArtworkCache.shared.clear()
        await WaveformStore.shared.clear()
        lastScanMessage = "Artwork and waveform caches cleared."
    }
}
