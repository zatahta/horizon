import Accelerate
import AVFAudio
import Foundation

final class SpectrumAnalyzer: @unchecked Sendable {
    private let fftSize = 1024
    private let halfSize = 512
    private let log2n: vDSP_Length = 10
    private var fftSetup: FFTSetup?
    private let window: [Float]

    init() {
        if let setup = vDSP_create_fftsetup(log2n, FFTRadix(kFFTRadix2)) {
            fftSetup = setup
        }
        var windowValues = [Float](repeating: 0, count: fftSize)
        vDSP_hann_window(&windowValues, vDSP_Length(fftSize), Int32(vDSP_HANN_NORM))
        window = windowValues
    }

    deinit {
        if let fftSetup {
            vDSP_destroy_fftsetup(fftSetup)
        }
    }

    func process(buffer: AVAudioPCMBuffer, bandCount: Int = 24) -> [Float] {
        guard let fftSetup,
              let channelData = buffer.floatChannelData?[0] else { return [] }
        let frameCount = min(Int(buffer.frameLength), fftSize)
        guard frameCount > 0 else { return [] }

        var samples = [Float](repeating: 0, count: fftSize)
        for index in 0..<frameCount {
            samples[index] = channelData[index] * window[index]
        }

        var real = [Float](repeating: 0, count: halfSize)
        var imaginary = [Float](repeating: 0, count: halfSize)
        var magnitudes = [Float](repeating: 0, count: halfSize)

        real.withUnsafeMutableBufferPointer { realPointer in
            imaginary.withUnsafeMutableBufferPointer { imaginaryPointer in
                var split = DSPSplitComplex(realp: realPointer.baseAddress!, imagp: imaginaryPointer.baseAddress!)
                samples.withUnsafeBufferPointer { samplePointer in
                    samplePointer.baseAddress!.withMemoryRebound(to: DSPComplex.self, capacity: halfSize) { complexPointer in
                        vDSP_ctoz(complexPointer, 2, &split, 1, vDSP_Length(halfSize))
                    }
                }
                vDSP_fft_zrip(fftSetup, &split, 1, log2n, FFTDirection(FFT_FORWARD))
                magnitudes.withUnsafeMutableBufferPointer { magnitudePointer in
                    vDSP_zvabs(&split, 1, magnitudePointer.baseAddress!, 1, vDSP_Length(halfSize))
                }
            }
        }

        var bands = [Float](repeating: 0, count: bandCount)
        let minBin = 1
        let maxBin = halfSize - 1
        let ratio = Double(maxBin) / Double(minBin)
        for band in 0..<bandCount {
            let lower = max(minBin, Int(pow(ratio, Double(band) / Double(bandCount)) * Double(minBin)))
            let upper = min(halfSize, max(lower + 1, Int(pow(ratio, Double(band + 1) / Double(bandCount)) * Double(minBin))))
            var sum: Float = 0
            var count = 0
            for bin in lower..<upper {
                sum += magnitudes[bin]
                count += 1
            }
            let average = count > 0 ? sum / Float(count) : 0
            let decibels = 20 * log10(max(average, 1e-6))
            bands[band] = min(max((decibels + 62) / 62, 0), 1)
        }
        return bands
    }
}
