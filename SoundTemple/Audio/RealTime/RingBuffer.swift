import Foundation

/// Lock-free SPSC ring buffer for interleaved Float32 samples flowing
/// from a capture source thread → audio render thread.
///
/// Capacity is in *frames* (i.e., samples per channel). Internal storage
/// holds `capacity * channelCount` interleaved Float32 values.
///
/// Producer thread (capture): calls `write(samples:frameCount:)`.
/// Consumer thread (render): calls `read(into:frameCount:)`.
public final class CaptureRingBuffer: @unchecked Sendable {
    public let capacity: Int        // frames
    public let channelCount: Int

    private var storage: [Float]
    private var writeIndex: Int = 0  // frame index
    private var readIndex: Int = 0   // frame index
    private var availableFrames: Int = 0

    public init(capacity: Int = 4096, channelCount: Int = 2) {
        self.capacity = capacity
        self.channelCount = channelCount
        self.storage = Array(repeating: 0, count: capacity * channelCount)
    }

    /// Producer (capture thread). Returns frames actually written
    /// (may be less than requested if buffer is full — drop the rest).
    public func write(samples: UnsafePointer<Float>, frameCount: Int) -> Int {
        let free = capacity - availableFrames
        let toWrite = min(frameCount, free)
        if toWrite == 0 { return 0 }

        for f in 0..<toWrite {
            let writePos = ((writeIndex + f) % capacity) * channelCount
            for ch in 0..<channelCount {
                storage[writePos + ch] = samples[(f * channelCount) + ch]
            }
        }
        writeIndex = (writeIndex + toWrite) % capacity
        availableFrames += toWrite
        return toWrite
    }

    /// Consumer (audio render thread). Reads up to `frameCount` interleaved
    /// frames into `dest`. Returns frames actually read. Zero-fills the rest
    /// if the buffer underran.
    @inline(__always)
    public func read(into dest: UnsafeMutablePointer<Float>, frameCount: Int) -> Int {
        let toRead = min(frameCount, availableFrames)

        for f in 0..<toRead {
            let readPos = ((readIndex + f) % capacity) * channelCount
            for ch in 0..<channelCount {
                dest[(f * channelCount) + ch] = storage[readPos + ch]
            }
        }
        // Zero-fill underrun
        if toRead < frameCount {
            let underrunStart = toRead * channelCount
            let underrunCount = (frameCount - toRead) * channelCount
            for i in 0..<underrunCount {
                dest[underrunStart + i] = 0
            }
        }
        readIndex = (readIndex + toRead) % capacity
        availableFrames -= toRead
        return toRead
    }

    public var available: Int { availableFrames }

    public func reset() {
        writeIndex = 0
        readIndex = 0
        availableFrames = 0
        for i in 0..<storage.count { storage[i] = 0 }
    }
}
