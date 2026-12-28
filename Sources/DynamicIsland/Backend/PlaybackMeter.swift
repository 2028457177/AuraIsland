import Accelerate
import Foundation

/// Stereo playback energy. Short windows and independent peak references
/// keep quiet passages responsive without pinning loud passages at full scale.
final class PlaybackMeter {
    private let sampleRate: Double
    private var references = [Float](repeating: 0.012, count: 17)
    private let bands: [Range<Int>]
    private let fft: vDSP.FFT<DSPSplitComplex>
    private let window: [Float]
    private let size: Int
    private var samples: [Float]
    private var real: [Float]
    private var imag: [Float]
    private var midPower: [Float]
    private var sidePower: [Float]

    init?(sampleRate: Double) {
        // Keep similar time and frequency resolution on high-rate DACs.
        let exponent = sampleRate > 96000 ? 13 : (sampleRate > 48000 ? 12 : 11)
        guard sampleRate >= 16000, sampleRate <= 192000,
              let fft = vDSP.FFT(log2n: vDSP_Length(exponent), radix: .radix2, ofType: DSPSplitComplex.self) else { return nil }
        self.sampleRate = sampleRate
        self.fft = fft
        size = 1 << exponent
        samples = Array(repeating: 0, count: size)
        real = Array(repeating: 0, count: size / 2)
        imag = Array(repeating: 0, count: size / 2)
        midPower = Array(repeating: 0, count: size / 2)
        sidePower = Array(repeating: 0, count: size / 2)
        window = vDSP.window(ofType: Float.self, usingSequence: .hanningNormalized, count: size, isHalfWindow: false)
        let binWidth = sampleRate / Double(size)
        let frequencies: [Double] = [40, 85, 130, 190, 260, 360, 490, 660, 880, 1170,
                                     1540, 2020, 2650, 3450, 4500, 6000, 8400, 12500]
        let limit = size / 2
        let edges = frequencies.map { min(limit, max(1, Int(($0 / binWidth).rounded()))) }
        bands = zip(edges, edges.dropFirst()).map { min($0, limit - 1)..<min(limit, max($0 + 1, $1)) }
    }

    func levels(mid: [Float], side: [Float], count: Int, includeSide: Bool = true) -> [CGFloat]? {
        guard count > 0 else { return nil }
        var centerPeak: Float = 0
        var stereoPeak: Float = 0
        vDSP_maxmgv(mid, 1, &centerPeak, vDSP_Length(count))
        if includeSide {
            vDSP_maxmgv(side, 1, &stereoPeak, vDSP_Length(count))
        }
        let decay = Float(exp(-Double(count) / (sampleRate * 1.35)))
        for i in references.indices {
            references[i] = max(0.003, references[i] * decay)
        }
        guard max(centerPeak, stereoPeak) > 0.0002 else { return nil }

        let useSide = includeSide && stereoPeak > 0.0002
        power(mid, count: count, into: &midPower)
        if useSide { power(side, count: count, into: &sidePower) }
        var levels = [CGFloat]()
        levels.reserveCapacity(bands.count)
        for (i, band) in bands.enumerated() {
            var energy: Float = 0
            for bin in band {
                // Retain both channels in full mode, with a slight preference for centered vocals.
                energy += midPower[bin]
                if useSide { energy += 0.72 * sidePower[bin] }
            }
            let amplitude = max(0, sqrt(energy) / Float(size) - 0.00015)
            references[i] = max(references[i], amplitude)
            let relative = amplitude / references[i]
            levels.append(CGFloat(0.45 * relative + 0.55 * sqrt(relative)))
        }
        return levels
    }

    private func power(_ input: [Float], count: Int, into output: inout [Float]) {
        let n = min(count, size)
        let pad = (size - n) / 2
        samples.withUnsafeMutableBufferPointer { temp in
            vDSP_vclr(temp.baseAddress!, 1, vDSP_Length(size))
            input.withUnsafeBufferPointer { src in
                window.withUnsafeBufferPointer { weights in
                    vDSP_vmul(src.baseAddress! + (count - n), 1, weights.baseAddress! + pad, 1,
                              temp.baseAddress! + pad, 1, vDSP_Length(n))
                }
            }
            real.withUnsafeMutableBufferPointer { r in
                imag.withUnsafeMutableBufferPointer { i in
                    var split = DSPSplitComplex(realp: r.baseAddress!, imagp: i.baseAddress!)
                    temp.baseAddress!.withMemoryRebound(to: DSPComplex.self, capacity: size / 2) {
                        vDSP_ctoz($0, 2, &split, 1, vDSP_Length(size / 2))
                    }
                    fft.forward(input: split, output: &split)
                    vDSP_zvmags(&split, 1, &output, 1, vDSP_Length(size / 2))
                }
            }
        }
    }
}
