import SwiftUI
import UniformTypeIdentifiers
import AppKit

// MARK: - Design tokens

enum Design {
    static let zoneNames = ["Head", "Heart", "Belly", "Root", "Feet"]
    static let zoneColors: [Color] = [
        Color(white: 0.94),  // Head
        Color(white: 0.72),  // Heart
        Color(white: 0.48),  // Belly
        Color(white: 0.23),  // Root
        Color(white: 0.05),  // Feet
    ]

    // Octagon geometry — equal-width 5 rings (matches the physical bed layout)
    static let octRadii: [CGFloat] = [340, 272, 204, 136, 68]
    static let octVertices = 8
    static let apothem: CGFloat = cos(.pi / CGFloat(octVertices)) // ~0.9239

    // Apple HIG label hierarchy
    static let labelPrimary    = Color(white: 1.0)
    static let labelSecondary  = Color(white: 1.0).opacity(0.60)
    static let labelTertiary   = Color(white: 1.0).opacity(0.30)
    static let labelQuaternary = Color(white: 1.0).opacity(0.18)

    // Hairlines
    static let hairline = Color.white.opacity(0.08)

    // System accents (Apple HIG)
    static let systemGreen    = Color(red: 0.20, green: 0.78, blue: 0.35)
    static let systemRed      = Color(red: 1.00, green: 0.27, blue: 0.23)
    static let systemYellow   = Color(red: 1.00, green: 0.84, blue: 0.04)

    // Crossover frequencies (must mirror BandSplitter defaults)
    static let crossovers: [Float] = [90, 220, 700, 2500]

    // Spacing
    static let topbarHeight: CGFloat = 56
    static let livefeedHeight: CGFloat = 132
    static let railWidth: CGFloat = 460

    // Apple's spring easing
    static let spring = Animation.spring(response: 0.35, dampingFraction: 0.78)
}

// MARK: - ContentView

public struct ContentView: View {
    @EnvironmentObject var appState: AppState
    @State private var showFileImporter = false
    @State private var hoveredRing: Int? = nil
    @State private var selectedRing: Int? = nil
    @State private var snapshot: MeterStore.Snapshot = MeterStore().snapshot()
    @State private var sourceSnap: SourceAnalyzer.Snapshot = SourceAnalyzer.Snapshot(
        waveform: Array(repeating: 0, count: SourceAnalyzer.waveformPoints),
        spectrum: Array(repeating: 0, count: SourceAnalyzer.spectrumBins)
    )

    public init() {}

    public var body: some View {
        ZStack {
            // True-black backdrop
            Color.black.ignoresSafeArea()

            VStack(spacing: 0) {
                topBar
                Divider().background(Design.hairline)

                liveFeedBar
                Divider().background(Design.hairline)

                HStack(spacing: 0) {
                    octagonStage
                        .frame(maxWidth: .infinity, maxHeight: .infinity)

                    Divider().background(Design.hairline)

                    channelRail
                        .frame(width: Design.railWidth)
                        .background(VisualEffectBackground(material: .underWindowBackground,
                                                           blendingMode: .behindWindow))
                }
            }
        }
        .preferredColorScheme(.dark)
        .frame(minWidth: 1200, minHeight: 820)
        .onChange(of: appState.requestOpenFile) { _, new in
            if new { showFileImporter = true; appState.requestOpenFile = false }
        }
        .fileImporter(
            isPresented: $showFileImporter,
            allowedContentTypes: [.audio, .mp3, .mpeg4Audio, .wav, .aiff],
            allowsMultipleSelection: false
        ) { result in
            if case .success(let urls) = result, let url = urls.first {
                appState.playFile(url)
            }
        }
        .modifier(MeterRefresh(meterStore: appState.engine.meterStore,
                               analyzer: appState.engine.sourceAnalyzer,
                               meterSnap: $snapshot,
                               sourceSnap: $sourceSnap))
        .background(
            ZStack {
                ForEach(0..<5) { z in
                    Button("") {
                        appState.toggleZoneMute(z)
                        selectedRing = z
                    }
                    .keyboardShortcut(KeyEquivalent(Character("\(z + 1)")), modifiers: [])
                    .opacity(0)
                }
                Button("") {
                    if appState.source == .none { appState.playSystemAudio() }
                    else { appState.stopSource() }
                }
                .keyboardShortcut(.space, modifiers: [])
                .opacity(0)
            }
        )
    }

