import Foundation

/// Synthesizes a stereo full-range pink-noise-plus-sine signal so the audio
/// engine can be tested end-to-end without a file or system audio.
/// Useful for early development and the calibration mode.
public final class TestToneSource: CaptureSource {
    public let sourceSampleRate: Double = 48_000
    public let sourceChannelCount: Int = 2
    public private(set) var isRunning: Bool = false

    /// Frequency of the sine component, default A2 = 110 Hz so it's audible
    /// across all 5 zones (the noise covers the rest of the spectrum).
    public var sineHz: Float = 110

    private var pumpThread: Thread?
    private var stopRequested = false
    private var phase: Float = 0

    public init() {}

    public func start(ringBuffer: CaptureRingBuffer) throws {
        guard !isRunning else { return }
        stopRequested = false
        isRunning = true

        let pump = Thread { [weak self] in
            self?.pumpLoop(ringBuffer: ringBuffer)
        }
        pump.name = "SoundTemple.TestTonePump"
        pump.qualityOfService = .userInteractive
        pump.start()
        pumpThread = pump
    }

    public func stop() {
        stopRequested = true
        isRunning = false
        pumpThread = nil
    }

    private func pumpLoop(ringBuffer: CaptureRingBuffer) {
        let chunkFrames = 1024
        let dt: Float = 1.0 / Float(sourceSampleRate)
        var buffer = [Float](repeating: 0, count: chunkFrames * sourceChannelCount)

        while !stopRequested {
            for f in 0..<chunkFrames {
                let sine = sin(2 * .pi * sineHz * Float(f) * dt + phase)
                // Pink-ish noise via a simple lowpass on white.
                let white = Float.random(in: -1...1)
                let mix: Float = 0.4 * sine + 0.3 * white
                for ch in 0..<sourceChannelCount {
                    buffer[f * sourceChannelCount + ch] = mix
                }
            }
            phase += 2 * .pi * sineHz * Float(chunkFrames) * dt
            phase = phase.truncatingRemainder(dividingBy: 2 * .pi)

            buffer.withUnsafeBufferPointer { ptr in
                guard let base = ptr.baseAddress else { return }
                var written = 0
                while written < chunkFrames && !stopRequested {
                    let n = ringBuffer.write(samples: base.advanced(by: written * sourceChannelCount),
                                             frameCount: chunkFrames - written)
                    written += n
                    if written < chunkFrames {
                        Thread.sleep(forTimeInterval: 0.005)
                    }
                }
            }
        }

        isRunning = false
    }
}
