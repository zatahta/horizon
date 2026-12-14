import AVFAudio
import Foundation

actor WaveformStore {
    static let shared = WaveformStore()

    private var memory: [UUID: [Float]] = [:]
    private let directory: URL

    private init() {
        let caches = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask)[0]
        directory = caches.appendingPathComponent("Waveforms", isDirectory: true)
        try? FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
    }

    func peaks(for track: PlayableTrack, buckets: Int = 320) async -> [Float] {
        if let cached = memory[track.id], cached.count == buckets {
            return cached
        }
        let fileURL = directory.appendingPathComponent("\(track.id.uuidString)-\(buckets).json")
        if let data = try? Data(contentsOf: fileURL),
           let decoded = try? JSONDecoder().decode([Float].self, from: data),
           decoded.count == buckets {
            memory[track.id] = decoded
            return decoded
        }
        let url = track.url
        let needsScope = track.needsSecurityScope
        let computed = await Task.detached(priority: .userInitiated) { () -> [Float] in
            let scoped = needsScope ? url.startAccessingSecurityScopedResource() : false
            defer { if scoped { url.stopAccessingSecurityScopedResource() } }
            return Self.computePeaks(url: url, buckets: buckets)
        }.value
        if !computed.isEmpty {
            memory[track.id] = computed
            if let data = try? JSONEncoder().encode(computed) {
                try? data.write(to: fileURL, options: .atomic)
            }
        }
        return computed
    }

    func clear() {
        memory.removeAll()
        try? FileManager.default.removeItem(at: directory)
        try? FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
    }

    func sizeBytes() -> Int64 {
        ArtworkCache.directorySize(directory)
    }

    private nonisolated static func computePeaks(url: URL, buckets: Int) -> [Float] {
        guard let file = try? AVAudioFile(forReading: url) else { return [] }
        let format = file.processingFormat
        let totalFrames = Int(file.length)
        guard totalFrames > 0, format.channelCount > 0 else { return [] }
        let framesPerBucket = max(1, (totalFrames + buckets - 1) / buckets)
        var peaks = [Float](repeating: 0, count: buckets)
        guard let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: 32_768) else { return [] }
        var frameCursor = 0
        while frameCursor < totalFrames {
            let framesToRead = AVAudioFrameCount(min(32_768, totalFrames - frameCursor))
            do {
                try file.read(into: buffer, frameCount: framesToRead)
            } catch {
                break
            }
            let count = Int(buffer.frameLength)
            guard count > 0, let channels = buffer.floatChannelData else { break }
            let channelCount = Int(format.channelCount)
            for frame in 0..<count {
                var peak: Float = 0
                for channel in 0..<channelCount {
                    peak = max(peak, abs(channels[channel][frame]))
                }
                let bucket = min(buckets - 1, (frameCursor + frame) / framesPerBucket)
                if peak > peaks[bucket] { peaks[bucket] = peak }
            }
            frameCursor += count
        }
        guard let maxPeak = peaks.max(), maxPeak > 0 else { return [] }
        return peaks.map { min(1, $0 / maxPeak) }
    }
}