    // MARK: Top bar

    @ViewBuilder
    private var topBar: some View {
        HStack(spacing: 14) {
            // Brand
            HStack(spacing: 10) {
                Circle()
                    .fill(appState.source == .none ? Design.labelTertiary : Design.systemGreen)
                    .frame(width: 7, height: 7)
                    .shadow(color: appState.source == .none ? .clear : Design.systemGreen.opacity(0.7), radius: 6)
                    .animation(Design.spring, value: appState.source)
                Text("SoundTemple")
                    .font(.system(size: 14, weight: .semibold))
                    .tracking(-0.2)
                    .foregroundStyle(Design.labelPrimary)
            }
            .padding(.leading, 6)

            Spacer().frame(width: 8)

            sourceMenu
            outputMenu

            Spacer()

            // Master fader
            HStack(spacing: 10) {
                Image(systemName: "speaker.wave.2.fill")
                    .font(.system(size: 11))
                    .foregroundStyle(Design.labelSecondary)
                Slider(value: Binding(
                    get: { Double(appState.masterGain) },
                    set: { appState.setMasterGain(Float($0)) }
                ), in: 0...1)
                .controlSize(.small)
                .frame(width: 160)
                Text(String(format: "%.0f", appState.masterGain * 100))
                    .font(.system(size: 12)).monospacedDigit()
                    .foregroundStyle(Design.labelSecondary)
                    .frame(width: 30, alignment: .trailing)
            }

            Button { appState.panicStop() } label: {
                Text("Stop")
                    .font(.system(size: 12, weight: .semibold))
                    .padding(.horizontal, 14).padding(.vertical, 7)
                    .foregroundStyle(.white)
                    .background(Capsule().fill(Design.systemRed.opacity(0.85)))
            }
            .buttonStyle(.plain)
            .help("Panic stop — fade master to silence in 1.5s")
        }
        .padding(.horizontal, 18)
        .frame(height: Design.topbarHeight)
        .background(VisualEffectBackground(material: .titlebar, blendingMode: .behindWindow))
    }

    @ViewBuilder
    private var sourceMenu: some View {
        Menu {
            Button { showFileImporter = true } label: { Label("Open audio file…", systemImage: "doc") }
            Button { appState.playSystemAudio() } label: { Label("Capture system audio", systemImage: "waveform.and.mic") }
            Button { appState.playTestTone() } label: { Label("Test tone", systemImage: "waveform") }
            Divider()
            Button { appState.stopSource() } label: { Label("Stop source", systemImage: "stop.circle") }
        } label: {
            pillLabel(systemImage: sourceIcon, text: appState.sourceLabel, maxWidth: 240)
        }
        .menuStyle(.borderlessButton)
        .menuIndicator(.hidden)
    }

    private var sourceIcon: String {
        switch appState.source {
        case .none: return "speaker.slash"
        case .file: return "doc"
        case .systemAudio: return "waveform.and.mic"
        case .testTone: return "waveform"
        }
    }

    @ViewBuilder
    private var outputMenu: some View {
        Menu {
            ForEach(appState.outputDevices, id: \.uid) { dev in
                Button("\(dev.name) — \(dev.outputChannelCount) ch") {
                    appState.bindDevice(uid: dev.uid)
                }
            }
            Divider()
            Button("System default") { appState.bindDevice(uid: nil) }
            Button("Refresh") { appState.refreshDevices() }
        } label: {
            pillLabel(systemImage: "rectangle.connected.to.line.below",
                      text: currentDeviceLabel, maxWidth: 280)
        }
        .menuStyle(.borderlessButton)
        .menuIndicator(.hidden)
    }

    private var currentDeviceLabel: String {
        if let uid = appState.selectedDeviceUID,
           let dev = appState.outputDevices.first(where: { $0.uid == uid }) {
            return "\(dev.name) — \(dev.outputChannelCount) ch"
        }
        return "Select output…"
    }

    @ViewBuilder
    private func pillLabel(systemImage: String, text: String, maxWidth: CGFloat) -> some View {
        HStack(spacing: 7) {
            Image(systemName: systemImage).font(.system(size: 11))
            Text(text)
                .font(.system(size: 12))
                .lineLimit(1).truncationMode(.middle)
        }
        .foregroundStyle(Design.labelPrimary)
        .padding(.horizontal, 12).padding(.vertical, 7)
        .frame(maxWidth: maxWidth, alignment: .leading)
        .background(Capsule().fill(Color.white.opacity(0.06)))
    }

