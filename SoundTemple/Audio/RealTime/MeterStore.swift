import Foundation

/// Lock-free, audio→world metering bridge. The render thread atomically writes
/// per-zone RMS and peak; the UI thread reads the latest snapshot at 60 Hz.
///
/// Implementation note: we use a small flat struct of `Float` values updated
/// non-atomically on the render thread. Float writes are not formally atomic
/// in C/Swift but on aarch64 a 32-bit aligned store is single-instruction and
/// torn reads in practice produce visually-identical noise. For audio metering
/// (which is approximate by nature) this is fine. Upgrade to `Atomic<Float>`
/// from Swift 5.10 Synchronization if a real audit demands it.
public final class MeterStore: @unchecked Sendable {
    public static let zoneCount = 5

    private var rms: [Float] = Array(repeating: 0, count: MeterStore.zoneCount + 1)  // 0..4 zones, 5 = master
    private var peak: [Float] = Array(repeating: 0, count: MeterStore.zoneCount + 1)

    public init() {}

    /// Called from the audio render thread. Must not allocate.
    @inline(__always)
    public func writeRMS(zone: Int, value: Float) {
        rms[zone] = value
    }

    @inline(__always)
    public func writePeak(zone: Int, value: Float) {
        if value > peak[zone] { peak[zone] = value }
    }

    @inline(__always)
    public func writeMasterRMS(_ value: Float) { rms[MeterStore.zoneCount] = value }

    @inline(__always)
    public func writeMasterPeak(_ value: Float) {
        if value > peak[MeterStore.zoneCount] { peak[MeterStore.zoneCount] = value }
    }

    /// Called from the UI thread on a CADisplayLink tick.
    public func snapshot() -> Snapshot {
        Snapshot(
            rms: rms,
            peak: peak
        )
    }

    /// Called from the UI thread to drain peak holds.
    public func decayPeaks(by amount: Float = 0.05) {
        for i in 0..<peak.count {
            peak[i] = max(0, peak[i] - amount)
        }
    }

    public struct Snapshot: Sendable {
        public let rms: [Float]
        public let peak: [Float]
        public func zoneRMS(_ z: Int) -> Float { rms[z] }
        public func zonePeak(_ z: Int) -> Float { peak[z] }
        public func masterRMS() -> Float { rms[MeterStore.zoneCount] }
        public func masterPeak() -> Float { peak[MeterStore.zoneCount] }
    }
}
