import SwiftUI
import UniformTypeIdentifiers
import AppKit

// MARK: - Design tokens

enum Design {
    static let zoneNames = ["Head", "Heart", "Belly", "Root", "Feet"]
    // Monochrome grayscale — exact match to prototype-v1.html
    // Head #f0f0f0 → Heart #b8b8b8 → Belly #7a7a7a → Root #3a3a3a → Feet #0d0d0d
    static let zoneColors: [Color] = [
        Color(white: 0.941),  // Head  #f0f0f0
        Color(white: 0.722),  // Heart #b8b8b8
        Color(white: 0.478),  // Belly #7a7a7a
        Color(white: 0.227),  // Root  #3a3a3a
        Color(white: 0.051),  // Feet  #0d0d0d
    ]

    // Equal-width 5 rings
    static let octRadii: [CGFloat] = [340, 272, 204, 136, 68]
    static let octVertices = 8
    static let apothem: CGFloat = cos(.pi / CGFloat(octVertices))

    static let labelPrimary    = Color(white: 1.0)
    static let labelSecondary  = Color(white: 1.0).opacity(0.62)
    static let labelTertiary   = Color(white: 1.0).opacity(0.36)
    static let labelQuaternary = Color(white: 1.0).opacity(0.18)

    static let hairline = Color.white.opacity(0.07)
    static let systemGreen = Color(red: 0.20, green: 0.78, blue: 0.35)
    static let systemRed   = Color(red: 1.00, green: 0.27, blue: 0.23)
    static let systemYellow = Color(red: 1.00, green: 0.84, blue: 0.04)

    static let spring = Animation.spring(response: 0.42, dampingFraction: 0.82)
}

// MARK: - ContentView (minimal Apple-Music-style)

public struct ContentView: View {
    @EnvironmentObject var appState: AppState
    @State private var showFileImporter = false
    @State private var snapshot: MeterStore.Snapshot = MeterStore().snapshot()
    @State private var sourceSnap = SourceAnalyzer.Snapshot(
        waveform: Array(repeating: 0, count: SourceAnalyzer.waveformPoints),
        spectrum: Array(repeating: 0, count: SourceAnalyzer.spectrumBins)
    )

    public init() {}

