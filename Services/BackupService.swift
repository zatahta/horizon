import Foundation
import SwiftData

struct BackupRestoreReport: Equatable, Sendable {
    var matchedTracks = 0
    var unmatchedTracks = 0
    var restoredPlaylists = 0
    var restoredSmartPlaylists = 0
    var restoredBookmarks = 0
    var restoredLoops = 0
    var restoredEQPresets = 0

    var summary: String {
        "Matched \(matchedTracks) track(s), \(unmatchedTracks) unmatched · \(restoredPlaylists) playlist(s), \(restoredBookmarks) bookmark(s), \(restoredLoops) loop(s), \(restoredEQPresets) EQ preset(s)."
    }
}

@MainActor
enum BackupService {
    private static let encoder: JSONEncoder = {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        encoder.dateEncodingStrategy = .iso8601
        return encoder
    }()

    private static let decoder: JSONDecoder = {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return decoder
    }()

    static func makeArchive(library: LibraryService, settings: SettingsStore) -> BackupArchive {
        let context = library.context
        let tracks = (try? context.fetch(FetchDescriptor<Track>())) ?? []
        let playlists = (try? context.fetch(FetchDescriptor<Playlist>())) ?? []
        let smart = (try? context.fetch(FetchDescriptor<SmartPlaylist>())) ?? []
        let bookmarks = (try? context.fetch(FetchDescriptor<SavedBookmark>())) ?? []
        let loops = (try? context.fetch(FetchDescriptor<SavedLoop>())) ?? []

        let trackByID = Dictionary(uniqueKeysWithValues: tracks.map { ($0.id, $0) })

        let archivePlaylists = playlists.map { playlist in
            BackupPlaylist(
                name: playlist.name,
                notes: playlist.notes,
                pinned: playlist.pinned,
                tracks: playlist.trackIDs.compactMap { trackByID[$0]?.backupState() }
            )
        }

        let archiveSmart = smart.map { item in
            BackupSmartPlaylist(name: item.name, rulesJSON: item.rulesJSON, limit: item.limit)
        }

        let archiveBookmarks = bookmarks.compactMap { bookmark -> BackupBookmark? in
            guard let track = trackByID[bookmark.trackID] else { return nil }
            return BackupBookmark(track: track.backupState(), name: bookmark.name, time: bookmark.time, createdAt: bookmark.createdAt)
        }

        let archiveLoops = loops.compactMap { loop -> BackupLoop? in
            guard let track = trackByID[loop.trackID] else { return nil }
            return BackupLoop(track: track.backupState(), name: loop.name, startTime: loop.startTime, endTime: loop.endTime)
        }

        return BackupArchive(
            settings: settings.exportableSettings(),
            tracks: tracks.map { $0.backupState() },
            playlists: archivePlaylists,
            smartPlaylists: archiveSmart,
            bookmarks: archiveBookmarks,
            loops: archiveLoops,
            eqPresets: settings.customEQPresets
        )
    }

    static func encode(_ archive: BackupArchive) throws -> Data {
        try encoder.encode(archive)
    }

    static func decode(_ data: Data) throws -> BackupArchive {
        try decoder.decode(BackupArchive.self, from: data)
    }

    static func exportArchive(library: LibraryService, settings: SettingsStore) throws -> URL {
        let archive = makeArchive(library: library, settings: settings)
        let data = try encode(archive)
        let documents = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
        try FileManager.default.createDirectory(at: documents, withIntermediateDirectories: true)
        let formatter = DateFormatter()
        formatter.dateFormat = "yyyyMMdd-HHmmss"
        let url = documents.appendingPathComponent("HorizonBackup-\(formatter.string(from: Date())).json")
        try data.write(to: url, options: .atomic)
        settings.markBackupCompleted()
        library.diagnostics.log("Backup exported to \(url.lastPathComponent)")
        return url
    }

    static func automaticSnapshot(library: LibraryService, settings: SettingsStore) {
        do {
            let archive = makeArchive(library: library, settings: settings)
            let data = try encode(archive)
            let directory = library.backupsDirectory
            let formatter = DateFormatter()
            formatter.dateFormat = "yyyyMMdd-HHmmss"
            let url = directory.appendingPathComponent("auto-\(formatter.string(from: Date())).json")
            if !FileManager.default.fileExists(atPath: url.path) {
                try data.write(to: url, options: .atomic)
            }
            let existing = (try? FileManager.default.contentsOfDirectory(at: directory, includingPropertiesForKeys: [.creationDateKey]))
                ?? []
            let autos = existing
                .filter { $0.lastPathComponent.hasPrefix("auto-") }
                .sorted { ($0.lastPathComponent) > ($1.lastPathComponent) }
            if autos.count > 3 {
                for old in autos.dropFirst(3) {
                    try? FileManager.default.removeItem(at: old)
                }
            }
            library.diagnostics.log("Automatic local backup snapshot saved")
        } catch {
            library.diagnostics.log("Automatic backup failed: \(error.localizedDescription)", level: .warning)
        }
    }

    static func restore(from url: URL, library: LibraryService, settings: SettingsStore) throws -> BackupRestoreReport {
        let scoped = url.startAccessingSecurityScopedResource()
        defer { if scoped { url.stopAccessingSecurityScopedResource() } }
        let data = try Data(contentsOf: url)
        let archive = try decode(data)
        let report = try restore(archive: archive, library: library, settings: settings)
        settings.markBackupCompleted()
        library.diagnostics.log("Backup restored from \(url.lastPathComponent): \(report.summary)")
        return report
    }

