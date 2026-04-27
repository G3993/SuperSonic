import Foundation
import Accelerate

/// Per-zone gain + mute + trim + polarity + RMS/peak metering.
/// One instance per zone (5 total). Lives on the audio render thread.
public final class ZoneChannel {
    public let zone: Int

    // State controlled via CommandQueue (UI → render).
    public var gain: Float = 1.0       // 0..1 user fader (linear)
    public var trimDb: Float = 0       // install-time dB offset
    public var muted: Bool = false
    public var polarityInverted: Bool = false

    public init(zone: Int) {
        self.zone = zone
    }

    /// Render-thread call. Apply gain+mute+trim+polarity in place; write metering.
    @inline(__always)
    public func process(buffer: UnsafeMutablePointer<Float>,
                        frameCount: Int,
                        meter: MeterStore) {
        if muted {
            for i in 0..<frameCount { buffer[i] = 0 }
            meter.writeRMS(zone: zone, value: 0)
            meter.writePeak(zone: zone, value: 0)
            return
        }

        let trimLinear = pow(10.0, trimDb / 20.0)
        let totalGain = gain * trimLinear * (polarityInverted ? -1 : 1)

        // Apply gain.
        var g = totalGain
        vDSP_vsmul(buffer, 1, &g, buffer, 1, vDSP_Length(frameCount))

        // Compute RMS & peak via vDSP for the meter store.
        var rms: Float = 0
        vDSP_rmsqv(buffer, 1, &rms, vDSP_Length(frameCount))
        var peak: Float = 0
        vDSP_maxmgv(buffer, 1, &peak, vDSP_Length(frameCount))
        meter.writeRMS(zone: zone, value: rms)
        meter.writePeak(zone: zone, value: peak)
    }
}