    // MARK: Live feed bar (waveform + spectrum)

    @ViewBuilder
    private var liveFeedBar: some View {
        HStack(spacing: 16) {
            // Source label
            VStack(alignment: .leading, spacing: 6) {
                Text("Source")
                    .font(.system(size: 10, weight: .medium))
                    .tracking(0.6)
                    .foregroundStyle(Design.labelTertiary)
                Text(sourceTitleLine)
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(Design.labelPrimary)
                Text(sourceSubLine)
                    .font(.system(size: 11)).monospacedDigit()
                    .foregroundStyle(Design.labelSecondary)
            }
            .frame(width: 220, alignment: .leading)

            // Waveform
            WaveformView(samples: sourceSnap.waveform)
                .frame(maxWidth: .infinity, maxHeight: .infinity)

            // Spectrum analyzer w/ band dividers
            SpectrumView(magnitudes: sourceSnap.spectrum,
                         crossovers: Design.crossovers,
                         sampleRate: 48_000)
                .frame(width: 360, height: 100)
        }
        .padding(.horizontal, 18)
        .padding(.vertical, 12)
        .frame(height: Design.livefeedHeight)
        .background(VisualEffectBackground(material: .headerView, blendingMode: .behindWindow))
    }

    private var sourceTitleLine: String {
        switch appState.source {
        case .none: return "Nothing playing"
        case .file(let url): return url.deletingPathExtension().lastPathComponent
        case .systemAudio: return "System audio"
        case .testTone: return "Test tone"
        }
    }

    private var sourceSubLine: String {
        switch appState.source {
        case .none: return "Pick a source above, or press Space"
        case .systemAudio: return "Live · 48 kHz · captured via ScreenCaptureKit"
        default: return "Live · 48 kHz"
        }
    }

    // MARK: Octagon stage

    @ViewBuilder
    private var octagonStage: some View {
        GeometryReader { geo in
            ZStack {
                RadialGradient(colors: [Color(white: 0.10),
                                        Color(white: 0.03),
                                        .black],
                              center: .center, startRadius: 80, endRadius: 700)
                    .opacity(0.9)

                // Empty-state hero
                if appState.source == .none {
                    EmptyStateHero(playSystemAudio: { appState.playSystemAudio() },
                                   playFile: { showFileImporter = true })
                        .transition(.opacity)
                } else {
                    OctagonView(
                        snapshot: snapshot,
                        hovered: hoveredRing,
                        selected: selectedRing,
                        onHoverRing: { hoveredRing = $0 },
                        onSelectRing: { z in
                            selectedRing = z
                        }
                    )
                    .frame(width: min(geo.size.width, geo.size.height) - 60,
                           height: min(geo.size.width, geo.size.height) - 60)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .transition(.opacity)
                }
            }
            .padding(28)
            .animation(Design.spring, value: appState.source == .none)
        }
    }

    // MARK: Channel rail

    @ViewBuilder
    private var channelRail: some View {
        VStack(spacing: 0) {
            HStack(alignment: .firstTextBaseline) {
                Text("Body zones")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(Design.labelPrimary)
                Spacer()
                Text("5 mono outputs")
                    .font(.system(size: 11))
                    .foregroundStyle(Design.labelTertiary)
            }
            .padding(.horizontal, 22).padding(.top, 16).padding(.bottom, 8)

            HStack(spacing: 0) {
                ForEach(0..<5, id: \.self) { z in
                    if z != 0 {
                        Rectangle().fill(Design.hairline).frame(width: 1).padding(.vertical, 16)
                    }
                    ChannelStrip(zone: z, snapshot: snapshot, selected: selectedRing == z)
                        .environmentObject(appState)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                        .onTapGesture { selectedRing = z }
                }
            }

            HStack {
                Text(appState.statusMessage)
                    .font(.system(size: 11)).foregroundStyle(Design.labelTertiary)
                    .lineLimit(1).truncationMode(.middle)
                Spacer()
                Text("⌘1–5 fire · Space toggles source")
                    .font(.system(size: 10)).foregroundStyle(Design.labelQuaternary)
            }
            .padding(.horizontal, 22).padding(.bottom, 12).padding(.top, 8)
        }
    }
}

