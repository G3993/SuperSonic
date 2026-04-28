import SwiftUI
import UniformTypeIdentifiers
import AppKit

// MARK: - Design tokens (mirror prototype-v1.html)

private enum Design {
    // Zone metadata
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

    // Label opacity scale
    static let labelPrimary    = Color(white: 1.0)
    static let labelSecondary  = Color(white: 1.0).opacity(0.60)
    static let labelTertiary   = Color(white: 1.0).opacity(0.30)
    static let labelQuaternary = Color(white: 1.0).opacity(0.18)

    // Hairlines
    static let hairline       = Color.white.opacity(0.08)

    // System accents (Apple HIG)
    static let systemGreen    = Color(red: 0.20, green: 0.78, blue: 0.35)
    static let systemRed      = Color(red: 1.00, green: 0.27, blue: 0.23)
    static let systemYellow   = Color(red: 1.00, green: 0.84, blue: 0.04)

    // Spacings
    static let topbarHeight: CGFloat = 56
    static let railWidth: CGFloat = 480
}

// MARK: - ContentView

public struct ContentView: View {
    @EnvironmentObject var appState: AppState
    @State private var showFileImporter = false
    @State private var hoveredRing: Int? = nil
    @State private var selectedRing: Int? = nil
    @State private var snapshot: MeterStore.Snapshot = MeterStore().snapshot()

    public init() {}

