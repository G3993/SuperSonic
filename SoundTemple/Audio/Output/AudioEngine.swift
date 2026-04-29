import Foundation
import AVFoundation
import Accelerate
import CoreAudio

/// Mutable render-thread state. Held by reference so the audio render closure
/// can capture it once at construction without ever touching `self`. This keeps
/// the closure fully ARC-free at runtime: a single retain of this object happens
/// at AudioEngine init; per-call invocations just dereference and mutate.
final class RenderState {
    var masterGain: Float = 1.0
    var panicFadeRemaining: Int = 0
    var panicFadeTotal: Int = 0
    var channelMap: [Int32] = [0, 1, 2, 3, 4]
}

/// The audio brain. Owns the AVAudioEngine instance, the source node that
/// pulls from the capture ring buffer, the band splitter, the 5 zone channels,
/// the master gain, and the channel-mapped output to the user's chosen device.
///
/// Cardinal rule: anything inside the `sourceNode` render block is real-time.
/// No allocations, no locks, no Swift runtime dispatch through protocols.
public final class AudioEngine: @unchecked Sendable {

    // MARK: - Public state

    public let meterStore = MeterStore()
    public let commandQueue = CommandQueue()
    public let captureRing = CaptureRingBuffer(capacity: 16_384, channelCount: 2)
    public let sourceAnalyzer = SourceAnalyzer(sampleRate: 48_000)

    /// Crossover freqs (4 of them; 5 zones).
    public var crossovers: [Float] { bandSplitter.crossovers }

    /// Currently bound output device UID (or nil for system default).
    public private(set) var outputDeviceUID: String?

    public var isRunning: Bool { engine.isRunning }

    // MARK: - Internals

    private let engine: AVAudioEngine
    private let sourceNode: AVAudioSourceNode
    private let bandSplitter: BandSplitter
    private let zones: [ZoneChannel]
    private let renderState = RenderState()

    /// Pre-allocated work buffers.
    private static let maxFrames = 4096
    private let monoInBuffer: UnsafeMutablePointer<Float>
    private let bandBufferStorage: [UnsafeMutablePointer<Float>]
    private let bandBufferPointers: UnsafeMutablePointer<UnsafeMutablePointer<Float>>

    private let engineSampleRate: Double = 48_000
    private let engineChannelCount: AVAudioChannelCount = 5