    static func restore(archive: BackupArchive, library: LibraryService, settings: SettingsStore) throws -> BackupRestoreReport {
        let context = library.context
        let tracks = (try? context.fetch(FetchDescriptor<Track>())) ?? []
        let candidates = tracks.map {
            BackupMatchCandidate(
                id: $0.id,
                filename: $0.originalFilename,
                title: $0.title,
                artist: $0.artist,
                album: $0.album,
                duration: $0.duration
            )
        }
        let trackByID = Dictionary(uniqueKeysWithValues: tracks.map { ($0.id, $0) })
        var report = BackupRestoreReport()

        var matchCache: [String: UUID] = [:]
        func matchTrack(for state: BackupTrackState) -> Track? {
            let key = "\(state.filename.lowercased())|\(Int(state.duration.rounded()))|\(state.title.lowercased())|\(state.artist.lowercased())"
            if let cachedID = matchCache[key], let track = trackByID[cachedID] {
                return track
            }
            if let matchedID = BackupMatcher.match(references: [state], candidates: candidates)[0],
               let track = trackByID[matchedID] {
                matchCache[key] = matchedID
                return track
            }
            return nil
        }

        for state in archive.tracks {
            if let track = matchTrack(for: state) {
                track.applyBackup(state)
                report.matchedTracks += 1
            } else {
                report.unmatchedTracks += 1
            }
        }

        let existingPlaylists = (try? context.fetch(FetchDescriptor<Playlist>())) ?? []
        for backupPlaylist in archive.playlists {
            let matchedIDs = backupPlaylist.tracks.compactMap { matchTrack(for: $0)?.id }
            if let existing = existingPlaylists.first(where: { $0.name.caseInsensitiveCompare(backupPlaylist.name) == .orderedSame }) {
                var ids = existing.trackIDs
                for id in matchedIDs where !ids.contains(id) {
                    ids.append(id)
                }
                existing.trackIDs = ids
                if existing.notes.isEmpty { existing.notes = backupPlaylist.notes }
                existing.pinned = existing.pinned || backupPlaylist.pinned
            } else {
                let playlist = Playlist(
                    name: backupPlaylist.name,
                    notes: backupPlaylist.notes,
                    pinned: backupPlaylist.pinned,
                    trackIDs: matchedIDs
                )
                context.insert(playlist)
            }
            report.restoredPlaylists += 1
        }

        let existingSmart = (try? context.fetch(FetchDescriptor<SmartPlaylist>())) ?? []
        for backupSmart in archive.smartPlaylists {
            if let existing = existingSmart.first(where: { $0.name.caseInsensitiveCompare(backupSmart.name) == .orderedSame }) {
                existing.rulesJSON = backupSmart.rulesJSON
                existing.limit = backupSmart.limit
            } else {
                context.insert(SmartPlaylist(name: backupSmart.name, rulesJSON: backupSmart.rulesJSON, limit: backupSmart.limit))
            }
            report.restoredSmartPlaylists += 1
        }

        let existingBookmarks = (try? context.fetch(FetchDescriptor<SavedBookmark>())) ?? []
        for backupBookmark in archive.bookmarks {
            guard let track = matchTrack(for: backupBookmark.track) else { continue }
            let alreadyExists = existingBookmarks.contains {
                $0.trackID == track.id && $0.name == backupBookmark.name && abs($0.time - backupBookmark.time) < 0.05
            }
            if !alreadyExists {
                context.insert(SavedBookmark(trackID: track.id, name: backupBookmark.name, time: backupBookmark.time, createdAt: backupBookmark.createdAt))
                report.restoredBookmarks += 1
            }
        }

        let existingLoops = (try? context.fetch(FetchDescriptor<SavedLoop>())) ?? []
        for backupLoop in archive.loops {
            guard let track = matchTrack(for: backupLoop.track) else { continue }
            let alreadyExists = existingLoops.contains {
                $0.trackID == track.id && $0.name == backupLoop.name &&
                    abs($0.startTime - backupLoop.startTime) < 0.05 && abs($0.endTime - backupLoop.endTime) < 0.05
            }
            if !alreadyExists {
                context.insert(SavedLoop(trackID: track.id, name: backupLoop.name, startTime: backupLoop.startTime, endTime: backupLoop.endTime))
                report.restoredLoops += 1
            }
        }

        for preset in archive.eqPresets where !preset.isBuiltIn {
            if !settings.customEQPresets.contains(where: { $0.name.caseInsensitiveCompare(preset.name) == .orderedSame }) {
                settings.customEQPresets.append(preset)
                report.restoredEQPresets += 1
            }
        }

        settings.apply(settings: archive.settings)
        try context.save()
        return report
    }

    static func automaticSnapshotFiles(library: LibraryService) -> [URL] {
        let files = (try? FileManager.default.contentsOfDirectory(
            at: library.backupsDirectory,
            includingPropertiesForKeys: [.fileSizeKey, .contentModificationDateKey]
        )) ?? []
        return files.filter { $0.lastPathComponent.hasPrefix("auto-") }.sorted { $0.lastPathComponent > $1.lastPathComponent }
    }
}
