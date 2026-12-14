import Foundation

struct EQPreset: Identifiable, Codable, Equatable, Sendable {
    let id: UUID
    var name: String
    var gains: [Float]
    var preamp: Float
    var isBuiltIn: Bool

    init(id: UUID = UUID(), name: String, gains: [Float], preamp: Float = 0, isBuiltIn: Bool = false) {
        self.id = id
        self.name = name
        self.gains = gains
        self.preamp = preamp
        self.isBuiltIn = isBuiltIn
    }

    static let bandFrequencies: [Float] = [31, 62, 125, 250, 500, 1000, 2000, 4000, 8000, 16000]
    static let minGain: Float = -12
    static let maxGain: Float = 12

    static let builtIn: [EQPreset] = [
        EQPreset(name: "Flat", gains: Array(repeating: 0, count: 10), isBuiltIn: true),
        EQPreset(name: "Bass", gains: [5.5, 5, 4, 2.5, 1, 0, 0, 0.5, 1, 1], preamp: -3, isBuiltIn: true),
        EQPreset(name: "Vocal", gains: [-1, -1, 0, 1, 2.5, 3.5, 3, 1.5, 0, -1], preamp: -2, isBuiltIn: true),
        EQPreset(name: "Treble", gains: [0, 0, 0, 0, 0, 1, 2, 3.5, 4.5, 5], preamp: -2, isBuiltIn: true),
        EQPreset(name: "Loudness", gains: [4, 3, 1.5, 0, -1, -1, 0, 1.5, 3, 4], preamp: -3, isBuiltIn: true)
    ]

    func normalized() -> EQPreset {
        var copy = self
        copy.gains = (0..<10).map { index in
            let value = index < gains.count ? gains[index] : 0
            return min(max(value, EQPreset.minGain), EQPreset.maxGain)
        }
        copy.preamp = min(max(preamp, -12), 12)
        return copy
    }
}

enum AutoEQParser {
    static func parse(_ input: String) -> EQPreset? {
        let text = input.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return nil }

        if text.lowercased().contains("graphiceq:") || text.lowercased().hasPrefix("graphic") {
            return parseGraphic(input)
        }
        if text.lowercased().contains("parametriceq:") || text.lowercased().contains("filter") {
            return parseParametric(input)
        }
        return nil
    }

    private static func parseGraphic(_ input: String) -> EQPreset? {
        let payload: String
        if let range = input.range(of: "GraphicEQ:", options: .caseInsensitive) {
            payload = String(input[range.upperBound...])
        } else if let newline = input.firstIndex(of: "\n") {
            payload = String(input[newline...])
        } else {
            payload = input
        }

        var points: [(frequency: Float, gain: Float)] = []
        for pair in payload.components(separatedBy: ";") {
            let tokens = pair.split(whereSeparator: { $0 == " " || $0 == "\t" }).map(String.init)
            guard tokens.count >= 2, let frequency = Float(tokens[0]), let gain = Float(tokens[1]) else { continue }
            points.append((frequency, gain))
        }
        guard !points.isEmpty else { return nil }

        var gains: [Float] = []
        for target in EQPreset.bandFrequencies {
            if let exact = points.first(where: { abs($0.frequency - target) < 0.5 }) {
                gains.append(exact.gain)
            } else if let nearest = points.min(by: { abs($0.frequency - target) < abs($1.frequency - target) }) {
                gains.append(nearest.gain)
            } else {
                gains.append(0)
            }
        }
        return EQPreset(name: "AutoEQ Graphic", gains: gains).normalized()
    }

    private static func parseParametric(_ input: String) -> EQPreset? {
        let lines = input.components(separatedBy: .newlines)
        var bands: [(frequency: Float, gain: Float)] = []
        for line in lines {
            let lower = line.lowercased()
            guard lower.contains("freq") || lower.contains("fc") || lower.contains("gain") else { continue }
            let tokens = line.split(whereSeparator: { $0 == " " || $0 == "\t" }).map(String.init)
            var frequency: Float?
            var gain: Float?
            for (index, token) in tokens.enumerated() {
                let key = token.lowercased()
                if key == "fc" || key == "freq" || key == "frequency" {
                    if index + 1 < tokens.count, let value = Float(tokens[index + 1]) {
                        frequency = value
                    }
                } else if key.hasPrefix("fc") {
                    let value = token.dropFirst(2)
                    if let parsed = Float(value) { frequency = parsed }
                } else if key.hasPrefix("freq") {
                    let value = token.dropFirst(4)
                    if let parsed = Float(value) { frequency = parsed }
                } else if key == "gain" {
                    if index + 1 < tokens.count, let value = Float(tokens[index + 1]) {
                        gain = value
                    }
                } else if key.hasPrefix("gain") {
                    let value = token.dropFirst(4)
                    if let parsed = Float(value) { gain = parsed }
                }
            }
            if let frequency, let gain {
                bands.append((frequency, gain))
            }
        }
        guard !bands.isEmpty else { return nil }

        var gains: [Float] = []
        for target in EQPreset.bandFrequencies {
            let nearest = bands.min(by: { abs($0.frequency - target) < abs($1.frequency - target) })
            if let nearest, nearest.frequency > 0, target > 0 {
                let ratio = max(Float(target), nearest.frequency) / min(Float(target), nearest.frequency)
                gains.append(ratio <= 1.6 ? nearest.gain : 0)
            } else {
                gains.append(0)
            }
        }
        return EQPreset(name: "AutoEQ Parametric", gains: gains).normalized()
    }
}