// MARK: - Live waveform

struct WaveformView: View {
    let samples: [Float]
    var body: some View {
        GeometryReader { geo in
            Canvas { ctx, size in
                let mid = size.height / 2
                let n = samples.count
                guard n > 1 else { return }
                let dx = size.width / CGFloat(n - 1)
                var path = Path()
                path.move(to: CGPoint(x: 0, y: mid))
                for i in 0..<n {
                    let x = CGFloat(i) * dx
                    let y = mid - CGFloat(samples[i]) * mid * 0.95
                    path.addLine(to: CGPoint(x: x, y: y))
                }
                ctx.stroke(path,
                           with: .color(Design.labelPrimary.opacity(0.85)),
                           lineWidth: 1)
                // baseline
                var base = Path()
                base.move(to: CGPoint(x: 0, y: mid))
                base.addLine(to: CGPoint(x: size.width, y: mid))
                ctx.stroke(base,
                           with: .color(Design.labelQuaternary),
                           style: .init(lineWidth: 0.5, dash: [2, 4]))
            }
        }
    }
}

// MARK: - Spectrum analyzer w/ band dividers

struct SpectrumView: View {
    let magnitudes: [Float]
    let crossovers: [Float]
    let sampleRate: Float

    private let logMin: Float = 20
    private let logMax: Float = 16_000

    var body: some View {
        GeometryReader { geo in
            ZStack(alignment: .bottomLeading) {
                // Bars
                Canvas { ctx, size in
                    let n = magnitudes.count
                    guard n > 0 else { return }
                    let bw = size.width / CGFloat(n)
                    for i in 0..<n {
                        let h = max(2, CGFloat(magnitudes[i]) * size.height)
                        let rect = CGRect(x: CGFloat(i) * bw + 1,
                                          y: size.height - h,
                                          width: bw - 2,
                                          height: h)
                        // Map this bar's center frequency to a zone color.
                        let f0 = pow(2, log2(logMin) + Float(i) * (log2(logMax) - log2(logMin)) / Float(n))
                        let zone = zoneIndex(forFreq: f0)
                        let color = Design.zoneColors[zone].opacity(0.90)
                        ctx.fill(Path(roundedRect: rect, cornerRadius: 1.5),
                                 with: .color(color))
                    }
                }

                // Crossover divider lines
                Canvas { ctx, size in
                    for f in crossovers {
                        let x = freqToX(f, width: size.width)
                        var p = Path()
                        p.move(to: CGPoint(x: x, y: 0))
                        p.addLine(to: CGPoint(x: x, y: size.height))
                        ctx.stroke(p,
                                   with: .color(Design.labelTertiary),
                                   style: .init(lineWidth: 0.5, dash: [3, 3]))
                    }
                }
                .allowsHitTesting(false)

                // Frequency labels along bottom
                HStack(spacing: 0) {
                    ForEach(0..<5, id: \.self) { z in
                        Text(zoneLabel(z))
                            .font(.system(size: 9, weight: .medium))
                            .tracking(0.5)
                            .foregroundStyle(Design.labelTertiary)
                            .frame(maxWidth: .infinity)
                    }
                }
                .padding(.bottom, -16)
            }
        }
    }

    private func zoneLabel(_ z: Int) -> String {
        // Show zone label below the band region.
        switch z {
        case 0: return "FEET <90"
        case 1: return "ROOT 90–220"
        case 2: return "BELLY 220–700"
        case 3: return "HEART 700–2.5k"
        case 4: return "HEAD >2.5k"
        default: return ""
        }
    }

    private func freqToX(_ f: Float, width: CGFloat) -> CGFloat {
        let frac = (log2(f) - log2(logMin)) / (log2(logMax) - log2(logMin))
        return CGFloat(max(0, min(1, frac))) * width
    }

    private func zoneIndex(forFreq f: Float) -> Int {
        // 0=Head, 1=Heart, 2=Belly, 3=Root, 4=Feet
        if f < crossovers[0] { return 4 }      // Feet
        if f < crossovers[1] { return 3 }      // Root
        if f < crossovers[2] { return 2 }      // Belly
        if f < crossovers[3] { return 1 }      // Heart
        return 0                                // Head
    }
}

// MARK: - Empty state hero

