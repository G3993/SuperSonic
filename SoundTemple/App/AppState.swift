import Foundation
import AVFoundation
import Combine
import AppKit

@MainActor
public final class AppState: ObservableObject {

    public enum SourceKind: Equatable {
        case none
        case file(URL)
        case systemAudio
        case testTone
    }

    public let engine = AudioEngine()

    @Published public var source: SourceKind = .none
    @Published public var sourceLabel: String = "No source"
    @Published public var outputDevices: [CoreAudioDevices.DeviceInfo] = []
    @Published public var selectedDeviceUID: String? = nil

    @Published public var masterGain: Float = 1.0   // 0..1
    @Published public var zoneGains: [Float] = [1, 1, 1, 1, 1]
    @Published public var zoneMutes: [Bool] = [false, false, false, false, false]
    @Published public var zoneTrims: [Float] = [0, 0, 0, 0, 0]
    @Published public var zonePolarity: [Bool] = [false, false, false, false, false]

    @Published public var crossovers: [Float] = [90, 220, 700, 2500]

    /// Channel map index → device output channel (defaults to 0..4).
    @Published public var channelMap: [Int32] = [0, 1, 2, 3, 4]

    @Published public var requestOpenFile: Bool = false
    @Published public var statusMessage: String = "Idle"

    /// True when ScreenCaptureKit denied us — shows the inline grant card.
    @Published public var needsScreenRecording: Bool = false

    /// Whether the user wants to see the power-user controls (per-zone strips).
    @Published public var showDetails: Bool = false

    /// Active session preset. Setting it applies the preset's zone gain curve
    /// to the engine on the next render quantum.
    @Published public var preset: SessionPreset = .calm {
        didSet { applyPreset(preset) }
    }

    /// Single intensity (0..1) — replaces 5 vertical faders for the kiosk UX.
    /// Multiplies into masterGain.
    @Published public var intensity: Float = 0.85 {
        didSet { setMasterGain(intensity) }
    }

    /// Current meter snapshot, refreshed at 60 Hz by ContentView's TimelineView.
    @Published public var lastSnapshot: MeterStore.Snapshot = MeterStore().snapshot()

    private var currentSource: CaptureSource?
    private var refreshTimer: Timer?

    public init() {
        refreshDevices()
        applyPreset(preset)

        // --auto-test-tone: instant test tone, useful for screenshot iteration
        if ProcessInfo.processInfo.arguments.contains("--auto-test-tone") {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.2) { [weak self] in
                self?.playTestTone()
            }
            return
        }