    public var body: some View {
        ZStack {
            // True-black backdrop
            Color.black.ignoresSafeArea()

            VStack(spacing: 0) {
                topBar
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

            // Ring tooltip popover
            if let r = hoveredRing {
                tooltip(for: r)
                    .transition(.opacity.combined(with: .move(edge: .top)))
                    .allowsHitTesting(false)
            }
        }
        .preferredColorScheme(.dark)
        .frame(minWidth: 1100, minHeight: 720)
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
        // Refresh meter snapshot at 60 Hz; drives the visualizer.
        .modifier(MeterRefresh(store: appState.engine.meterStore, snapshot: $snapshot))
        // Keyboard shortcuts 1-5 fire each zone (toggle mute as a "fire").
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
            }
        )
    }

    // MARK: Top bar

    @ViewBuilder
    private var topBar: some View {
        HStack(spacing: 14) {
            // Brand
            HStack(spacing: 8) {
                Circle()
                    .fill(Color.white)
                    .frame(width: 7, height: 7)
                    .shadow(color: .white.opacity(0.5), radius: 6)
                Text("SoundTemple")
                    .font(.system(size: 14, weight: .semibold))
                    .tracking(-0.2)
                    .foregroundStyle(Design.labelPrimary)
            }
            .padding(.leading, 6)

            // Source picker pill
            Menu {
                Button { showFileImporter = true } label: { Label("Open audio file…", systemImage: "doc") }
                Button { appState.playSystemAudio() } label: { Label("Capture system audio", systemImage: "speaker.wave.2") }
                Button { appState.playTestTone() } label: { Label("Test tone", systemImage: "waveform") }
                Divider()
                Button { appState.stopSource() } label: { Label("Stop source", systemImage: "stop.circle") }
            } label: {
                pillLabel(systemImage: "speaker.wave.2", text: appState.sourceLabel, maxWidth: 260)
            }
            .menuStyle(.borderlessButton)
            .menuIndicator(.hidden)

            // Output picker pill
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
                          text: currentDeviceLabel, maxWidth: 320)
            }
            .menuStyle(.borderlessButton)
            .menuIndicator(.hidden)

            Spacer()

            // Master fader
            HStack(spacing: 10) {
                Text("Master").font(.system(size: 12)).foregroundStyle(Design.labelSecondary)
                Slider(value: Binding(
                    get: { Double(appState.masterGain) },
                    set: { appState.setMasterGain(Float($0)) }
                ), in: 0...1)
                .controlSize(.small)
                .frame(width: 160)
                Text(String(format: "%.0f", appState.masterGain * 100))
                    .font(.system(size: 12, design: .monospaced))
                    .foregroundStyle(Design.labelSecondary)
                    .frame(width: 30, alignment: .trailing)
            }

            // Panic
            Button { appState.panicStop() } label: {
                Text("Panic")
                    .font(.system(size: 12, weight: .semibold))
                    .padding(.horizontal, 14).padding(.vertical, 7)
                    .foregroundStyle(.white)
                    .background(Capsule().fill(Design.systemRed.opacity(0.85)))
            }
            .buttonStyle(.plain)
        }
        .padding(.horizontal, 18)
        .frame(height: Design.topbarHeight)
        .background(VisualEffectBackground(material: .titlebar, blendingMode: .behindWindow))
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
        HStack(spacing: 6) {
            Image(systemName: systemImage).font(.system(size: 11))
            Text(text)
                .font(.system(size: 12))
                .lineLimit(1)
                .truncationMode(.middle)
        }
        .foregroundStyle(Design.labelPrimary)
        .padding(.horizontal, 12).padding(.vertical, 7)
        .frame(maxWidth: maxWidth, alignment: .leading)
        .background(Capsule().fill(Color.white.opacity(0.06)))
    }

    // MARK: Octagon stage

    @ViewBuilder
    private var octagonStage: some View {
        GeometryReader { geo in
            ZStack {
                // Subtle ambient wash — radial gradient behind the octagon
                RadialGradient(colors: [Color(white: 0.10),
                                        Color(white: 0.03),
                                        .black],
                              center: .center, startRadius: 80, endRadius: 700)
                    .opacity(0.9)

                OctagonView(
                    snapshot: snapshot,
                    hovered: hoveredRing,
                    selected: selectedRing,
                    onHoverRing: { hoveredRing = $0 },
                    onSelectRing: { z in
                        selectedRing = z
                        appState.toggleZoneMute(z)  // momentary "fire" — re-toggle to undo
                        DispatchQueue.main.asyncAfter(deadline: .now() + 0.18) {
                            appState.toggleZoneMute(z)
                        }
                    }
                )
                .frame(width: min(geo.size.width, geo.size.height) - 60,
                       height: min(geo.size.width, geo.size.height) - 60)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
            .padding(40)
        }
    }

    // MARK: Channel rail

    @ViewBuilder
    private var channelRail: some View {
        VStack(spacing: 0) {
            HStack(alignment: .firstTextBaseline) {
                Text("Channels").font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(Design.labelPrimary)
                Spacer()
                Text("5 mono outputs").font(.system(size: 12)).foregroundStyle(Design.labelTertiary)
            }
            .padding(.horizontal, 24).padding(.top, 16).padding(.bottom, 8)

            HStack(spacing: 0) {
                ForEach(0..<5, id: \.self) { z in
                    if z != 0 {
                        Rectangle().fill(Design.hairline).frame(width: 1).padding(.vertical, 16)
                    }
                    ChannelStrip(zone: z, snapshot: snapshot, selected: selectedRing == z)
                        .environmentObject(appState)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                }
            }

            HStack {
                Text(appState.statusMessage)
                    .font(.system(size: 11)).foregroundStyle(Design.labelTertiary)
                    .lineLimit(1).truncationMode(.middle)
                Spacer()
            }
            .padding(.horizontal, 24).padding(.bottom, 12).padding(.top, 8)
        }
    }

    // MARK: Tooltip

    @ViewBuilder
    private func tooltip(for zone: Int) -> some View {
        let z = max(0, min(4, zone))
        let snap = snapshot
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 8) {
                Circle().fill(Design.zoneColors[z]).frame(width: 8, height: 8)
                Text(Design.zoneNames[z])
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(Design.labelPrimary)
            }
            Group {
                tooltipRow("Channel", "\(z + 1) mono")
                tooltipRow("RMS", String(format: "%.3f", snap.zoneRMS(z)))
                tooltipRow("Peak", String(format: "%.3f", snap.zonePeak(z)))
                tooltipRow("Volume", String(format: "%.0f", appState.zoneGains[z] * 100))
                tooltipRow("Status", appState.zoneMutes[z] ? "Muted" : "Live")
            }
            .font(.system(size: 11, design: .default))
        }
        .padding(12)
        .background(
            RoundedRectangle(cornerRadius: 10)
                .fill(.regularMaterial)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 10)
                .stroke(Color.white.opacity(0.10), lineWidth: 1)
        )
        .shadow(color: .black.opacity(0.45), radius: 16, y: 6)
        .frame(maxWidth: 220, maxHeight: .infinity, alignment: .topLeading)
        .padding(.top, Design.topbarHeight + 16)
        .padding(.leading, 24)
    }

    @ViewBuilder
    private func tooltipRow(_ label: String, _ value: String) -> some View {
        HStack {
            Text(label).foregroundStyle(Design.labelSecondary)
            Spacer()
            Text(value).foregroundStyle(Design.labelPrimary).monospacedDigit()
        }
    }
}