    public var body: some View {
        ZStack {
            // Backdrop — true black + soft radial wash for depth
            Color.black.ignoresSafeArea()
            RadialGradient(colors: [Color(white: 0.08), .black],
                          center: .center, startRadius: 100, endRadius: 800)
                .ignoresSafeArea()

            // Main content
            VStack(spacing: 0) {
                topBar
                Divider().background(Design.hairline)

                // The octagon dominates. Everything else lives in negative space.
                ZStack {
                    PondView(snapshot: snapshot, preset: appState.preset)
                        .padding(48)
                        .opacity(appState.needsScreenRecording ? 0.18 : 1.0)

                    if appState.needsScreenRecording {
                        GrantAccessCard(grant: { appState.requestScreenRecordingThenListen() },
                                        openSettings: { appState.openSystemSettingsForScreenRecording() })
                            .transition(.opacity)
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .animation(Design.spring, value: appState.needsScreenRecording)

                nowPlayingLine
                presetChips
                intensityRow

                if appState.showDetails {
                    Divider().background(Design.hairline).padding(.top, 12)
                    DetailRail(snapshot: snapshot)
                        .environmentObject(appState)
                        .transition(.move(edge: .bottom).combined(with: .opacity))
                }
            }
        }
        .preferredColorScheme(.dark)
        .frame(minWidth: 980, minHeight: 760)
        .onChange(of: appState.requestOpenFile) { _, new in
            if new { showFileImporter = true; appState.requestOpenFile = false }
        }
        .fileImporter(isPresented: $showFileImporter,
                      allowedContentTypes: [.audio, .mp3, .mpeg4Audio, .wav, .aiff],
                      allowsMultipleSelection: false) { result in
            if case .success(let urls) = result, let url = urls.first {
                appState.playFile(url)
            }
        }
        .modifier(MeterRefresh(meterStore: appState.engine.meterStore,
                               analyzer: appState.engine.sourceAnalyzer,
                               meterSnap: $snapshot,
                               sourceSnap: $sourceSnap))
        .background(
            Group {
                Button("") {
                    if case .none = appState.source { appState.autoStartListening() }
                    else { appState.stopSource() }
                }
                .keyboardShortcut(.space, modifiers: [])
                .opacity(0)
            }
        )
    }

    // MARK: Top bar — minimal

    @ViewBuilder
    private var topBar: some View {
        HStack(spacing: 12) {
            // Brand mark — status dot + wordmark
            HStack(spacing: 9) {
                Circle()
                    .fill(isPlaying ? Design.systemGreen : Design.labelTertiary)
                    .frame(width: 7, height: 7)
                    .shadow(color: isPlaying ? Design.systemGreen.opacity(0.7) : .clear, radius: 6)
                    .animation(Design.spring, value: isPlaying)
                Text("SoundTemple")
                    .font(.system(size: 14, weight: .semibold))
                    .tracking(-0.2)
                    .foregroundStyle(Design.labelPrimary)
            }
            .padding(.leading, 4)

            Spacer()

            // Stop / Play toggle
            Button {
                if isPlaying { appState.stopSource() }
                else { appState.autoStartListening() }
            } label: {
                Image(systemName: isPlaying ? "stop.fill" : "play.fill")
                    .font(.system(size: 11, weight: .bold))
                    .frame(width: 28, height: 28)
                    .foregroundStyle(isPlaying ? .white : Design.labelPrimary)
                    .background(
                        Circle().fill(isPlaying ? Design.systemRed.opacity(0.85) : Color.white.opacity(0.08))
                    )
            }
            .buttonStyle(.plain)
            .help(isPlaying ? "Stop" : "Start listening (Space)")

            // Overflow menu — output device, file picker, details toggle
            Menu {
                Section("Source") {
                    Button { appState.autoStartListening() } label: { Label("Listen to system audio", systemImage: "waveform.and.mic") }
                    Button { showFileImporter = true } label: { Label("Open audio file…", systemImage: "doc") }
                    Button { appState.playTestTone() } label: { Label("Test tone", systemImage: "waveform") }
                }
                Section("Output") {
                    ForEach(appState.outputDevices, id: \.uid) { dev in
                        Button("\(dev.name) — \(dev.outputChannelCount) ch") {
                            appState.bindDevice(uid: dev.uid)
                        }
                    }
                    Button("System default") { appState.bindDevice(uid: nil) }
                }
                Divider()
                Toggle(isOn: $appState.showDetails) {
                    Label("Show per-zone controls", systemImage: "slider.horizontal.3")
                }
            } label: {
                Image(systemName: "ellipsis")
                    .font(.system(size: 14, weight: .semibold))
                    .frame(width: 28, height: 28)
                    .foregroundStyle(Design.labelSecondary)
                    .background(Circle().fill(Color.white.opacity(0.05)))
            }
            .menuStyle(.borderlessButton)
            .menuIndicator(.hidden)
        }
        .padding(.horizontal, 18)
        .frame(height: 50)
        .background(VisualEffectBackground(material: .titlebar, blendingMode: .behindWindow))
    }

    private var isPlaying: Bool {
        if case .none = appState.source { return false }
        return true
    }

    // MARK: Now playing line

    @ViewBuilder
    private var nowPlayingLine: some View {
        Text(nowPlayingText)
            .font(.system(size: 12, weight: .medium))
            .tracking(0.3)
            .foregroundStyle(Design.labelTertiary)
            .frame(maxWidth: .infinity)
            .padding(.top, 4)
            .padding(.bottom, 16)
    }

    private var nowPlayingText: String {
        switch appState.source {
        case .none:        return "Press play, or hit Space"
        case .systemAudio: return "Listening · system audio"
        case .testTone:    return "Test tone · 110 Hz + noise"
        case .file(let u): return "Playing · \(u.deletingPathExtension().lastPathComponent)"
        }
    }

    // MARK: Preset chips

    @ViewBuilder
    private var presetChips: some View {
        HStack(spacing: 10) {
            ForEach(SessionPreset.allCases) { p in
                PresetChip(preset: p, active: appState.preset == p) {
                    withAnimation(Design.spring) { appState.preset = p }
                }
            }
        }
        .padding(.horizontal, 24)
        .padding(.bottom, 18)
    }

    // MARK: Intensity row

    @ViewBuilder
    private var intensityRow: some View {
        HStack(spacing: 10) {
            Image(systemName: "speaker.wave.1")
                .font(.system(size: 10))
                .foregroundStyle(Design.labelTertiary)
            Slider(value: Binding(
                get: { Double(appState.intensity) },
                set: { appState.intensity = Float($0) }
            ), in: 0...1)
            .controlSize(.small)
            .frame(width: 240)
            Image(systemName: "speaker.wave.3.fill")
                .font(.system(size: 10))
                .foregroundStyle(Design.labelSecondary)
        }
        .frame(maxWidth: .infinity)
        .padding(.bottom, 22)
    }
}

// MARK: - Preset chip

struct PresetChip: View {
    let preset: SessionPreset
    let active: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 8) {
                Image(systemName: preset.icon)
                    .font(.system(size: 12))
                Text(preset.title)
                    .font(.system(size: 13, weight: .medium))
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 9)
            .foregroundStyle(active ? Color.black : Design.labelPrimary)
            .background(
                Capsule().fill(active ? Color.white.opacity(0.94) : Color.white.opacity(0.07))
            )
            .overlay(
                Capsule()
                    .stroke(active ? Color.clear : Color.white.opacity(0.05), lineWidth: 1)
            )
        }
        .buttonStyle(.plain)
        .help(preset.subtitle)
    }
}

