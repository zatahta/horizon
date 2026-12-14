import Foundation

struct ArtistSplitter: Sendable {
    var delimiters: [String]
    var whitelist: [String]

    static let standard = ArtistSplitter(
        delimiters: [";", " / ", " & ", " feat. ", " ft. ", " featuring "],
        whitelist: [
            "AC/DC",
            "Simon & Garfunkel",
            "Earth, Wind & Fire",
            "Hall & Oates",
            "Florence + The Machine",
            "Tyler, The Creator"
        ]
    )

    init(delimiters: [String] = ArtistSplitter.standard.delimiters, whitelist: [String] = ArtistSplitter.standard.whitelist) {
        self.delimiters = delimiters
        self.whitelist = whitelist
    }

    func split(_ value: String) -> [String] {
        let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return [] }
        if whitelist.contains(where: { $0.caseInsensitiveCompare(trimmed) == .orderedSame }) {
            return [trimmed]
        }

        var masked = trimmed
        var placeholders: [(token: String, value: String)] = []
        for (index, allowed) in whitelist.enumerated() where allowed.count > 1 {
            var searchLocation = masked.startIndex
            var occurrence = 0
            while searchLocation < masked.endIndex,
                  let range = masked.range(of: allowed, options: [.caseInsensitive], range: searchLocation..<masked.endIndex) {
                let token = "\u{0001}\(index)_\(occurrence)\u{0002}"
                placeholders.append((token, String(masked[range])))
                let distance = masked.distance(from: masked.startIndex, to: range.lowerBound) + token.count
                masked.replaceSubrange(range, with: token)
                searchLocation = masked.index(masked.startIndex, offsetBy: distance)
                occurrence += 1
            }
        }

        var parts = [masked]
        for delimiter in delimiters.sorted(by: { $0.count > $1.count }) {
            var next: [String] = []
            for part in parts {
                next.append(contentsOf: part.components(separatedBy: delimiter))
            }
            parts = next
        }

        var result: [String] = []
        var seen = Set<String>()
        for part in parts {
            var restored = part
            for placeholder in placeholders {
                restored = restored.replacingOccurrences(of: placeholder.token, with: placeholder.value)
            }
            let cleaned = restored.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !cleaned.isEmpty else { continue }
            let key = cleaned.lowercased()
            if seen.insert(key).inserted {
                result.append(cleaned)
            }
        }
        return result.isEmpty ? [trimmed] : result
    }
}

enum TextNormalizer {
    static func folded(_ value: String) -> String {
        value.folding(options: [.diacriticInsensitive, .caseInsensitive, .widthInsensitive], locale: .current)
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }

    static func sortTitle(_ value: String) -> String {
        let folded = folded(value)
        for article in ["the ", "a ", "an "] {
            if folded.hasPrefix(article) {
                return String(folded.dropFirst(article.count))
            }
        }
        return folded
    }

    static func matches(_ query: String, in text: String) -> Bool {
        let normalizedQuery = folded(query)
        guard !normalizedQuery.isEmpty else { return true }
        return folded(text).contains(normalizedQuery)
    }
}
