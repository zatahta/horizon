import Foundation

struct LyricWord: Identifiable, Equatable, Sendable {
    let id: UUID
    let time: TimeInterval
    let text: String

    init(id: UUID = UUID(), time: TimeInterval, text: String) {
        self.id = id
        self.time = time
        self.text = text
    }
}

struct LyricLine: Identifiable, Equatable, Sendable {
    let id: UUID
    let time: TimeInterval
    let text: String
    let words: [LyricWord]
    let translation: String?

    init(id: UUID = UUID(), time: TimeInterval, text: String, words: [LyricWord] = [], translation: String? = nil) {
        self.id = id
        self.time = time
        self.text = text
        self.words = words
        self.translation = translation
    }
}

struct LyricsDocument: Equatable, Sendable {
    let lines: [LyricLine]
    let rawText: String

    var isSynced: Bool { !lines.isEmpty }
    var isEnhanced: Bool { lines.contains { !$0.words.isEmpty } }

    var plainText: String {
        if lines.isEmpty { return rawText }
        return lines.map(\.text).joined(separator: "\n")
    }

    func activeLineIndex(at time: TimeInterval) -> Int? {
        guard !lines.isEmpty else { return nil }
        var result: Int?
        for (index, line) in lines.enumerated() {
            if line.time <= time + 0.001 {
                result = index
            } else {
                break
            }
        }
        return result
    }

    func lineProgress(at time: TimeInterval) -> Double {
        guard let index = activeLineIndex(at: time) else { return 0 }
        let start = lines[index].time
        let end = index + 1 < lines.count ? lines[index + 1].time : start + 4.0
        guard end > start else { return 1 }
        return min(max((time - start) / (end - start), 0), 1)
    }

    func applying(offset: TimeInterval) -> LyricsDocument {
        LyricsDocument(
            lines: lines.map { line in
                LyricLine(
                    id: line.id,
                    time: max(0, line.time + offset),
                    text: line.text,
                    words: line.words.map { word in
                        LyricWord(id: word.id, time: max(0, word.time + offset), text: word.text)
                    },
                    translation: line.translation
                )
            },
            rawText: rawText
        )
    }

    func appending(translation: String?) -> LyricsDocument {
        guard let translation else { return self }
        let trimmed = translation.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return self }
        let parsed = LRCParser.parse(trimmed)
        if parsed.isSynced {
            let translatedLines = parsed.lines
            let updated = lines.map { line -> LyricLine in
                let match = translatedLines.min(by: { abs($0.time - line.time) < abs($1.time - line.time) })
                let value = match.flatMap { abs($0.time - line.time) <= 0.4 ? $0.text : nil }
                return LyricLine(id: line.id, time: line.time, text: line.text, words: line.words, translation: value)
            }
            return LyricsDocument(lines: updated, rawText: rawText)
        }
        let translationLines = trimmed.components(separatedBy: .newlines).map { $0.trimmingCharacters(in: .whitespaces) }
        let updated = lines.enumerated().map { index, line in
            let value = index < translationLines.count && !translationLines[index].isEmpty ? translationLines[index] : nil
            return LyricLine(id: line.id, time: line.time, text: line.text, words: line.words, translation: value)
        }
        return LyricsDocument(lines: updated, rawText: rawText)
    }
}

enum LRCParser {
    private static let standardTagPattern = try? NSRegularExpression(pattern: "\\[(\\d{1,3}):(\\d{2})(?:[.:](\\d{1,3}))?\\]")
    private static let wordTagPattern = try? NSRegularExpression(pattern: "<(\\d{1,3}):(\\d{2})(?:[.:](\\d{1,3}))?>")
    private static let metadataPattern = try? NSRegularExpression(pattern: "^\\[([a-zA-Z]+):(.*)\\]$")