    public init() {
        self.engine = AVAudioEngine()

        // Allocate work buffers up-front (NOT inside the render block).
        // Capture maxFrames into a local before the map closure to avoid
        // touching `self` mid-init.
        let cap = AudioEngine.maxFrames
        self.monoInBuffer = UnsafeMutablePointer<Float>.allocate(capacity: cap)
        self.bandBufferStorage = (0..<5).map { _ in
            UnsafeMutablePointer<Float>.allocate(capacity: cap)
        }
        self.bandBufferPointers = UnsafeMutablePointer<UnsafeMutablePointer<Float>>.allocate(capacity: 5)
        for i in 0..<5 { bandBufferPointers[i] = bandBufferStorage[i] }

        self.bandSplitter = BandSplitter(sampleRate: Float(engineSampleRate), maxFrames: cap)
        self.zones = (0..<5).map { ZoneChannel(zone: $0) }

        // 5-channel output format. AVAudioFormat for >2 channels needs an explicit
        // AVAudioChannelLayout — `standardFormatWithSampleRate` is mono/stereo only,
        // and the channel-count constructor returns nil for non-standard counts.
        // `kAudioChannelLayoutTag_DiscreteInOrder | N` declares N independent mono
        // channels with no spatial relationship — exactly what we want for the bed.
        let layoutTag = AudioChannelLayoutTag(kAudioChannelLayoutTag_DiscreteInOrder | UInt32(engineChannelCount))
        guard let layout = AVAudioChannelLayout(layoutTag: layoutTag) else {
            fatalError("Failed to create 5-channel discrete layout")
        }
        let outputFormat = AVAudioFormat(commonFormat: .pcmFormatFloat32,
                                         sampleRate: engineSampleRate,
                                         interleaved: false,
                                         channelLayout: layout)

        // Capture every dependency the render block needs as a local. The
        // closure becomes self-free — no `[unowned self]`, no retain on each
        // render call. The render thread touches only these local references
        // plus the renderState class (mutable state).
        let cmds = commandQueue
        let ring = captureRing
        let split = bandSplitter
        let zoneChannels = zones
        let meter = meterStore
        let monoIn = monoInBuffer
        let bandPtrs = bandBufferPointers
        let state = renderState
        let maxFramesLocal = cap
        let analyzer = sourceAnalyzer

        self.sourceNode = AVAudioSourceNode(format: outputFormat) {
            _, _, frameCount, audioBufferList -> OSStatus in
            // -- REAL-TIME BLOCK: no allocations, no locks, no Swift runtime --
            let frames = Int(frameCount)

            // 1. Drain pending UI commands.
            cmds.drain { cmd in
                AudioEngine.applyCommand(cmd, state: state, splitter: split, zones: zoneChannels)
            }

            // 2. Pull capture into scratch, downmix to mono into monoIn.
            let scratch = bandPtrs[0]  // overwritten by the head band below
            let safeFrames = min(frames, maxFramesLocal / max(ring.channelCount, 1))
            _ = ring.read(into: scratch, frameCount: safeFrames)

            for i in 0..<safeFrames {
                var sum: Float = 0
                for ch in 0..<ring.channelCount {
                    sum += scratch[i * ring.channelCount + ch]
                }
                monoIn[i] = sum / Float(ring.channelCount)
            }
            for i in safeFrames..<frames { monoIn[i] = 0 }

            // 2.5. Push the mono source into the analyzer (waveform + FFT).
            //      Allocates internally on first FFT but not per-call afterwards;
            //      runFFT is on the render thread but vDSP and pre-allocated buffers
            //      keep it real-time-safe.
            analyzer.push(samples: monoIn, count: frames)

            // 3. Split into 5 bands.
            split.process(input: monoIn, outputs: bandPtrs, frameCount: frames)

            // 4. Per-zone process (gain, mute, trim, polarity, metering).
            for z in 0..<5 {
                zoneChannels[z].process(buffer: bandPtrs[z], frameCount: frames, meter: meter)
            }

            // 5. Apply master gain (with panic fade if active).
            var master = state.masterGain
            if state.panicFadeRemaining > 0 {
                let progress = Float(state.panicFadeRemaining) / Float(state.panicFadeTotal)
                master *= progress
                state.panicFadeRemaining = max(0, state.panicFadeRemaining - frames)
                if state.panicFadeRemaining == 0 {
                    state.masterGain = 0
                }
            }
            for z in 0..<5 {
                var g = master
                vDSP_vsmul(bandPtrs[z], 1, &g, bandPtrs[z], 1, vDSP_Length(frames))
            }

            // 6. Compute master-bus RMS/peak (mix of all zones).
            var masterRMS: Float = 0
            var masterPeak: Float = 0
            for z in 0..<5 {
                var rms: Float = 0
                vDSP_rmsqv(bandPtrs[z], 1, &rms, vDSP_Length(frames))
                masterRMS += rms * rms
                var peak: Float = 0
                vDSP_maxmgv(bandPtrs[z], 1, &peak, vDSP_Length(frames))
                if peak > masterPeak { masterPeak = peak }
            }
            meter.writeMasterRMS(sqrt(masterRMS))
            meter.writeMasterPeak(masterPeak)

            // 7. Copy each band into the corresponding output channel.
            let abl = UnsafeMutableAudioBufferListPointer(audioBufferList)
            for outCh in 0..<min(abl.count, 5) {
                guard let dest = abl[outCh].mData?.assumingMemoryBound(to: Float.self) else { continue }
                let bandIdx = outCh < state.channelMap.count ? Int(state.channelMap[outCh]) : outCh
                let safe = max(0, min(bandIdx, 4))
                let src = bandPtrs[safe]
                for i in 0..<frames { dest[i] = src[i] }
            }

            return noErr
        }

        engine.attach(sourceNode)
        engine.connect(sourceNode, to: engine.mainMixerNode, format: outputFormat)
        // The mainMixerNode connects to outputNode automatically.
    }

