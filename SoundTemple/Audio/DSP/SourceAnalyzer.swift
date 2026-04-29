import Foundation
import Accelerate

/// FFT + scrolling-waveform analyzer for the captured (pre-routing) source.
/// Publishes:
///   • A scrolling mono waveform window (last `waveformPoints` samples).
///   • Log-binned FFT magnitudes (`spectrumBins` bins, ~20Hz to ~16kHz).
///
/// Owned and called from the audio render thread; reads must use snapshot()
/// from the UI thread.
public final class SourceAnalyzer {

    // ---- public outputs (UI reads via snapshot) ----
    public static let waveformPoints = 512   // scrolling window length
    public static let spectrumBins   = 32    // log-binned FFT mags (UI bars)

    private var waveform: [Float]
    private var waveformWriteIdx: Int = 0
    private var spectrum: [Float]

    // ---- FFT internals ----
    private static let fftSize = 1024        // 21.3 ms @ 48kHz
    private let log2n: vDSP_Length
    private var fftSetup: vDSP.FFT<DSPSplitComplex>
    private var window: [Float]
    private var windowed: [Float]
    private var realIn: [Float]
    private var imagIn: [Float]
    private var realOut: [Float]
    private var imagOut: [Float]
    private var mags: [Float]

    private let sampleRate: Float

    public init(sampleRate: Float) {
        self.sampleRate = sampleRate
        self.waveform = Array(repeating: 0, count: SourceAnalyzer.waveformPoints)
        self.spectrum = Array(repeating: 0, count: SourceAnalyzer.spectrumBins)

        let n = SourceAnalyzer.fftSize
        self.log2n = vDSP_Length(log2(Float(n)))
        self.fftSetup = vDSP.FFT(log2n: self.log2n,
                                 radix: .radix2,
                                 ofType: DSPSplitComplex.self)!

        // Hann window pre-computed once.
        self.window = vDSP.window(ofType: Float.self,
                                  usingSequence: .hanningDenormalized,
                                  count: n,
                                  isHalfWindow: false)
        self.windowed = Array(repeating: 0, count: n)
        self.realIn   = Array(repeating: 0, count: n)
        self.imagIn   = Array(repeating: 0, count: n)
        self.realOut  = Array(repeating: 0, count: n / 2)
        self.imagOut  = Array(repeating: 0, count: n / 2)
        self.mags     = Array(repeating: 0, count: n / 2)
    }

    /// Render-thread call. Push `count` mono samples through the analyzer.
    /// Updates the scrolling waveform and (every full FFT window) the spectrum.
    @inline(__always)
    public func push(samples: UnsafePointer<Float>, count: Int) {
        // 1. Update scrolling waveform with downsampled values.
        // Take the peak abs value across each chunk for a clean envelope view.
        let chunk = max(1, count / 16)  // ~16 new waveform points per render call
        var i = 0
        while i + chunk <= count {
            var peak: Float = 0
            vDSP_maxmgv(samples + i, 1, &peak, vDSP_Length(chunk))
            // Sign by mid-sample so the line shows polarity not just envelope.
            let mid = samples[i + chunk / 2]
            let value = peak * (mid >= 0 ? 1 : -1)
            waveform[waveformWriteIdx] = value
            waveformWriteIdx = (waveformWriteIdx + 1) % SourceAnalyzer.waveformPoints
            i += chunk
        }

        // 2. Accumulate into FFT buffer; when full, run FFT.
        // For simplicity, copy the most-recent fftSize samples each push.
        let n = SourceAnalyzer.fftSize
        if count >= n {
            // Take the last n samples.
            for k in 0..<n {
                realIn[k] = samples[count - n + k] * window[k]
            }
            runFFT()
        } else if count > 0 {
            // Shift existing realIn left by `count` and append.
            // (We only have realIn pre-allocated; do an in-place shift.)
            let shift = n - count
            if shift > 0 {
                for k in 0..<shift { realIn[k] = realIn[k + count] }
            }
            for k in 0..<count {
                realIn[shift + k] = samples[k] * window[shift + k]
            }
            runFFT()
        }
    }

    @inline(__always)
    private func runFFT() {
        let n = SourceAnalyzer.fftSize
        realIn.withUnsafeMutableBufferPointer { rIn in
            imagIn.withUnsafeMutableBufferPointer { iIn in
                realOut.withUnsafeMutableBufferPointer { rOut in
                    imagOut.withUnsafeMutableBufferPointer { iOut in
                        // Imag input = 0 (real-valued signal)
                        vDSP_vclr(iIn.baseAddress!, 1, vDSP_Length(n))

                        var input = DSPSplitComplex(realp: rIn.baseAddress!,
                                                    imagp: iIn.baseAddress!)
                        var output = DSPSplitComplex(realp: rOut.baseAddress!,
                                                     imagp: iOut.baseAddress!)
                        fftSetup.forward(input: input, output: &output)
                        // Magnitudes
                        vDSP.absolute(output, result: &mags)
                    }
                }
            }
        }

        // Log-bin the spectrum (20 Hz to ~16 kHz, ~3 octaves per UI bin).
        let nBins = SourceAnalyzer.spectrumBins
        let nyq = sampleRate / 2
        let binsPerHz = Float(n / 2) / nyq
        let logMin = log2(Float(20))
        let logMax = log2(Float(min(16_000, nyq)))
        let step = (logMax - logMin) / Float(nBins)

        for b in 0..<nBins {
            let f0 = pow(2, logMin + Float(b) * step)
            let f1 = pow(2, logMin + Float(b + 1) * step)
            let i0 = max(1, Int(f0 * binsPerHz))
            let i1 = min(n / 2 - 1, Int(f1 * binsPerHz))
            if i1 < i0 { spectrum[b] = 0; continue }
            // Average magnitude in this band.
            var sum: Float = 0
            for k in i0...i1 { sum += mags[k] }
            let avg = sum / Float(i1 - i0 + 1)
            // Smoothed log-scaled value (0..1)
            let db = 20 * log10(max(avg, 1e-7))
            let normalized = max(0, min(1, (db + 70) / 70))  // -70 dB → 0, 0 dB → 1
            // Light smoothing: lerp with previous value (quick attack, slow decay).
            let prev = spectrum[b]
            let k: Float = normalized > prev ? 0.6 : 0.15
            spectrum[b] = prev + (normalized - prev) * k
        }
    }

    /// UI thread snapshot. Returns the scrolling waveform aligned so the
    /// most-recent sample is at the end of the array.
    public func snapshot() -> Snapshot {
        var ordered = Array(repeating: Float(0), count: SourceAnalyzer.waveformPoints)
        let w = SourceAnalyzer.waveformPoints
        for i in 0..<w {
            ordered[i] = waveform[(waveformWriteIdx + i) % w]
        }
        return Snapshot(waveform: ordered, spectrum: spectrum)
    }

    public struct Snapshot: Sendable {
        public let waveform: [Float]
        public let spectrum: [Float]
    }
}
