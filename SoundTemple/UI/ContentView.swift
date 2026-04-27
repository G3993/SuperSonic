import SwiftUI
import UniformTypeIdentifiers

public struct ContentView: View {
    @EnvironmentObject var appState: AppState
    @State private var showFileImporter = false

    private let zoneNames = ["Head", "Heart", "Belly", "Root", "Feet"]

    public init() {}

    public var body: some View {
        VStack(spacing: 0) {
            topBar
            Divider().opacity(0.4)
            HStack(alignment: .top, spacing: 0) {
                octagonStage
                    .frame(maxWidth: .infinity)
                Divider().opacity(0.4)
                channelStrips
                    .frame(width: 460)
            }
        }
        .background(Color.black.opacity(0.95))
        .preferredColorScheme(.dark)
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
    }

    // MARK: - Top bar

    @ViewBuilder
    private var topBar: some View {
        HStack(spacing: 16) {
            Text("SoundTemple")
                .font(.system(size: 14, weight: .semibold, design: .default))
                .tracking(-0.2)

            // Source picker
            Menu {
                Button("Open Audio File…") { showFileImporter = true }
                Button("Capture System Audio") { appState.playSystemAudio() }
                Button("Test Tone") { appState.playTestTone() }
                Divider()
                Button("Stop Source") { appState.stopSource() }
            } label: {
                Label(appState.sourceLabel, systemImage: "speaker.wave.2")
                    .font(.system(size: 12))
            }
            .menuStyle(.borderlessButton)
            .frame(maxWidth: 240, alignment: .leading)

            // Output device picker
            Menu {
                ForEach(appState.outputDevices, id: \.uid) { dev in
                    Button("\(dev.name) — \(dev.outputChannelCount) ch") {
                        appState.bindDevice(uid: dev.uid)
                    }
                }
                Divider()
                Button("System Default") { appState.bindDevice(uid: nil) }
                Button("Refresh") { appState.refreshDevices() }
            } label: {
                Label(currentDeviceLabel, systemImage: "rectangle.connected.to.line.below")
                    .font(.system(size: 12))
            }
            .menuStyle(.borderlessButton)
            .frame(maxWidth: 280, alignment: .leading)

            Spacer()

            // Master fader
            HStack(spacing: 8) {
                Text("Master").font(.system(size: 11)).foregroundColor(.secondary)
                Slider(value: Binding(
                    get: { Double(appState.masterGain) },
                    set: { appState.setMasterGain(Float($0)) }
                ), in: 0...1)
                .frame(width: 160)
                Text(String(format: "%.0f", appState.masterGain * 100))
                    .font(.system(size: 11, design: .monospaced))
                    .foregroundColor(.secondary)
                    .frame(width: 28, alignment: .trailing)
            }

            Button(action: { appState.panicStop() }) {
                Text("PANIC")
                    .font(.system(size: 11, weight: .semibold))
                    .padding(.horizontal, 12).padding(.vertical, 6)
                    .background(RoundedRectangle(cornerRadius: 999).fill(Color.red.opacity(0.8)))
                    .foregroundColor(.white)
            }
            .buttonStyle(.plain)
        }
        .padding(.horizontal, 18)
        .frame(height: 52)
    }

    private var currentDeviceLabel: String {
        if let uid = appState.selectedDeviceUID,
           let dev = appState.outputDevices.first(where: { $0.uid == uid }) {
            return "\(dev.name) — \(dev.outputChannelCount) ch"
        }
        return "Select output…"
    }

    // MARK: - Octagon

    @ViewBuilder
    private var octagonStage: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 60.0)) { _ in
            // Refresh meter snapshot every frame. ViewBuilder requires a single
            // View expression at the top level — wrap the side-effecting decay
            // call in a closure-local helper so the View is the only statement.
            let snap: MeterStore.Snapshot = {
                let s = appState.engine.meterStore.snapshot()
                appState.engine.meterStore.decayPeaks()
                return s
            }()
            OctagonView(snapshot: snap)
                .padding(48)
        }
    }

    // MARK: - Channel strips

    @ViewBuilder
    private var channelStrips: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack {
                Text("Zones").font(.system(size: 13, weight: .semibold))
                Spacer()
                Text("5 mono outputs").font(.system(size: 12)).foregroundColor(.secondary)
            }
            .padding(.horizontal, 24).padding(.vertical, 14)

            HStack(spacing: 0) {
                ForEach(0..<5) { z in
                    if z != 0 { Divider().opacity(0.2) }
                    ChannelStrip(
                        zone: z,
                        zoneName: zoneNames[z],
                        snapshot: appState.engine.meterStore.snapshot()
                    )
                    .environmentObject(appState)
                }
            }
            .padding(.horizontal, 12)

            Spacer(minLength: 0)

            // Status footer
            HStack {
                Text(appState.statusMessage)
                    .font(.system(size: 11))
                    .foregroundColor(.secondary)
                    .lineLimit(1).truncationMode(.middle)
                Spacer()
            }
            .padding(.horizontal, 24).padding(.vertical, 10)
        }
    }
}

// MARK: - Octagon visualizer

struct OctagonView: View {
    let snapshot: MeterStore.Snapshot

    /// Order outer→inner: Head, Heart, Belly, Root, Feet (zone indices 0..4).
    private let radii: [CGFloat] = [340, 272, 204, 136, 68]
    private let baseGray: [Double] = [0.94, 0.72, 0.48, 0.23, 0.05]