// MARK: - Grant Access card (TCC)

struct GrantAccessCard: View {
    let grant: () -> Void
    let openSettings: () -> Void
    var body: some View {
        VStack(spacing: 18) {
            Image(systemName: "lock.fill")
                .font(.system(size: 36, weight: .ultraLight))
                .foregroundStyle(Design.labelSecondary)
            Text("Allow SoundTemple to listen")
                .font(.system(size: 22, weight: .semibold))
                .tracking(-0.4)
                .foregroundStyle(Design.labelPrimary)
            Text("To route system audio (Spotify, Apple Music, YouTube) into the bed, grant Screen Recording access in System Settings.")
                .font(.system(size: 13))
                .foregroundStyle(Design.labelSecondary)
                .frame(maxWidth: 460)
                .multilineTextAlignment(.center)
            HStack(spacing: 10) {
                Button(action: grant) {
                    Text("Grant access")
                        .font(.system(size: 13, weight: .semibold))
                        .padding(.horizontal, 20).padding(.vertical, 10)
                        .foregroundStyle(.black)
                        .background(Capsule().fill(Color.white.opacity(0.94)))
                }
                .buttonStyle(.plain)
                Button(action: openSettings) {
                    Text("Open System Settings")
                        .font(.system(size: 13))
                        .padding(.horizontal, 20).padding(.vertical, 10)
                        .foregroundStyle(Design.labelPrimary)
                        .background(Capsule().fill(Color.white.opacity(0.08)))
                }
                .buttonStyle(.plain)
            }
            .padding(.top, 4)
        }
        .padding(36)
        .background(
            RoundedRectangle(cornerRadius: 18)
                .fill(.regularMaterial)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 18)
                .stroke(Color.white.opacity(0.10), lineWidth: 1)
        )
        .shadow(color: .black.opacity(0.5), radius: 30, y: 10)
    }
}

// MARK: - Envelope follower (ADSR-shaped pulse)
// Reference type so its mutable state survives across SwiftUI re-renders
// without tripping value-type COW. One instance per PondView lifetime.
final class EnvelopeFollower {
    var values: [Double] = Array(repeating: 0, count: 5)
    func tick(targets: [Float], attackK: Double, releaseK: Double) -> [Double] {
        for z in 0..<min(5, targets.count) {
            let target = Double(targets[z])
            let cur = values[z]
            let k = target > cur ? attackK : releaseK
            values[z] = cur + (target - cur) * k
        }
        return values
    }
}

// MARK: - PondView — the centerpiece

struct PondView: View {
    let snapshot: MeterStore.Snapshot
    let preset: SessionPreset