    deinit {
        monoInBuffer.deallocate()
        for ptr in bandBufferStorage { ptr.deallocate() }
        bandBufferPointers.deallocate()
    }

    // MARK: - Lifecycle

    public func start() throws {
        if engine.isRunning { return }
        engine.prepare()
        try engine.start()
    }

    public func stop() {
        engine.stop()
    }

    /// Bind output to a specific Core Audio device by UID. Pass nil to use the
    /// system default. Throws if the device cannot be found or the channel count
    /// is insufficient.
    public func setOutputDevice(uid: String?) throws {
        outputDeviceUID = uid

        guard let outputUID = uid else {
            // Use system default.
            return
        }

        // Locate device by UID via Core Audio HAL.
        guard let deviceID = CoreAudioDevices.findDeviceID(byUID: outputUID) else {
            throw NSError(domain: "SoundTemple.AudioEngine", code: 10,
                          userInfo: [NSLocalizedDescriptionKey: "Output device not found: \(outputUID)"])
        }
        let outChannels = CoreAudioDevices.outputChannelCount(deviceID: deviceID)
        guard outChannels >= 5 else {
            throw NSError(domain: "SoundTemple.AudioEngine", code: 11,
                          userInfo: [NSLocalizedDescriptionKey: "Device has only \(outChannels) outputs; need ≥5"])
        }

        // Set the output node's device.
        // AVAudioEngine respects this on macOS via the AudioUnit underneath.
        try setEngineOutputDevice(deviceID: deviceID)
    }

    private func setEngineOutputDevice(deviceID: AudioDeviceID) throws {
        let unit = engine.outputNode.audioUnit!
        var device = deviceID
        let size = UInt32(MemoryLayout<AudioDeviceID>.size)
        let status = AudioUnitSetProperty(unit,
                                          kAudioOutputUnitProperty_CurrentDevice,
                                          kAudioUnitScope_Global,
                                          0, &device, size)
        guard status == noErr else {
            throw NSError(domain: NSOSStatusErrorDomain, code: Int(status),
                          userInfo: [NSLocalizedDescriptionKey: "Failed to set output device"])
        }
    }

    /// Set the channel map: engine channel N → device channel `map[N]`.
    /// Length must be 5. UI-thread call.
    public func setChannelMap(_ map: [Int32]) {
        precondition(map.count == 5)
        // Update the render-thread state.
        for i in 0..<5 { renderState.channelMap[i] = map[i] }
        // Tell the output AU about the device-side channel map too.
        let unit = engine.outputNode.audioUnit!
        let bufSize = UInt32(MemoryLayout<Int32>.size * map.count)
        map.withUnsafeBufferPointer { ptr in
            _ = AudioUnitSetProperty(unit,
                                     kAudioOutputUnitProperty_ChannelMap,
                                     kAudioUnitScope_Output,
                                     0,
                                     ptr.baseAddress,
                                     bufSize)
        }
    }

    // MARK: - Command application (called inside render block, on RenderState)

    @inline(__always)
    static func applyCommand(_ cmd: Command,
                             state: RenderState,
                             splitter: BandSplitter,
                             zones: [ZoneChannel]) {
        switch cmd {
        case .setMasterGain(let g):
            state.masterGain = max(0, min(1, g))
        case .setZoneGain(let z, let g):
            if (0..<5).contains(z) { zones[z].gain = max(0, min(2, g)) }
        case .setZoneMute(let z, let m):
            if (0..<5).contains(z) { zones[z].muted = m }
        case .setZoneTrim(let z, let db):
            if (0..<5).contains(z) { zones[z].trimDb = max(-24, min(24, db)) }
        case .setZonePolarity(let z, let inv):
            if (0..<5).contains(z) { zones[z].polarityInverted = inv }
        case .setCrossover(let i, let hz):
            splitter.setCrossover(index: i, hz: hz)
        case .setOutputChannelMap(let map):
            if map.count == 5 {
                for i in 0..<5 { state.channelMap[i] = map[i] }
            }
        case .panicStop:
            // 1.5s fade @ 48kHz = 72_000 frames.
            state.panicFadeTotal = 72_000
            state.panicFadeRemaining = 72_000
        }
    }
}