        // Default behavior: try to start system-audio capture immediately
        // ("Spotify is already playing — just listen and route"). Falls back
        // to the empty state with a Grant Access card if TCC denies.
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) { [weak self] in
            self?.autoStartListening()
        }
    }

    /// Single-shot auto-listen: try system audio if permission is granted, else
    /// surface the grant card. Doesn't request permission proactively (we want
    /// the OS prompt to come from a clear user action, not surprise on launch).
    public func autoStartListening() {
        if SystemAudioCaptureSource.hasScreenRecordingPermission() {
            playSystemAudio()
        } else {
            needsScreenRecording = true
        }
    }

    public func openSystemSettingsForScreenRecording() {
        let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_ScreenCapture")
        if let url { NSWorkspace.shared.open(url) }
    }

    public func requestScreenRecordingThenListen() {
        _ = SystemAudioCaptureSource.requestScreenRecordingPermission()
        // Give the system a beat to register the prompt result, then retry.
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) { [weak self] in
            guard let self = self else { return }
            if SystemAudioCaptureSource.hasScreenRecordingPermission() {
                self.needsScreenRecording = false
                self.playSystemAudio()
            } else {
                self.openSystemSettingsForScreenRecording()
            }
        }
    }

    private func applyPreset(_ p: SessionPreset) {
        let curve = p.zoneGains
        for z in 0..<5 {
            setZoneGain(z, curve[z])
        }
    }

    public func refreshDevices() {
        outputDevices = CoreAudioDevices.outputDevices()
            .sorted { $0.outputChannelCount > $1.outputChannelCount }
    }

    public func bindDevice(uid: String?) {
        selectedDeviceUID = uid
        do {
            try engine.setOutputDevice(uid: uid)
            engine.setChannelMap(channelMap)
            statusMessage = uid.map { "Bound to \($0)" } ?? "Bound to system default"
        } catch {
            statusMessage = "Bind failed: \(error.localizedDescription)"
        }
    }

    public func startEngine() {
        do {
            try engine.start()
            statusMessage = "Engine running"
        } catch {
            statusMessage = "Engine start failed: \(error.localizedDescription)"
        }
    }

    public func stopEngine() {
        engine.stop()
        statusMessage = "Engine stopped"
    }

    // MARK: - Source switching

    public func playFile(_ url: URL) {
        stopSource()
        let f = FileCaptureSource(url: url)
        f.loops = true
        do {
            try f.start(ringBuffer: engine.captureRing)
            source = .file(url)
            sourceLabel = url.lastPathComponent
            currentSource = f
            startEngine()
        } catch {
            statusMessage = "File source failed: \(error.localizedDescription)"
        }
    }

    public func playSystemAudio() {
        stopSource()
        if !SystemAudioCaptureSource.hasScreenRecordingPermission() {
            _ = SystemAudioCaptureSource.requestScreenRecordingPermission()
            statusMessage = "Grant Screen Recording permission, then try again"
            return
        }
        let s = SystemAudioCaptureSource()
        do {
            try s.start(ringBuffer: engine.captureRing)
            source = .systemAudio
            sourceLabel = "System audio"
            currentSource = s
            startEngine()
        } catch {
            statusMessage = "System capture failed: \(error.localizedDescription)"
        }
    }

    public func playTestTone() {
        stopSource()
        let t = TestToneSource()
        do {
            try t.start(ringBuffer: engine.captureRing)
            source = .testTone
            sourceLabel = "Test tone (110 Hz + noise)"
            currentSource = t
            startEngine()
        } catch {
            statusMessage = "Test tone failed: \(error.localizedDescription)"
        }
    }

    public func stopSource() {
        currentSource?.stop()
        currentSource = nil
        source = .none
        sourceLabel = "No source"
        engine.captureRing.reset()
    }

    public func panicStop() {
        _ = engine.commandQueue.enqueue(.panicStop)
        statusMessage = "Panic stop — fading to silence"
    }

    // MARK: - Control plumbing (UI → CommandQueue)

    public func setMasterGain(_ g: Float) {
        masterGain = g
        _ = engine.commandQueue.enqueue(.setMasterGain(g))
    }

    public func setZoneGain(_ z: Int, _ g: Float) {
        zoneGains[z] = g
        _ = engine.commandQueue.enqueue(.setZoneGain(zone: z, gain: g))
    }

    public func toggleZoneMute(_ z: Int) {
        zoneMutes[z].toggle()
        _ = engine.commandQueue.enqueue(.setZoneMute(zone: z, muted: zoneMutes[z]))
    }

    public func setZoneTrim(_ z: Int, _ db: Float) {
        zoneTrims[z] = db
        _ = engine.commandQueue.enqueue(.setZoneTrim(zone: z, db: db))
    }

    public func toggleZonePolarity(_ z: Int) {
        zonePolarity[z].toggle()
        _ = engine.commandQueue.enqueue(.setZonePolarity(zone: z, inverted: zonePolarity[z]))
    }

    public func setCrossover(_ index: Int, _ hz: Float) {
        crossovers[index] = hz
        _ = engine.commandQueue.enqueue(.setCrossover(index: index, hz: hz))
    }

    public func setChannelMap(_ map: [Int32]) {
        guard map.count == 5 else { return }
        channelMap = map
        engine.setChannelMap(map)
        _ = engine.commandQueue.enqueue(.setOutputChannelMap(map))
    }
}
