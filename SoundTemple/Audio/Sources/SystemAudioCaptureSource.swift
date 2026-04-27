import Foundation
import AVFoundation
import ScreenCaptureKit

/// Captures system audio (Spotify, YouTube, browser, any process) via
/// ScreenCaptureKit. Requires Screen Recording permission (TCC) granted
/// once via System Settings → Privacy → Screen Recording.
///
/// macOS 13.0+; recommend 14.4+ for stability.
@available(macOS 13.0, *)
public final class SystemAudioCaptureSource: NSObject, CaptureSource, SCStreamDelegate, SCStreamOutput {
    public private(set) var isRunning: Bool = false
    public var sourceSampleRate: Double = 48_000
    public var sourceChannelCount: Int = 2

    private var stream: SCStream?
    private weak var ringBuffer: CaptureRingBuffer?

    public override init() {
        super.init()
    }

    public func start(ringBuffer: CaptureRingBuffer) throws {
        guard !isRunning else { return }
        self.ringBuffer = ringBuffer

        // Set up an SCStream with audio capture only. We pick the main display
        // as a stub content filter (required by API even when capturing only audio).
        Task { @MainActor in
            do {
                let content = try await SCShareableContent.excludingDesktopWindows(false,
                                                                                   onScreenWindowsOnly: true)
                guard let display = content.displays.first else {
                    throw NSError(domain: "SoundTemple.SystemAudioCapture", code: 1,
                                  userInfo: [NSLocalizedDescriptionKey: "No display available"])
                }
                let filter = SCContentFilter(display: display, excludingApplications: [], exceptingWindows: [])
                let config = SCStreamConfiguration()
                config.capturesAudio = true
                config.sampleRate = Int(self.sourceSampleRate)
                config.channelCount = self.sourceChannelCount
                // Minimize video work — we don't use it but the API requires a video stream.
                config.minimumFrameInterval = CMTime(value: 1, timescale: 1)
                config.width = 2
                config.height = 2

                let stream = SCStream(filter: filter, configuration: config, delegate: self)
                try stream.addStreamOutput(self, type: .audio, sampleHandlerQueue: .global(qos: .userInteractive))
                try await stream.startCapture()
                self.stream = stream
                self.isRunning = true
            } catch {
                NSLog("SystemAudioCaptureSource start error: \(error)")
                self.isRunning = false
            }
        }
    }

    public func stop() {
        guard let stream = stream else { return }
        Task {
            try? await stream.stopCapture()
            self.stream = nil
            self.isRunning = false
        }
    }

    // MARK: - SCStreamOutput

    public func stream(_ stream: SCStream,
                       didOutputSampleBuffer sampleBuffer: CMSampleBuffer,
                       of type: SCStreamOutputType) {
        guard type == .audio,
              CMSampleBufferIsValid(sampleBuffer),
              let ring = self.ringBuffer else { return }

        // Pull the AudioBufferList out of the sample buffer.
        var audioBufferList = AudioBufferList()
        var blockBuffer: CMBlockBuffer?
        let status = CMSampleBufferGetAudioBufferListWithRetainedBlockBuffer(
            sampleBuffer,
            bufferListSizeNeededOut: nil,
            bufferListOut: &audioBufferList,
            bufferListSize: MemoryLayout<AudioBufferList>.size,
            blockBufferAllocator: nil,
            blockBufferMemoryAllocator: nil,
            flags: 0,
            blockBufferOut: &blockBuffer
        )
        guard status == noErr else { return }

        let buffers = UnsafeMutableAudioBufferListPointer(&audioBufferList)
        guard let buf = buffers.first,
              let data = buf.mData else { return }

        let bytesPerFrame = Int(buf.mNumberChannels) * MemoryLayout<Float>.size
        let frameCount = Int(buf.mDataByteSize) / bytesPerFrame
        let samples = data.bindMemory(to: Float.self, capacity: frameCount * Int(buf.mNumberChannels))

        // Cap the ring channel count to whatever the source emits.
        // Ring is sized for self.sourceChannelCount; if the source emits more
        // we ignore the extras.
        if Int(buf.mNumberChannels) == ring.channelCount {
            _ = ring.write(samples: samples, frameCount: frameCount)
        } else {
            // Channel-count mismatch — downmix to mono on the fly into a small stack buffer.
            let chs = Int(buf.mNumberChannels)
            var mono = [Float](repeating: 0, count: frameCount)
            for f in 0..<frameCount {
                var sum: Float = 0
                for ch in 0..<chs {
                    sum += samples[f * chs + ch]
                }
                mono[f] = sum / Float(chs)
            }
            mono.withUnsafeBufferPointer { ptr in
                if let base = ptr.baseAddress {
                    _ = ring.write(samples: base, frameCount: frameCount)
                }
            }
        }
    }

    public func stream(_ stream: SCStream, didStopWithError error: Error) {
        NSLog("SystemAudioCaptureSource stopped with error: \(error)")
        isRunning = false
    }

    /// Returns true if Screen Recording permission has been granted.
    /// Call before attempting to start; surface a remediation card if false.
    public static func hasScreenRecordingPermission() -> Bool {
        return CGPreflightScreenCaptureAccess()
    }

    /// Asks macOS to surface the Screen Recording permission prompt.
    @discardableResult
    public static func requestScreenRecordingPermission() -> Bool {
        return CGRequestScreenCaptureAccess()
    }
}
