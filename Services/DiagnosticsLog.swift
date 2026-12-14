import Combine
import Foundation

struct DiagnosticEntry: Identifiable, Codable, Equatable, Sendable {
    enum Level: String, Codable, Sendable {
        case info, warning, error
    }

    let id: UUID
    let date: Date
    let level: Level
    let message: String

    init(id: UUID = UUID(), date: Date = Date(), level: Level, message: String) {
        self.id = id
        self.date = date
        self.level = level
        self.message = message
    }
}

@MainActor
final class DiagnosticsLog: ObservableObject {
    @Published private(set) var entries: [DiagnosticEntry] = []
    private let fileURL: URL

    init() {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("Horizon", isDirectory: true)
            .appendingPathComponent("Logs", isDirectory: true)
        try? FileManager.default.createDirectory(at: base, withIntermediateDirectories: true)
        fileURL = base.appendingPathComponent("diagnostics.json")
        load()
    }

    func log(_ message: String, level: DiagnosticEntry.Level = .info) {
        let entry = DiagnosticEntry(level: level, message: message)
        entries.append(entry)
        if entries.count > 400 {
            entries.removeFirst(entries.count - 400)
        }
        save()
    }

    func clear() {
        entries.removeAll()
        save()
    }

    func exportText() -> String {
        let formatter = ISO8601DateFormatter()
        return entries.map { entry in
            "[\(formatter.string(from: entry.date))] [\(entry.level.rawValue.uppercased())] \(entry.message)"
        }.joined(separator: "\n")
    }

    func exportURL() throws -> URL {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent("HorizonExports", isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let url = directory.appendingPathComponent("horizon-diagnostics.log")
        try exportText().write(to: url, atomically: true, encoding: .utf8)
        return url
    }

    private func load() {
        guard let data = try? Data(contentsOf: fileURL),
              let decoded = try? JSONDecoder().decode([DiagnosticEntry].self, from: data) else {
            return
        }
        entries = decoded
    }

    private func save() {
        if let data = try? JSONEncoder().encode(entries) {
            try? data.write(to: fileURL, options: .atomic)
        }
    }
}
