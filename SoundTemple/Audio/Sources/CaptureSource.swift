import Foundation

/// Source of audio that fills the engine's CaptureRingBuffer.
/// Implementations: FileCaptureSource, ScreenCaptureSource, TestToneSource.
public protocol CaptureSource: AnyObject {
    /// Native sample rate of the source (engine will convert if needed).
    var sourceSampleRate: Double { get }

    /// Number of channels the source produces (engine downmixes to mono).
    var sourceChannelCount: Int { get }

    /// Begin pushing samples into the provided ring buffer.
    func start(ringBuffer: CaptureRingBuffer) throws

    /// Stop pushing samples. Idempotent.
    func stop()

    /// Whether the source is currently running.
    var isRunning: Bool { get }
}
