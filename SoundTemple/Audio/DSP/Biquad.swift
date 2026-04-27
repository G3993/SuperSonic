import Foundation
import Accelerate

/// Single biquad section, Direct Form II Transposed.
/// Coefficients use the RBJ "Audio EQ Cookbook" convention,
/// pre-normalized so a0 = 1.
///
/// Apply to a buffer in-place via `process(_:count:)`.
public struct BiquadCoeffs {
    public var b0: Float = 1
    public var b1: Float = 0
    public var b2: Float = 0
    public var a1: Float = 0
    public var a2: Float = 0

    public init() {}

    public init(b0: Float, b1: Float, b2: Float, a1: Float, a2: Float) {
        self.b0 = b0; self.b1 = b1; self.b2 = b2; self.a1 = a1; self.a2 = a2
    }

    /// Butterworth low-pass (Q = 0.7071) at `fc` Hz, `fs` sample rate.
    public static func lowpass(fc: Float, fs: Float, q: Float = 0.70710678) -> BiquadCoeffs {
        let omega = 2 * Float.pi * fc / fs
        let alpha = sin(omega) / (2 * q)
        let cosw = cos(omega)
        let a0 = 1 + alpha
        let b0 = (1 - cosw) / 2 / a0
        let b1 = (1 - cosw) / a0
        let b2 = (1 - cosw) / 2 / a0
        let a1 = -2 * cosw / a0
        let a2 = (1 - alpha) / a0
        return BiquadCoeffs(b0: b0, b1: b1, b2: b2, a1: a1, a2: a2)
    }

    /// Butterworth high-pass (Q = 0.7071) at `fc` Hz.
    public static func highpass(fc: Float, fs: Float, q: Float = 0.70710678) -> BiquadCoeffs {
        let omega = 2 * Float.pi * fc / fs
        let alpha = sin(omega) / (2 * q)
        let cosw = cos(omega)
        let a0 = 1 + alpha
        let b0 = (1 + cosw) / 2 / a0
        let b1 = -(1 + cosw) / a0
        let b2 = (1 + cosw) / 2 / a0
        let a1 = -2 * cosw / a0
        let a2 = (1 - alpha) / a0
        return BiquadCoeffs(b0: b0, b1: b1, b2: b2, a1: a1, a2: a2)
    }
}

/// Biquad processor that retains state across calls. Allocate once at engine
/// startup; never reallocate on the render thread.
public final class Biquad {
    public var coeffs: BiquadCoeffs
    private var z1: Float = 0
    private var z2: Float = 0

    public init(coeffs: BiquadCoeffs = .init()) {
        self.coeffs = coeffs
    }

    /// In-place. Render-thread safe (no allocations, no atomics).
    @inline(__always)
    public func process(_ buffer: UnsafeMutablePointer<Float>, count: Int) {
        var s1 = z1
        var s2 = z2
        let b0 = coeffs.b0, b1 = coeffs.b1, b2 = coeffs.b2
        let a1 = coeffs.a1, a2 = coeffs.a2

        for i in 0..<count {
            let x = buffer[i]
            let y = b0 * x + s1
            s1 = b1 * x - a1 * y + s2
            s2 = b2 * x - a2 * y
            buffer[i] = y
        }
        z1 = s1
        z2 = s2
    }

    public func reset() { z1 = 0; z2 = 0 }
}

/// Linkwitz-Riley 4th-order = two cascaded Butterworth biquads.
/// Use one for the low-band-pair and one for the high-band-pair at each crossover.
/// LR4 has the property that summing low + high = a flat magnitude response.
public final class LR4Filter {
    private let b1: Biquad
    private let b2: Biquad
    public init(coeffs: BiquadCoeffs) {
        b1 = Biquad(coeffs: coeffs)
        b2 = Biquad(coeffs: coeffs)
    }
    public func updateCoeffs(_ c: BiquadCoeffs) {
        b1.coeffs = c
        b2.coeffs = c
    }
    @inline(__always)
    public func process(_ buf: UnsafeMutablePointer<Float>, count: Int) {
        b1.process(buf, count: count)
        b2.process(buf, count: count)
    }
    public func reset() { b1.reset(); b2.reset() }
}
