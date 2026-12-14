import Foundation

struct M3UEntry: Equatable, Sendable {
    let path: String
    let duration: TimeInterval?
    let title: String?
    let artist: String?
}

enum M3UParser {
    static func parse(_ input: String) -> [M3UEntry] {
        let text = input.replacingOccurrences(of: "\u{FEFF}", with: "")
        var entries: [M3UEntry] = []
        var pendingDuration: TimeInterval?
        var pendingTitle: String?
        var pendingArtist: String?

        for rawLine in text.components(separatedBy: .newlines) {
            let line = rawLine.trimmingCharacters(in: .whitespaces)
            guard !line.isEmpty else { continue }
            if line.hasPrefix("#EXTINF:") {
                let payload = String(line.dropFirst("#EXTINF:".count))
                let parts = payload.split(separator: ",", maxSplits: 1, omittingEmptySubsequences: false)
                if let durationText = parts.first, let duration = Double(durationText.trimmingCharacters(in: .whitespaces)) {
                    pendingDuration = duration >= 0 ? duration : nil
                }
                if parts.count > 1 {
                    let display = parts[1].trimmingCharacters(in: .whitespaces)
                    if let range = display.range(of: " - ") {
                        pendingArtist = String(display[..<range.lowerBound]).trimmingCharacters(in: .whitespaces)
                        pendingTitle = String(display[range.upperBound...]).trimmingCharacters(in: .whitespaces)
                    } else {
                        pendingTitle = display
                    }
                }
                continue
            }
            if line.hasPrefix("#") { continue }
            entries.append(M3UEntry(
                path: line,
                duration: pendingDuration,
                title: pendingTitle,
                artist: pendingArtist
            ))
            pendingDuration = nil
            pendingTitle = nil
            pendingArtist = nil
        }
        return entries
    }

    static func export(paths: [String], titles: [String?] = [], durations: [TimeInterval?] = []) -> String {
        var lines = ["#EXTM3U"]
        for (index, path) in paths.enumerated() {
            let duration = index < durations.count ? (durations[index] ?? -1) : -1
            let title = index < titles.count ? (titles[index] ?? "") : ""
            lines.append("#EXTINF:\(Int(duration)),\(title)")
            lines.append(path)
        }
        return lines.joined(separator: "\n")
    }
}

struct CueTrack: Equatable, Sendable {
    let number: Int
    let title: String?
    let performer: String?
    let startTime: TimeInterval
}

struct CueSheet: Equatable, Sendable {
    let file: String?
    let title: String?
    let performer: String?
    let tracks: [CueTrack]
}

enum CUESheetParser {
    static func parse(_ input: String) -> CueSheet {
        let text = input.replacingOccurrences(of: "\u{FEFF}", with: "")
        var file: String?
        var albumTitle: String?
        var albumPerformer: String?
        var tracks: [CueTrack] = []

        var currentNumber: Int?
        var currentTitle: String?
        var currentPerformer: String?
        var currentStart: TimeInterval?

        func flush() {
            if let number = currentNumber, let start = currentStart {
                tracks.append(CueTrack(
                    number: number,
                    title: currentTitle,
                    performer: currentPerformer ?? albumPerformer,
                    startTime: start
                ))
            }
            currentNumber = nil
            currentTitle = nil
            currentPerformer = nil
            currentStart = nil
        }

        for rawLine in text.components(separatedBy: .newlines) {
            let line = rawLine.trimmingCharacters(in: .whitespaces)
            guard !line.isEmpty else { continue }
            let tokens = line.split(separator: " ", maxSplits: 1, omittingEmptySubsequences: true)
            guard let command = tokens.first?.uppercased() else { continue }
            let rest = tokens.count > 1 ? String(tokens[1]) : ""

            switch command {
            case "FILE":
                flush()
                file = parseFileName(rest)
            case "TRACK":
                flush()
                let numberText = rest.split(separator: " ").first.map(String.init) ?? ""
                currentNumber = Int(numberText)
            case "TITLE":
                if currentNumber == nil {
                    albumTitle = quotedOrTrimmed(rest)
                } else {
                    currentTitle = quotedOrTrimmed(rest)
                }
            case "PERFORMER":
                if currentNumber == nil {
                    albumPerformer = quotedOrTrimmed(rest)
                } else {
                    currentPerformer = quotedOrTrimmed(rest)
                }
            case "INDEX":
                let parts = rest.split(separator: " ", omittingEmptySubsequences: true).map(String.init)
                if parts.count >= 2, parts[0] == "01", let time = parseCueTime(parts[1]) {
                    currentStart = time
                }
            default:
                break
            }
        }
        flush()

        return CueSheet(file: file, title: albumTitle, performer: albumPerformer, tracks: tracks)
    }

    private static func parseFileName(_ value: String) -> String {
        let trimmed = value.trimmingCharacters(in: .whitespaces)
        if trimmed.hasPrefix("\"") {
            let afterOpening = trimmed.dropFirst()
            if let closing = afterOpening.firstIndex(of: "\"") {
                return String(afterOpening[..<closing])
            }
        }
        return trimmed.split(separator: " ").first.map(String.init) ?? trimmed
    }

    private static func quotedOrTrimmed(_ value: String) -> String {
        let trimmed = value.trimmingCharacters(in: .whitespaces)
        if trimmed.hasPrefix("\""), trimmed.hasSuffix("\""), trimmed.count >= 2 {
            return String(trimmed.dropFirst().dropLast())
        }
        return trimmed
    }

    private static func parseCueTime(_ value: String) -> TimeInterval? {
        let parts = value.split(separator: ":").map(String.init)
        guard parts.count == 3,
              let minutes = Double(parts[0]),
              let seconds = Double(parts[1]),
              let frames = Double(parts[2]) else {
            return nil
        }
        return minutes * 60 + seconds + frames / 75.0
    }
}