    static func parse(_ input: String) -> LyricsDocument {
        let text = input.replacingOccurrences(of: "\u{FEFF}", with: "")
        let rawLines = text.components(separatedBy: .newlines)
        var offset: TimeInterval = 0
        var timedLines: [LyricLine] = []
        var plainLines: [String] = []

        for rawLine in rawLines {
            let line = rawLine.trimmingCharacters(in: .whitespaces)
            guard !line.isEmpty else { continue }

            if let metadata = metadataMatch(line) {
                let key = metadata.0.lowercased()
                let value = metadata.1.trimmingCharacters(in: .whitespaces)
                if key == "offset", let milliseconds = Double(value) {
                    offset = milliseconds / 1000.0
                }
                continue
            }

            let nsLine = line as NSString
            let fullRange = NSRange(location: 0, length: nsLine.length)
            let tags = standardTagPattern?.matches(in: line, range: fullRange) ?? []
            let wordTags = wordTagPattern?.matches(in: line, range: fullRange) ?? []

            if !tags.isEmpty {
                let lyricText = removeTagRanges(tags + wordTags, from: line)
                    .trimmingCharacters(in: .whitespaces)
                if lyricText.isEmpty { continue }
                for tag in tags {
                    guard let time = parseTimestamp(tag, in: nsLine) else { continue }
                    let words = parseWords(in: line, lineStart: time)
                    let lineText = words.isEmpty ? lyricText : words.map(\.text).joined()
                    timedLines.append(LyricLine(time: time + offset, text: lineText, words: words.map {
                        LyricWord(time: $0.time + offset, text: $0.text)
                    }))
                }
            } else if !wordTags.isEmpty {
                let words = parseWords(in: line, lineStart: 0)
                guard let first = words.first else { continue }
                let lyricText = words.map(\.text).joined()
                timedLines.append(LyricLine(time: first.time + offset, text: lyricText, words: words.map {
                    LyricWord(time: $0.time + offset, text: $0.text)
                }))
            } else {
                plainLines.append(line)
            }
        }

        if timedLines.isEmpty {
            return LyricsDocument(lines: [], rawText: plainLines.joined(separator: "\n"))
        }

        // Keep line-level ordering stable for duplicate timestamps.
        let sorted = timedLines.enumerated().sorted { left, right in
            if abs(left.element.time - right.element.time) > 0.0005 {
                return left.element.time < right.element.time
            }
            return left.offset < right.offset
        }.map(\.element)

        return LyricsDocument(lines: sorted, rawText: text)
    }

    private static func metadataMatch(_ line: String) -> (String, String)? {
        guard let regex = metadataPattern else { return nil }
        let ns = line as NSString
        let range = NSRange(location: 0, length: ns.length)
        guard let match = regex.firstMatch(in: line, range: range), match.numberOfRanges == 3 else { return nil }
        return (ns.substring(with: match.range(at: 1)), ns.substring(with: match.range(at: 2)))
    }

    private static func parseTimestamp(_ match: NSTextCheckingResult, in ns: NSString) -> TimeInterval? {
        guard match.numberOfRanges >= 3,
              let minutes = Double(ns.substring(with: match.range(at: 1))),
              let seconds = Double(ns.substring(with: match.range(at: 2))) else {
            return nil
        }
        var fraction = 0.0
        if match.numberOfRanges >= 4, match.range(at: 3).location != NSNotFound {
            let raw = ns.substring(with: match.range(at: 3))
            if let value = Double(raw) {
                fraction = value / pow(10.0, Double(raw.count))
            }
        }
        return minutes * 60.0 + seconds + fraction
    }

    private static func parseWords(in line: String, lineStart: TimeInterval) -> [LyricWord] {
        guard let regex = wordTagPattern else { return [] }
        let ns = line as NSString
        let matches = regex.matches(in: line, range: NSRange(location: 0, length: ns.length))
        guard !matches.isEmpty else { return [] }

        var words: [LyricWord] = []
        for (index, match) in matches.enumerated() {
            guard let time = parseTimestamp(match, in: ns) else { continue }
            let textStart = match.range.location + match.range.length
            let textEnd = index + 1 < matches.count ? matches[index + 1].range.location : ns.length
            guard textEnd > textStart else { continue }
            let wordText = ns.substring(with: NSRange(location: textStart, length: textEnd - textStart))
            if !wordText.isEmpty {
                words.append(LyricWord(time: time, text: wordText))
            }
        }
        return words
    }

    private static func removeTagRanges(_ matches: [NSTextCheckingResult], from string: String) -> String {
        guard !matches.isEmpty else { return string }
        let mutable = NSMutableString(string: string)
        for match in matches.sorted(by: { $0.range.location > $1.range.location }) {
            guard match.range.location != NSNotFound, match.range.location + match.range.length <= mutable.length else { continue }
            mutable.replaceCharacters(in: match.range, with: "")
        }
        return mutable as String
    }
}

enum LRCExporter {
    static func export(_ document: LyricsDocument, offset: TimeInterval = 0) -> String {
        let shifted = document.applying(offset: offset)
        if shifted.lines.isEmpty {
            return shifted.rawText
        }
        let formatter = TwoDigitFormatter()
        return shifted.lines.map { line in
            let stamp = "[\(formatter.formatMinutes(line.time)):\(formatter.formatSeconds(line.time))]"
            if line.words.isEmpty {
                return "\(stamp)\(line.text)"
            }
            let words = line.words.map { word in
                "<\(formatter.formatMinutes(word.time)):\(formatter.formatSeconds(word.time))>\(word.text)"
            }.joined()
            return "\(stamp)\(words)"
        }.joined(separator: "\n")
    }

    private struct TwoDigitFormatter {
        func formatMinutes(_ time: TimeInterval) -> String {
            String(format: "%02d", Int(max(0, time)) / 60)
        }

        func formatSeconds(_ time: TimeInterval) -> String {
            let seconds = max(0, time).truncatingRemainder(dividingBy: 60)
            return String(format: "%05.2f", seconds)
        }
    }
}