    var body: some View {
        Canvas { ctx, size in
            ctx.translateBy(x: size.width / 2, y: size.height / 2)

            // Draw concentric octagonal bands, outermost first.
            for z in 0..<5 {
                let outer = radii[z]
                let inner = z < 4 ? radii[z + 1] : 0
                let rms = snapshot.zoneRMS(z)
                let pulse = min(1.0, CGFloat(rms) * 4.0)  // 0..1
                let baseTone = baseGray[z]
                let liftedTone = min(1.0, baseTone + Double(pulse) * 0.25)
                let color = Color(white: liftedTone)

                let path = octagonRingPath(outerRadius: outer, innerRadius: inner)
                ctx.fill(path, with: .color(color))

                if pulse > 0.05 {
                    // Outer glow proportional to RMS.
                    ctx.addFilter(.shadow(color: color.opacity(0.55), radius: 8 + 24 * pulse))
                    ctx.stroke(octagonPath(radius: outer), with: .color(color.opacity(0.4)),
                               lineWidth: 1.5)
                    ctx.addFilter(.shadow(color: .clear, radius: 0))
                }
            }
        }
        .aspectRatio(1, contentMode: .fit)
        .frame(maxWidth: 760, maxHeight: 760)
    }

    private func octagonPath(radius: CGFloat) -> Path {
        var path = Path()
        let angOffset = -CGFloat.pi / 2 - CGFloat.pi / 8
        for i in 0..<8 {
            let a = angOffset + CGFloat(i) * (CGFloat.pi / 4)
            let p = CGPoint(x: cos(a) * radius, y: sin(a) * radius)
            if i == 0 { path.move(to: p) } else { path.addLine(to: p) }
        }
        path.closeSubpath()
        return path
    }

    private func octagonRingPath(outerRadius: CGFloat, innerRadius: CGFloat) -> Path {
        var path = octagonPath(radius: outerRadius)
        if innerRadius > 0 {
            path.addPath(octagonPath(radius: innerRadius))
        }
        return path
    }
}

// MARK: - Channel strip

struct ChannelStrip: View {
    @EnvironmentObject var appState: AppState
    let zone: Int
    let zoneName: String
    let snapshot: MeterStore.Snapshot

    var body: some View {
        VStack(spacing: 10) {
            Rectangle()
                .fill(Color(white: 0.5 + Double(zone) * -0.08))
                .frame(height: 3)
                .cornerRadius(999)

            Text(zoneName)
                .font(.system(size: 13, weight: .semibold))
                .frame(maxWidth: .infinity)

            Text("Ch \(zone + 1)")
                .font(.system(size: 11, design: .monospaced))
                .foregroundColor(.secondary)
                .frame(maxWidth: .infinity)

            HStack(alignment: .center, spacing: 8) {
                meter
                    .frame(width: 8)
                fader
                    .frame(width: 28)
            }
            .frame(maxHeight: .infinity)

            HStack {
                Text("vol").font(.system(size: 10)).foregroundColor(.secondary)
                Spacer()
                Text(String(format: "%.0f", appState.zoneGains[zone] * 100))
                    .font(.system(size: 11, design: .monospaced))
            }

            HStack(spacing: 6) {
                Button(action: { appState.toggleZoneMute(zone) }) {
                    Text("M")
                        .font(.system(size: 10, weight: .semibold))
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 6)
                        .background(
                            RoundedRectangle(cornerRadius: 999)
                                .fill(appState.zoneMutes[zone] ? Color.red.opacity(0.85) : Color.white.opacity(0.06))
                        )
                        .foregroundColor(appState.zoneMutes[zone] ? .white : .secondary)
                }
                .buttonStyle(.plain)

                Button(action: { appState.toggleZonePolarity(zone) }) {
                    Text("ø")
                        .font(.system(size: 10, weight: .semibold))
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 6)
                        .background(
                            RoundedRectangle(cornerRadius: 999)
                                .fill(appState.zonePolarity[zone] ? Color.yellow.opacity(0.85) : Color.white.opacity(0.06))
                        )
                        .foregroundColor(appState.zonePolarity[zone] ? .black : .secondary)
                }
                .buttonStyle(.plain)
            }

            Stepper(
                "trim \(String(format: "%+.1f", appState.zoneTrims[zone])) dB",
                value: Binding(
                    get: { Double(appState.zoneTrims[zone]) },
                    set: { appState.setZoneTrim(zone, Float($0)) }
                ),
                in: -24...24, step: 0.5
            )
            .font(.system(size: 10))
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 14)
        .frame(maxWidth: .infinity)
    }

    private var fader: some View {
        Slider(value: Binding(
            get: { Double(appState.zoneGains[zone]) },
            set: { appState.setZoneGain(zone, Float($0)) }
        ), in: 0...1)
    }

    private var meter: some View {
        GeometryReader { geo in
            ZStack(alignment: .bottom) {
                RoundedRectangle(cornerRadius: 4)
                    .fill(Color.white.opacity(0.06))
                let lvl = max(0, min(1, CGFloat(snapshot.zoneRMS(zone)) * 4))
                RoundedRectangle(cornerRadius: 4)
                    .fill(Color.white.opacity(0.85))
                    .frame(height: geo.size.height * lvl)
            }
        }
    }
}