    private let radii = Design.octRadii
    private let zoneColors = Design.zoneColors
    @State private var envelope = EnvelopeFollower()

    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 60.0)) { context in
            Canvas { ctx, size in
                ctx.translateBy(x: size.width / 2, y: size.height / 2)

                let t = context.date.timeIntervalSinceReferenceDate
                let breathe = 1 + sin(t * 0.7) * 0.006

                // ---- Envelope-smooth per-zone audio level ----
                // Raw RMS jitters; ADSR-shaped envelope makes the rings BREATHE.
                // Each preset defines its own attack/release coefficients.
                let env = preset.envelope
                let rawTargets: [Float] = (0..<5).map {
                    min(1.0, Float(snapshot.zoneRMS($0)) * 4.0)
                }
                let smoothed = envelope.tick(targets: rawTargets,
                                             attackK: env.attackK,
                                             releaseK: env.releaseK)

                // Aggregate level (used to drive ripple intensity)
                let avgLevel = min(1.0, smoothed.reduce(0, +) / 4.0)

                // 1. Concentric ring bands at low resting opacity.
                for z in 0..<5 {
                    let outer = radii[z]
                    let inner = z < 4 ? radii[z + 1] : 0
                    let pulse = CGFloat(smoothed[z])
                    let baseOpacity: Double = 0.22
                    let opacity = baseOpacity + Double(pulse) * (1 - baseOpacity)
                    let baseColor = zoneColors[z]

                    let bandPath = ringPath(outer: outer * breathe, inner: inner * breathe)
                    ctx.fill(bandPath, with: .color(baseColor.opacity(opacity)))

                    if pulse > 0.04 {
                        ctx.drawLayer { layer in
                            layer.addFilter(.shadow(color: baseColor.opacity(0.55),
                                                    radius: 6 + 28 * pulse))
                            layer.stroke(octagonPath(radius: outer * breathe),
                                         with: .color(baseColor.opacity(0.45)),
                                         lineWidth: 1.2)
                        }
                    }
                }

                // 2. Transducer dots — 32 outer + 1 center.
                let dotFill: [Color] = [
                    Color(white: 0.10), Color(white: 0.05),
                    Color(white: 0.94), Color(white: 0.94),
                ]
                for z in 0..<4 {
                    let outer = radii[z]
                    let inner = radii[z + 1]
                    let rMid = ((outer + inner) / 2) * Design.apothem
                    let pulse = CGFloat(smoothed[z])
                    let scale = 1 + pulse * 0.7
                    let dotR: CGFloat = 11 * scale
                    let dotOpacity: Double = 0.42 + Double(pulse) * 0.58
                    for i in 0..<Design.octVertices {
                        let a = -CGFloat.pi / 2 + CGFloat(i) * (2 * .pi / CGFloat(Design.octVertices))
                        let cx = cos(a) * rMid
                        let cy = sin(a) * rMid
                        let rect = CGRect(x: cx - dotR, y: cy - dotR, width: dotR * 2, height: dotR * 2)
                        let p = Path(ellipseIn: rect)
                        ctx.fill(p, with: .color(dotFill[z].opacity(dotOpacity)))
                    }
                }
                let feetPulse = CGFloat(smoothed[4])
                let feetR: CGFloat = 22 * (1 + feetPulse * 0.5)
                let feetRect = CGRect(x: -feetR, y: -feetR, width: feetR * 2, height: feetR * 2)
                ctx.fill(Path(ellipseIn: feetRect),
                         with: .color(Color.white.opacity(0.50 + Double(feetPulse) * 0.50)))

                // 3. Pond ripples — animated octagons sweeping through space.
                //    Direction is preset-driven. Audio level modulates intensity.
                let ringsCount = 3
                let cycle = preset.rippleCycle
                let center: CGFloat = radii[4]
                let edge: CGFloat = radii[0]
                let span = edge - center
                for ringIdx in 0..<ringsCount {
                    // Each "ring" is a phase-offset ripple.
                    let phaseOffset = Double(ringIdx) / Double(ringsCount)
                    var phase = ((t / cycle) + phaseOffset).truncatingRemainder(dividingBy: 1.0)
                    if phase < 0 { phase += 1 }

                    let r: CGFloat
                    let alphaBase: Double
                    switch preset.rippleDirection {
                    case .outward:
                        r = center + span * CGFloat(phase)
                        alphaBase = (1 - phase) * 0.85
                    case .inward:
                        r = edge - span * CGFloat(phase)
                        alphaBase = (1 - phase) * 0.85
                    case .bouncing:
                        let p2 = phase < 0.5 ? phase * 2 : (1 - phase) * 2
                        r = center + span * CGFloat(p2)
                        alphaBase = sin(phase * .pi) * 0.85
                    case .pulse:
                        // Concentric pulse — multiple radii lit simultaneously.
                        let p2 = sin(phase * 2 * .pi)
                        r = center + span * CGFloat(0.5 + Double(p2) * 0.4)
                        alphaBase = (1 - abs(Double(p2))) * 0.55
                    }
                    let alpha = alphaBase * (0.30 + avgLevel * 0.70)
                    let lineWidth: CGFloat = 1.4 + CGFloat(avgLevel) * 1.6
                    let color = Color.white.opacity(alpha)
                    ctx.stroke(octagonPath(radius: r * breathe), with: .color(color),
                               lineWidth: lineWidth)
                }
            }
        }
        .aspectRatio(1, contentMode: .fit)
    }

    private func octagonPath(radius: CGFloat) -> Path {
        var path = Path()
        let angOffset = -CGFloat.pi / 2 - CGFloat.pi / CGFloat(Design.octVertices)
        for i in 0..<Design.octVertices {
            let a = angOffset + CGFloat(i) * (2 * .pi / CGFloat(Design.octVertices))
            let p = CGPoint(x: cos(a) * radius, y: sin(a) * radius)
            if i == 0 { path.move(to: p) } else { path.addLine(to: p) }
        }
        path.closeSubpath()
        return path
    }

    private func ringPath(outer: CGFloat, inner: CGFloat) -> Path {
        var path = octagonPath(radius: outer)
        if inner > 0 { path.addPath(octagonPath(radius: inner)) }
        return path
    }
}

