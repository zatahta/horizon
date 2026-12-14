import Foundation
import SFBAudioEngine

struct ExtractedMetadata: Sendable {
    var title: String?
    var artist: String?
    var album: String?
    var albumArtist: String?
    var composer: String?
    var genre: String?
    var grouping: String?
    var year: Int?
    var trackNumber: Int?
    var trackTotal: Int?
    var discNumber: Int?
    var discTotal: Int?
    var bpm: Int?
    var duration: Double = 0
    var sampleRate: Double = 0
    var bitDepth: Int?
    var bitrateKbps: Int?
    var channels: Int?
    var lyrics: String?
    var artworkData: Data?
    var replayGainTrackGain: Double?
    var replayGainTrackPeak: Double?
    var codec: String = "audio"
}

enum MetadataExtractor {
    static let supportedExtensions: Set<String> = {
        var extensions = Set<String>()
        for ext in AudioFile.supportedPathExtensions {
            extensions.insert(String(describing: ext).lowercased())
        }
        extensions.formUnion([
            "mp3", "m4a", "m4b", "aac", "wav", "wave", "aif", "aiff", "caf",
            "flac", "alac", "dsf", "dff", "ape", "wv", "mpc", "ogg", "oga",
            "opus", "tta", "tak", "mka", "wma"
        ])
        extensions.remove("iso")
        return extensions
    }()

    static func isSupportedExtension(_ ext: String) -> Bool {
        supportedExtensions.contains(ext.lowercased())
    }

    static func extract(from url: URL) -> ExtractedMetadata {
        var result = ExtractedMetadata()
        let ext = url.pathExtension.lowercased()
        result.codec = codecName(for: ext)

        if let audioFile = try? AudioFile(readingPropertiesAndMetadataFrom: url) {
            let properties = audioFile.properties
            let metadata = audioFile.metadata
            result.duration = properties.duration ?? 0
            result.sampleRate = properties.sampleRate ?? 0
            result.bitDepth = properties.bitDepth
            if let bitrate = properties.bitrate, bitrate > 0 {
                result.bitrateKbps = Int((bitrate * 8.0).rounded())
            }
            if let channels = properties.channelCount {
                result.channels = Int(channels)
            }
            result.title = nonEmpty(metadata.title)
            result.artist = nonEmpty(metadata.artist)
            result.album = nonEmpty(metadata.albumTitle)
            result.albumArtist = nonEmpty(metadata.albumArtist)
            result.composer = nonEmpty(metadata.composer)
            result.genre = nonEmpty(metadata.genre)
            result.grouping = nonEmpty(metadata.grouping)
            result.lyrics = nonEmpty(metadata.lyrics)
            result.trackNumber = metadata.trackNumber
            result.trackTotal = metadata.trackTotal
            result.discNumber = metadata.discNumber
            result.discTotal = metadata.discTotal
            result.bpm = metadata.bpm
            result.replayGainTrackGain = metadata.replayGainTrackGain
            result.replayGainTrackPeak = metadata.replayGainTrackPeak
            if let releaseDate = nonEmpty(metadata.releaseDate), releaseDate.count >= 4 {
                result.year = Int(releaseDate.prefix(4))
            }
            for picture in metadata.attachedPictures {
                if !picture.imageData.isEmpty {
                    result.artworkData = picture.imageData
                    break
                }
            }
        }

        if result.sampleRate == 0 || result.duration == 0 || result.channels == nil {
            if let file = try? AVAudioFile(forReading: url) {
                let format = file.processingFormat
                if result.sampleRate == 0 { result.sampleRate = format.sampleRate }
                if result.channels == nil { result.channels = Int(format.channelCount) }
                if result.duration == 0, format.sampleRate > 0 {
                    result.duration = Double(file.length) / format.sampleRate
                }
                if result.bitDepth == nil {
                    let description = format.streamDescription.pointee
                    if description.mBitsPerChannel > 0 {
                        result.bitDepth = Int(description.mBitsPerChannel)
                    }
                }
            }
        }
        return result
    }

    static func codecName(for ext: String) -> String {
        switch ext.lowercased() {
        case "m4a": return "AAC/M4A"
        case "m4b": return "M4B"
        case "aiff", "aif": return "AIFF"
        case "wav", "wave": return "WAV"
        case "dsf", "dff": return "DSD"
        case "ape": return "APE"
        case "wv": return "WavPack"
        case "mpc": return "Musepack"
        case "ogg", "oga": return "Vorbis"
        case "tta": return "TTA"
        case "caf": return "CAF"
        default: return ext.uppercased()
        }
    }

    private static func nonEmpty(_ value: String?) -> String? {
        guard let value else { return nil }
        let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? nil : trimmed
    }
}
