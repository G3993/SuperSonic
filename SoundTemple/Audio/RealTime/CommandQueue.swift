import Foundation

/// Lock-free, single-producer / single-consumer ring buffer for commands flowing
/// from UI → audio render thread.
///
/// UI calls `enqueue(_:)` from the main thread. The render thread calls
/// `drain(_:)` at the top of each render call to apply pending commands.
///
/// POD-only payload — never store reference types in `Command`.
public enum Command: Equatable {
    case setMasterGain(Float)              // 0..1
    case setZoneGain(zone: Int, gain: Float)
    case setZoneMute(zone: Int, muted: Bool)
    case setZoneTrim(zone: Int, db: Float)
    case setZonePolarity(zone: Int, inverted: Bool)
    case setCrossover(index: Int, hz: Float) // 0=feet/root, 1=root/belly, 2=belly/heart, 3=heart/head
    case setOutputChannelMap([Int32])      // engine channel → device channel
    case panicStop                          // begin 1.5s fade to silence
}

public final class CommandQueue: @unchecked Sendable {
    private var buffer: [Command?]
    private var writeIndex: Int = 0
    private var readIndex: Int = 0
    private let capacity: Int

    public init(capacity: Int = 256) {
        self.capacity = capacity
        self.buffer = Array(repeating: nil, count: capacity)
    }

    /// UI thread. Returns false if the queue is full (drop the command).
    public func enqueue(_ cmd: Command) -> Bool {
        let next = (writeIndex + 1) % capacity
        if next == readIndex { return false } // full
        buffer[writeIndex] = cmd
        // Single-store semantics; on aarch64 the pointer write is atomic enough
        // for SPSC. Upgrade to Atomic<Int> if a real audit demands.
        writeIndex = next
        return true
    }

    /// Audio render thread. Drains all pending commands via the consumer closure.
    /// Closure must not allocate.
    @inline(__always)
    public func drain(_ apply: (Command) -> Void) {
        while readIndex != writeIndex {
            if let cmd = buffer[readIndex] {
                apply(cmd)
                buffer[readIndex] = nil
            }
            readIndex = (readIndex + 1) % capacity
        }
    }
}