struct EmptyStateHero: View {
    let playSystemAudio: () -> Void
    let playFile: () -> Void

    var body: some View {
        VStack(spacing: 18) {
            Image(systemName: "waveform.path")
                .font(.system(size: 48, weight: .ultraLight))
                .foregroundStyle(Design.labelSecondary)

            Text("Play any music. Feel it everywhere.")
                .font(.system(size: 22, weight: .semibold))
                .tracking(-0.4)
                .foregroundStyle(Design.labelPrimary)

            Text("SoundTemple captures whatever's playing on your Mac and distributes it across the bed's five body zones.")
                .font(.system(size: 13))
                .foregroundStyle(Design.labelSecondary)
                .frame(maxWidth: 460)
                .multilineTextAlignment(.center)

            HStack(spacing: 12) {
                Button(action: playSystemAudio) {
                    HStack(spacing: 8) {
                        Image(systemName: "play.fill")
                        Text("Listen to system audio")
                    }
                    .font(.system(size: 13, weight: .semibold))
                    .padding(.horizontal, 18).padding(.vertical, 10)
                    .foregroundStyle(.black)
                    .background(Capsule().fill(Color.white.opacity(0.94)))
                }
                .buttonStyle(.plain)

                Button(action: playFile) {
                    HStack(spacing: 8) {
                        Image(systemName: "doc")
                        Text("Open file…")
                    }
                    .font(.system(size: 13))
                    .padding(.horizontal, 18).padding(.vertical, 10)
                    .foregroundStyle(Design.labelPrimary)
                    .background(Capsule().fill(Color.white.opacity(0.08)))
                }
                .buttonStyle(.plain)
            }
            .padding(.top, 6)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

// MARK: - MeterRefresh — drives both meter + source-analyzer snapshots @ 60 Hz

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

// MARK: - OctagonView (with wave ripples)

struct OctagonView: View {
    let snapshot: MeterStore.Snapshot
    let hovered: Int?
    let selected: Int?
    let onHoverRing: (Int?) -> Void
    let onSelectRing: (Int) -> Void

    @State private var rippleStart: Date = .now

    private let radii = Design.octRadii
    private let zoneColors = Design.zoneColors

    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 60.0)) { context in
            Canvas { ctx, size in
                ctx.translateBy(x: size.width / 2, y: size.height / 2)

                // Concentric ring bands — at REST opacity ~28% so audio pulse
                // has dynamic range to lift toward 100%. (UX-PUNCHLIST P0-5)
                for z in 0..<5 {
                    let outer = radii[z]
                    let inner = z < 4 ? radii[z + 1] : 0
                    let rms = snapshot.zoneRMS(z)
                    let pulse = min(1.0, CGFloat(rms) * 4.0)
                    let breathe = 1 + sin(context.date.timeIntervalSinceReferenceDate * 0.7) * 0.005
                    let baseColor = zoneColors[z]
                    let restOpacity: Double = 0.28
                    let activeOpacity = restOpacity + Double(pulse) * (1 - restOpacity)

                    let bandPath = ringPath(outer: outer * breathe, inner: inner * breathe)
                    ctx.fill(bandPath, with: .color(baseColor.opacity(activeOpacity)))

                    if pulse > 0.04 {
                        ctx.drawLayer { layer in
                            layer.addFilter(.shadow(color: baseColor.opacity(0.65),
                                                    radius: 8 + 36 * pulse))
                            layer.stroke(octagonPath(radius: outer * breathe),
                                         with: .color(baseColor.opacity(0.45)),
                                         lineWidth: 1.5)
                        }
                    }

                    if hovered == z || selected == z {
                        ctx.stroke(octagonPath(radius: outer * breathe),
                                   with: .color(.white.opacity(0.30)),
                                   lineWidth: 1)
                    }
                }

                // Transducer dots
                let dotFill: [Color] = [
                    Color(white: 0.10),
                    Color(white: 0.05),
                    Color(white: 0.94),
                    Color(white: 0.94),
                ]
                for z in 0..<4 {
                    let outer = radii[z]
                    let inner = radii[z + 1]
                    let rMid = ((outer + inner) / 2) * Design.apothem
                    let rms = snapshot.zoneRMS(z)
                    let pulse = min(1.0, CGFloat(rms) * 4.0)
                    let scale = 1 + pulse * 0.7
                    let dotR: CGFloat = 11 * scale
                    let restOpacity: Double = 0.40
                    let dotOpacity = restOpacity + Double(pulse) * (1 - restOpacity)
                    for i in 0..<Design.octVertices {
                        let a = -CGFloat.pi / 2 + CGFloat(i) * (2 * .pi / CGFloat(Design.octVertices))
                        let cx = cos(a) * rMid
                        let cy = sin(a) * rMid
                        let rect = CGRect(x: cx - dotR, y: cy - dotR, width: dotR * 2, height: dotR * 2)
                        let p = Path(ellipseIn: rect)
                        ctx.fill(p, with: .color(dotFill[z].opacity(dotOpacity)))
                        if pulse > 0.04 {
                            ctx.drawLayer { layer in
                                layer.addFilter(.shadow(color: dotFill[z].opacity(0.85),
                                                        radius: 4 + 12 * pulse))
                                layer.fill(p, with: .color(dotFill[z]))
                            }
                        }
                    }
                }

                // Center FEET transducer (rest 50% so it doesn't dominate)
                let feetRMS = snapshot.zoneRMS(4)
                let feetPulse = min(1.0, CGFloat(feetRMS) * 4.0)
                let feetR: CGFloat = 22 * (1 + feetPulse * 0.5)
                let feetRect = CGRect(x: -feetR, y: -feetR, width: feetR * 2, height: feetR * 2)
                let feetPath = Path(ellipseIn: feetRect)
                let feetOpacity = 0.50 + Double(feetPulse) * 0.50
                ctx.fill(feetPath, with: .color(Color.white.opacity(feetOpacity)))
                if feetPulse > 0.04 {
                    ctx.drawLayer { layer in
                        layer.addFilter(.shadow(color: .white.opacity(0.85),
                                                radius: 6 + 16 * feetPulse))
                        layer.fill(feetPath, with: .color(.white))
                    }
                }

                // Wave ripples — when any zone has high pulse, expand a ring outward.
                let t = context.date.timeIntervalSinceReferenceDate
                for z in 0..<5 {
                    let rms = snapshot.zoneRMS(z)
                    if rms < 0.05 { continue }
                    let phase = (t * 0.9 + Double(z) * 0.2).truncatingRemainder(dividingBy: 1.0)
                    let baseR = radii[min(z, 3)]
                    let r = baseR + CGFloat(phase) * 80
                    let alpha = (1 - phase) * Double(rms) * 1.2
                    let color = zoneColors[z].opacity(alpha)
                    ctx.stroke(octagonPath(radius: r), with: .color(color),
                               lineWidth: 1)
                }
            }
        }
        .aspectRatio(1, contentMode: .fit)
        .overlay(
            GeometryReader { geo in
                let s = min(geo.size.width, geo.size.height)
                ZStack {
                    ForEach(0..<5, id: \.self) { z in
                        let outer = radii[z] * s / 760
                        let inner = (z < 4 ? radii[z + 1] : 0) * s / 760
                        Color.clear
                            .contentShape(ZoneShape(outerRadius: outer, innerRadius: inner))
                            .onHover { inside in onHoverRing(inside ? z : nil) }
                            .onTapGesture { onSelectRing(z) }
                    }
                }
                .frame(width: s, height: s)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        )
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

// Hit-testing shape for one octagonal ring band (outer minus inner)
struct ZoneShape: Shape {
    var outerRadius: CGFloat
    var innerRadius: CGFloat
    func path(in rect: CGRect) -> Path {
        var p = Path()
        let cx = rect.midX, cy = rect.midY
        let angOffset = -CGFloat.pi / 2 - CGFloat.pi / CGFloat(Design.octVertices)
        for i in 0..<Design.octVertices {
            let a = angOffset + CGFloat(i) * (2 * .pi / CGFloat(Design.octVertices))
            let pt = CGPoint(x: cx + cos(a) * outerRadius, y: cy + sin(a) * outerRadius)
            if i == 0 { p.move(to: pt) } else { p.addLine(to: pt) }
        }
        p.closeSubpath()
        if innerRadius > 0 {
            for i in 0..<Design.octVertices {
                let a = angOffset + CGFloat(i) * (2 * .pi / CGFloat(Design.octVertices))
                let pt = CGPoint(x: cx + cos(a) * innerRadius, y: cy + sin(a) * innerRadius)
                if i == 0 { p.move(to: pt) } else { p.addLine(to: pt) }
            }
            p.closeSubpath()
        }
        return p
    }
}

// MARK: - ChannelStrip

struct ChannelStrip: View {
    @EnvironmentObject var appState: AppState
    let zone: Int
    let snapshot: MeterStore.Snapshot
    let selected: Bool

    var body: some View {
        VStack(spacing: 12) {
            // Ring color stripe
            Capsule()
                .fill(Design.zoneColors[zone])
                .frame(height: selected ? 4 : 3)

            // Name (sentence case)
            Text(Design.zoneNames[zone])
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(Design.labelPrimary)
                .frame(maxWidth: .infinity)

            // Channel + freq subtitle
            Text(channelSubtitle)
                .font(.system(size: 10))
                .foregroundStyle(Design.labelTertiary)
                .frame(maxWidth: .infinity)

            // Vertical fader + meter — fixed-ish height
            HStack(spacing: 10) {
                meter.frame(width: 6)
                fader.frame(width: 28)
            }
            .frame(minHeight: 180, idealHeight: 220, maxHeight: 240)

            HStack {
                Text("vol").font(.system(size: 10)).foregroundStyle(Design.labelTertiary)
                Spacer()
                Text(String(format: "%.0f", appState.zoneGains[zone] * 100))
                    .font(.system(size: 11)).monospacedDigit()
                    .foregroundStyle(Design.labelPrimary)
            }

            HStack {
                Text("trim").font(.system(size: 10)).foregroundStyle(Design.labelTertiary)
                Spacer()
                Text(String(format: "%+.1f dB", appState.zoneTrims[zone]))
                    .font(.system(size: 10)).monospacedDigit()
                    .foregroundStyle(Design.labelSecondary)
            }

            HStack(spacing: 4) {
                pillButton("M", active: appState.zoneMutes[zone],
                           activeColor: Design.systemRed.opacity(0.85),
                           activeFG: .white) {
                    appState.toggleZoneMute(zone)
                }
                pillButton("ø", active: appState.zonePolarity[zone],
                           activeColor: Design.systemYellow.opacity(0.92),
                           activeFG: .black) {
                    appState.toggleZonePolarity(zone)
                }
            }

            Button(action: {
                let prev = appState.zoneGains[zone]
                appState.setZoneGain(zone, 1.0)
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) {
                    appState.setZoneGain(zone, prev)
                }
            }) {
                Text("Play")
                    .font(.system(size: 11, weight: .medium))
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 9)
                    .foregroundStyle(Design.labelPrimary)
                    .background(RoundedRectangle(cornerRadius: 10)
                                    .fill(Color.white.opacity(0.08)))
            }
            .buttonStyle(.plain)
        }
        .padding(.horizontal, 8).padding(.vertical, 14)
        .background(
            RoundedRectangle(cornerRadius: 12)
                .fill(selected ? Color.white.opacity(0.05) : Color.clear)
        )
    }

    private var channelSubtitle: String {
        let ranges = ["≥ 2.5k Hz", "700 – 2.5k", "220 – 700", "90 – 220", "≤ 90 Hz"]
        return "Ch \(zone + 1) · \(ranges[zone])"
    }

    private var fader: some View {
        VerticalSlider(value: Binding(
            get: { Double(appState.zoneGains[zone]) },
            set: { appState.setZoneGain(zone, Float($0)) }
        ), in: 0...1)
    }

    private var meter: some View {
        GeometryReader { geo in
            ZStack(alignment: .bottom) {
                Capsule().fill(Color.white.opacity(0.06))
                let lvl = max(0, min(1, CGFloat(snapshot.zoneRMS(zone)) * 4))
                Capsule()
                    .fill(Design.zoneColors[zone].opacity(0.85))
                    .frame(height: geo.size.height * lvl)
            }
        }
    }

    @ViewBuilder
    private func pillButton(_ label: String, active: Bool, activeColor: Color, activeFG: Color,
                            action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(label)
                .font(.system(size: 11, weight: .semibold))
                .frame(maxWidth: .infinity)
                .padding(.vertical, 7)
                .foregroundStyle(active ? activeFG : Design.labelSecondary)
                .background(Capsule().fill(active ? activeColor : Color.white.opacity(0.06)))
        }
        .buttonStyle(.plain)
    }
}
