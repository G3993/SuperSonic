import Foundation
import AVFoundation

/// Plays a local audio file by chunked-reading frames into the ring buffer.
/// Supports: mp3, m4a, wav, flac, aac (any AVAudioFile-readable format).
public final class FileCaptureSource: CaptureSource {
    public let url: URL
    public private(set) var isRunning: Bool = false
    public var sourceSampleRate: Double { audioFile?.processingFormat.sampleRate ?? 48000 }
    public var sourceChannelCount: Int { Int(audioFile?.processingFormat.channelCount ?? 2) }

    public var loops: Bool = false

    private var audioFile: AVAudioFile?
    private var pumpThread: Thread?
    private var stopRequested = false

    public init(url: URL) {
        self.url = url
    }

    public func start(ringBuffer: CaptureRingBuffer) throws {
        guard !isRunning else { return }
        let file = try AVAudioFile(forReading: url)
        self.audioFile = file
        self.stopRequested = false
        self.isRunning = true

        let pump = Thread { [weak self] in
            self?.pumpLoop(file: file, ringBuffer: ringBuffer)
        }
        pump.name = "SoundTemple.FileCapturePump"
        pump.qualityOfService = .userInteractive
        pump.start()
        self.pumpThread = pump
    }

    public func stop() {
        stopRequested = true
        isRunning = false
        pumpThread = nil
    }

    private func pumpLoop(file: AVAudioFile, ringBuffer: CaptureRingBuffer) {
        let chunkFrames: AVAudioFrameCount = 1024
        let format = file.processingFormat
        guard let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: chunkFrames) else {
            isRunning = false
            return
        }

        while !stopRequested {
            do {
                buffer.frameLength = 0
                try file.read(into: buffer, frameCount: chunkFrames)
            } catch {
                break
            }
            if buffer.frameLength == 0 {
                if loops {
                    file.framePosition = 0
                    continue
                }
                break
            }

            // Interleave to Float32 for ring buffer.
            // AVAudioFile in standard format gives non-interleaved channelData[ch][frame].
            let frameCount = Int(buffer.frameLength)
            let channelCount = Int(format.channelCount)

            var interleaved = [Float](repeating: 0, count: frameCount * channelCount)
            if let channels = buffer.floatChannelData {
                for f in 0..<frameCount {
                    for ch in 0..<channelCount {
                        interleaved[f * channelCount + ch] = channels[ch][f]
                    }
                }
            }

            // Write to ring buffer; if it's full, briefly back off so the
            // render thread can drain. This is a producer-side throttle.
            interleaved.withUnsafeBufferPointer { ptr in
                guard let base = ptr.baseAddress else { return }
                var written = 0
                while written < frameCount && !stopRequested {
                    let n = ringBuffer.write(samples: base.advanced(by: written * channelCount),
                                             frameCount: frameCount - written)
                    written += n
                    if written < frameCount {
                        // Back off ~1 buffer worth at the file's sample rate.
                        let backoffSec = Double(chunkFrames) / format.sampleRate * 0.5
                        Thread.sleep(forTimeInterval: backoffSec)
                    }
                }
            }
        }

        isRunning = false
    }
}