// MARK: - Detail rail (per-zone power-user controls — hidden by default)

struct DetailRail: View {
    @EnvironmentObject var appState: AppState
    let snapshot: MeterStore.Snapshot

    var body: some View {
        HStack(spacing: 12) {
            ForEach(0..<5, id: \.self) { z in
                VStack(spacing: 8) {
                    Capsule().fill(Design.zoneColors[z]).frame(width: 32, height: 3)
                    Text(Design.zoneNames[z])
                        .font(.system(size: 11, weight: .medium))
                        .foregroundStyle(Design.labelPrimary)
                    HStack(spacing: 6) {
                        meterBar(for: z).frame(width: 4)
                        VerticalSlider(value: Binding(
                            get: { Double(appState.zoneGains[z]) },
                            set: { appState.setZoneGain(z, Float($0)) }
                        ), in: 0...1)
                        .frame(width: 22)
                    }
                    .frame(height: 110)
                    HStack(spacing: 4) {
                        smallPill("M", active: appState.zoneMutes[z],
                                  on: Design.systemRed.opacity(0.85)) { appState.toggleZoneMute(z) }
                        smallPill("ø", active: appState.zonePolarity[z],
                                  on: Design.systemYellow.opacity(0.92)) { appState.toggleZonePolarity(z) }
                    }
                }
                .frame(maxWidth: .infinity)
            }
        }
        .padding(.horizontal, 28)
        .padding(.vertical, 14)
    }

    private func meterBar(for z: Int) -> some View {
        GeometryReader { geo in
            ZStack(alignment: .bottom) {
                Capsule().fill(Color.white.opacity(0.06))
                let lvl = max(0, min(1, CGFloat(snapshot.zoneRMS(z)) * 4))
                Capsule()
                    .fill(Design.zoneColors[z].opacity(0.85))
                    .frame(height: geo.size.height * lvl)
            }
        }
    }

    @ViewBuilder
    private func smallPill(_ s: String, active: Bool, on color: Color, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(s)
                .font(.system(size: 10, weight: .semibold))
                .frame(width: 26, height: 22)
                .foregroundStyle(active ? .white : Design.labelSecondary)
                .background(Capsule().fill(active ? color : Color.white.opacity(0.06)))
        }
        .buttonStyle(.plain)
    }
}

// MARK: - MeterRefresh (60 Hz tick)

struct MeterRefresh: ViewModifier {
    let meterStore: MeterStore
    let analyzer: SourceAnalyzer
    @Binding var meterSnap: MeterStore.Snapshot
    @Binding var sourceSnap: SourceAnalyzer.Snapshot
    @State private var timer: Timer?
    func body(content: Content) -> some View {
        content
            .onAppear {
                timer = Timer.scheduledTimer(withTimeInterval: 1.0/60.0, repeats: true) { _ in
                    meterSnap = meterStore.snapshot()
                    meterStore.decayPeaks()
                    sourceSnap = analyzer.snapshot()
                }
            }
            .onDisappear { timer?.invalidate(); timer = nil }
    }
}