// MARK: - MeterRefresh modifier — drives the 60 Hz snapshot

struct MeterRefresh: ViewModifier {
    let store: MeterStore
    @Binding var snapshot: MeterStore.Snapshot
    @State private var timer: Timer?
    func body(content: Content) -> some View {
        content
            .onAppear {
                timer = Timer.scheduledTimer(withTimeInterval: 1.0/60.0, repeats: true) { _ in
                    snapshot = store.snapshot()
                    store.decayPeaks()
                }
            }
            .onDisappear {
                timer?.invalidate()
                timer = nil
            }
    }
}

// MARK: - OctagonView

struct OctagonView: View {
    let snapshot: MeterStore.Snapshot
    let hovered: Int?
    let selected: Int?
    let onHoverRing: (Int?) -> Void
    let onSelectRing: (Int) -> Void

    private let radii = Design.octRadii
    private let zoneColors = Design.zoneColors

    var body: some View {
        Canvas { ctx, size in
            ctx.translateBy(x: size.width / 2, y: size.height / 2)

            // Draw concentric ring bands, outermost first (Head → Feet center)
            for z in 0..<5 {
                let outer = radii[z]
                let inner = z < 4 ? radii[z + 1] : 0
                let rms = snapshot.zoneRMS(z)
                let pulse = min(1.0, CGFloat(rms) * 4.0)

                // Brightness lift on pulse
                let baseColor = zoneColors[z]
                let liftedColor = baseColor.opacity(1.0)

                let bandPath = ringPath(outer: outer, inner: inner)
                ctx.fill(bandPath, with: .color(liftedColor))

                // Ambient outer glow proportional to pulse
                if pulse > 0.04 {
                    ctx.drawLayer { layer in
                        layer.addFilter(.shadow(color: baseColor.opacity(0.55), radius: 8 + 32 * pulse))
                        layer.stroke(octagonPath(radius: outer),
                                     with: .color(baseColor.opacity(0.4)),
                                     lineWidth: 1.5)
                    }
                }

                // Selected/hover halo
                if hovered == z || selected == z {
                    ctx.stroke(octagonPath(radius: outer),
                               with: .color(.white.opacity(0.25)),
                               lineWidth: 1)
                }
            }

            // Transducer dots — 8 per outer 4 rings + 1 large center
            let dotFill: [Color] = [
                Color(white: 0.10),  // Head: dark on light band
                Color(white: 0.05),  // Heart: dark on mid-light band
                Color(white: 0.94),  // Belly: light on mid-dark band
                Color(white: 0.94),  // Root: light on dark band
            ]
            for z in 0..<4 {
                let outer = radii[z]
                let inner = radii[z + 1]
                let rMid = ((outer + inner) / 2) * Design.apothem
                let rms = snapshot.zoneRMS(z)
                let pulse = min(1.0, CGFloat(rms) * 4.0)
                let scale = 1 + pulse * 0.7
                let dotR: CGFloat = 11 * scale
                for i in 0..<Design.octVertices {
                    let a = -CGFloat.pi / 2 + CGFloat(i) * (2 * .pi / CGFloat(Design.octVertices))
                    let cx = cos(a) * rMid
                    let cy = sin(a) * rMid
                    let rect = CGRect(x: cx - dotR, y: cy - dotR, width: dotR * 2, height: dotR * 2)
                    let p = Path(ellipseIn: rect)
                    ctx.fill(p, with: .color(dotFill[z]))
                    if pulse > 0.04 {
                        ctx.drawLayer { layer in
                            layer.addFilter(.shadow(color: dotFill[z].opacity(0.8), radius: 4 + 8 * pulse))
                            layer.fill(p, with: .color(dotFill[z]))
                        }
                    }
                }
            }
            // Central feet transducer
            do {
                let z = 4
                let rms = snapshot.zoneRMS(z)
                let pulse = min(1.0, CGFloat(rms) * 4.0)
                let r: CGFloat = 22 * (1 + pulse * 0.4)
                let rect = CGRect(x: -r, y: -r, width: r * 2, height: r * 2)
                let p = Path(ellipseIn: rect)
                ctx.fill(p, with: .color(.white))
                if pulse > 0.04 {
                    ctx.drawLayer { layer in
                        layer.addFilter(.shadow(color: .white.opacity(0.8), radius: 6 + 12 * pulse))
                        layer.fill(p, with: .color(.white))
                    }
                }
            }
        }
        .aspectRatio(1, contentMode: .fit)
        // Hit-testing layer: invisible buttons sized to each ring band so we
        // get hover + click for each zone.
        .overlay(
            GeometryReader { geo in
                let s = min(geo.size.width, geo.size.height)
                ZStack {
                    ForEach(0..<5, id: \.self) { z in
                        // Radius scaled to the rendered canvas size.
                        let outer = radii[z] * s / 760
                        let inner = (z < 4 ? radii[z + 1] : 0) * s / 760
                        ZoneHitArea(outerRadius: outer, innerRadius: inner)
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
        // Outer
        for i in 0..<Design.octVertices {
            let a = angOffset + CGFloat(i) * (2 * .pi / CGFloat(Design.octVertices))
            let pt = CGPoint(x: cx + cos(a) * outerRadius, y: cy + sin(a) * outerRadius)
            if i == 0 { p.move(to: pt) } else { p.addLine(to: pt) }
        }
        p.closeSubpath()
        // Inner subtraction (only for non-center rings)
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

// Transparent rectangle shape used as the SwiftUI hit-test surface — actual
// shape comes from `.contentShape(ZoneShape(...))`.
struct ZoneHitArea: View {
    var outerRadius: CGFloat
    var innerRadius: CGFloat
    var body: some View {
        Color.clear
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

            // Channel indicator
            Text("Ch \(zone + 1)")
                .font(.system(size: 11, design: .monospaced))
                .foregroundStyle(Design.labelTertiary)
                .frame(maxWidth: .infinity)

            // Vertical fader + meter — fixed-ish height so the buttons below
            // (M/ø, Play) always have room to render.
            HStack(spacing: 10) {
                meter.frame(width: 6)
                fader.frame(width: 28)
            }
            .frame(minHeight: 180, idealHeight: 220, maxHeight: 240)

            // Volume readout
            HStack {
                Text("vol").font(.system(size: 10)).foregroundStyle(Design.labelTertiary)
                Spacer()
                Text(String(format: "%.0f", appState.zoneGains[zone] * 100))
                    .font(.system(size: 11, design: .monospaced)).monospacedDigit()
                    .foregroundStyle(Design.labelPrimary)
            }

            // Trim readout
            HStack {
                Text("trim").font(.system(size: 10)).foregroundStyle(Design.labelTertiary)
                Spacer()
                Text(String(format: "%+.1f dB", appState.zoneTrims[zone]))
                    .font(.system(size: 10, design: .monospaced)).monospacedDigit()
                    .foregroundStyle(Design.labelSecondary)
            }

            // Mute / Polarity / Solo pills row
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

            // Play pad — momentary gain bump for this zone (audible test fire)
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
                    .background(
                        RoundedRectangle(cornerRadius: 10)
                            .fill(Color.white.opacity(0.08))
                    )
            }
            .buttonStyle(.plain)
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 14)
        .background(
            RoundedRectangle(cornerRadius: 12)
                .fill(selected ? Color.white.opacity(0.05) : Color.clear)
        )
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
                Capsule()
                    .fill(Color.white.opacity(0.06))
                let lvl = max(0, min(1, CGFloat(snapshot.zoneRMS(zone)) * 4))
                Capsule()
                    .fill(Color.white.opacity(0.85))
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
                .background(
                    Capsule().fill(active ? activeColor : Color.white.opacity(0.06))
                )
        }
        .buttonStyle(.plain)
    }
}
