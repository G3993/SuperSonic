import Foundation
import Accelerate

/// Splits a mono input buffer into 5 zone outputs via cascaded LR4 crossovers.
///
/// Topology (4 crossovers → 5 bands):
///
///   input ──► HP1(2500) ──► [Head]
///         ├► HP2(700) ──► LP(2500) ──► [Heart]
///         ├► HP3(220) ──► LP(700)  ──► [Belly]
///         ├► HP4(90)  ──► LP(220)  ──► [Root]
///         └► LP(90)                 ──► [Feet]
///
/// LR4 crossovers sum back to flat magnitude response when band outputs are
/// added together. Defaults match the HTML prototype's crossovers.
public final class BandSplitter {
    public static let zoneCount = 5

    /// Crossover frequencies (4 of them). Default: 90 / 220 / 700 / 2500 Hz.
    public private(set) var crossovers: [Float]
    private let sampleRate: Float

    // For each crossover frequency we need both a LP and a HP filter.
    // Since we cascade crossovers (not a single filter bank),
    // the HEAD path runs through HP at 2500.
    // HEART runs through HP@700 then LP@2500.
    // BELLY runs through HP@220 then LP@700.
    // ROOT  runs through HP@90  then LP@220.
    // FEET  runs through LP@90.
    private let lpFeet: LR4Filter
    private let hpRoot: LR4Filter
    private let lpRoot: LR4Filter
    private let hpBelly: LR4Filter
    private let lpBelly: LR4Filter
    private let hpHeart: LR4Filter
    private let lpHeart: LR4Filter
    private let hpHead: LR4Filter

    // Pre-allocated working buffer (per-band). Sized at engine setup.
    private var workBuffers: [[Float]]
    private let maxFrames: Int

    public init(sampleRate: Float, maxFrames: Int = 4096,
                crossovers: [Float] = [90, 220, 700, 2500]) {
        precondition(crossovers.count == 4, "Need 4 crossover frequencies")
        self.sampleRate = sampleRate
        self.maxFrames = maxFrames
        self.crossovers = crossovers

        lpFeet  = LR4Filter(coeffs: .lowpass(fc: crossovers[0], fs: sampleRate))
        hpRoot  = LR4Filter(coeffs: .highpass(fc: crossovers[0], fs: sampleRate))
        lpRoot  = LR4Filter(coeffs: .lowpass(fc: crossovers[1], fs: sampleRate))
        hpBelly = LR4Filter(coeffs: .highpass(fc: crossovers[1], fs: sampleRate))
        lpBelly = LR4Filter(coeffs: .lowpass(fc: crossovers[2], fs: sampleRate))
        hpHeart = LR4Filter(coeffs: .highpass(fc: crossovers[2], fs: sampleRate))
        lpHeart = LR4Filter(coeffs: .lowpass(fc: crossovers[3], fs: sampleRate))
        hpHead  = LR4Filter(coeffs: .highpass(fc: crossovers[3], fs: sampleRate))

        workBuffers = (0..<5).map { _ in Array(repeating: 0, count: maxFrames) }
    }

    /// Update crossover frequencies. UI thread call; safe to invoke via CommandQueue
    /// at top of render. Recomputes coefficients (cheap) but does not reallocate.
    public func setCrossover(index: Int, hz: Float) {
        guard (0..<4).contains(index) else { return }
        crossovers[index] = hz
        switch index {
        case 0:
            lpFeet.updateCoeffs(.lowpass(fc: hz, fs: sampleRate))
            hpRoot.updateCoeffs(.highpass(fc: hz, fs: sampleRate))
        case 1:
            lpRoot.updateCoeffs(.lowpass(fc: hz, fs: sampleRate))
            hpBelly.updateCoeffs(.highpass(fc: hz, fs: sampleRate))
        case 2:
            lpBelly.updateCoeffs(.lowpass(fc: hz, fs: sampleRate))
            hpHeart.updateCoeffs(.highpass(fc: hz, fs: sampleRate))
        case 3:
            lpHeart.updateCoeffs(.lowpass(fc: hz, fs: sampleRate))
            hpHead.updateCoeffs(.highpass(fc: hz, fs: sampleRate))
        default: break
        }
    }

    /// Render-thread call. Process one mono input buffer of `frameCount` samples
    /// into 5 zone output buffers. Each zone output is one of `outputs[0..4]`.
    /// Zone order: [0]=Head, [1]=Heart, [2]=Belly, [3]=Root, [4]=Feet.
    @inline(__always)
    public func process(input: UnsafePointer<Float>,
                        outputs: UnsafeMutablePointer<UnsafeMutablePointer<Float>>,
                        frameCount: Int) {
        precondition(frameCount <= maxFrames, "Frame count exceeds maxFrames")

        // Copy input to each output buffer first; filters operate in-place.
        for z in 0..<5 {
            let outBuf = outputs[z]
            for i in 0..<frameCount { outBuf[i] = input[i] }
        }

        // FEET = input through LP@90
        lpFeet.process(outputs[4], count: frameCount)

        // ROOT = input through HP@90 then LP@220
        hpRoot.process(outputs[3], count: frameCount)
        lpRoot.process(outputs[3], count: frameCount)

        // BELLY = input through HP@220 then LP@700
        hpBelly.process(outputs[2], count: frameCount)
        lpBelly.process(outputs[2], count: frameCount)

        // HEART = input through HP@700 then LP@2500
        hpHeart.process(outputs[1], count: frameCount)
        lpHeart.process(outputs[1], count: frameCount)

        // HEAD = input through HP@2500
        hpHead.process(outputs[0], count: frameCount)
    }

    public func reset() {
        lpFeet.reset(); hpRoot.reset(); lpRoot.reset()
        hpBelly.reset(); lpBelly.reset()
        hpHeart.reset(); lpHeart.reset()
        hpHead.reset()
    }
}
