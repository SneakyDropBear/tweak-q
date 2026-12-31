import SwiftUI

private let ink = Color(red: 0.07, green: 0.065, blue: 0.06)
private let bone = Color(red: 0.96, green: 0.94, blue: 0.90)
private let colors: [Color] = [.red, .orange, .yellow, .green, .mint, .cyan, .blue, .purple]

private func hertz(_ f: Float) -> String {
    f >= 10_000 ? String(format: "%.1fk", f / 1_000) : f >= 1_000 ? String(format: "%.2fk", f / 1_000) : String(format: "%.0f", f)
}

private func decibels(_ v: Float) -> String {
    let rounded = (v * 10).rounded() / 10
    return String(format: "%+.1f", rounded == 0 ? 0 : rounded)
}

struct RootView: View {
    @ObservedObject var client: RemoteClient

    var body: some View {
        Group {
            if let state = client.state, client.phase != .wrongCode {
                ControlView(client: client, state: state)
            } else {
                PairView(client: client)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .foregroundStyle(bone)
        .background(ink.ignoresSafeArea())
        .tint(.cyan)
        .dynamicTypeSize(...DynamicTypeSize.xxLarge)
    }
}

struct PairView: View {
    @ObservedObject var client: RemoteClient
    @State private var chosen: String?
    @State private var scanning = false
    @State private var code = ""

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                Text("Tweak Q").font(.custom("Didot-Bold", size: 40, relativeTo: .largeTitle))
                if !client.blocked {
                    Button { scanning = true } label: {
                        Label("Scan QR Code", systemImage: "qrcode.viewfinder").frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.borderedProminent)
                    .controlSize(.large)
                    .foregroundStyle(.black)
                    Text("The code is in Tweak Q on your Mac, under Phone remote.").font(.footnote).foregroundStyle(.secondary)
                }
                if client.blocked {
                    Text("Tweak Q can’t look for your Mac because Local Network access is off for this app.")
                    #if os(iOS)
                    Link("Open Settings", destination: URL(string: UIApplication.openSettingsURLString)!).buttonStyle(.borderedProminent)
                    #endif
                } else if client.macs.isEmpty {
                    HStack(spacing: 12) {
                        ProgressView()
                        Text("Looking for your Mac…")
                    }
                    Text("On your Mac, open Tweak Q, click Phone remote and turn it on. Both devices need to be on the same Wi-Fi.")
                        .foregroundStyle(.secondary)
                } else {
                    Text("Or choose your Mac").font(.headline)
                    ForEach(client.macs, id: \.self) { mac in
                        Button { chosen = mac } label: {
                            HStack {
                                Image(systemName: "desktopcomputer")
                                Text(mac)
                                Spacer()
                                if mac == selected { Image(systemName: "checkmark") }
                            }
                            .padding()
                            .background(.white.opacity(mac == selected ? 0.16 : 0.07), in: RoundedRectangle(cornerRadius: 14))
                        }
                        .buttonStyle(.plain)
                        .accessibilityAddTraits(mac == selected ? .isSelected : [])
                    }
                    if let selected {
                        Text(client.phase == .wrongCode ? "That code didn’t work. Enter the code shown in Tweak Q on your Mac."
                                                        : "Enter the code shown under Phone remote on your Mac.")
                            .foregroundStyle(client.phase == .wrongCode ? .orange : .secondary)
                        TextField("ABCD-EFGH", text: $code)
                            .font(.title2.monospaced())
                            .autocorrectionDisabled()
                            #if os(iOS)
                            .textInputAutocapitalization(.characters)
                            #endif
                            .submitLabel(.go)
                            .onSubmit { connect(selected) }
                            .padding()
                            .background(.white.opacity(0.07), in: RoundedRectangle(cornerRadius: 14))
                            .accessibilityLabel("Pairing code")
                        Button { connect(selected) } label: {
                            Text(client.phase == .connecting ? "Connecting…" : "Connect").frame(maxWidth: .infinity)
                        }
                        .buttonStyle(.bordered)
                        .controlSize(.large)
                        .disabled(Remote.clean(code).count != 8 || client.phase == .connecting)
                    }
                }
            }
            .frame(maxWidth: 480, alignment: .leading)
            .padding(24)
        }
        #if os(iOS)
        .sheet(isPresented: $scanning) { ScannerView { client.pair(from: $0) } }
        #endif
    }

    private var selected: String? {
        [chosen, client.paired, client.macs.count == 1 ? client.macs.first : nil].compactMap { $0 }.first(where: client.macs.contains)
    }

    private func connect(_ mac: String) {
        guard Remote.clean(code).count == 8 else { return }
        client.pair(with: mac, code: code)
    }
}

struct ControlView: View {
    @ObservedObject var client: RemoteClient
    let state: RemoteState
    @State private var selected = 0

    private var connected: Bool { client.phase == .connected }

    var body: some View {
        VStack(spacing: 14) {
            header
            volume
            Group {
                presets
                HStack(spacing: 2) {
                    ForEach(state.bands.indices, id: \.self) { i in
                        BandSlider(band: state.bands[i], color: colors[i % colors.count], selected: i == selected,
                                   select: { selected = i }, change: { gain in edit(i) { $0.gain = gain } })
                    }
                }
                .frame(minHeight: 150, maxHeight: 380)
                bandControls
                Divider()
                output
            }
            .opacity(state.enabled ? 1 : 0.45)
        }
        .frame(maxWidth: 560)
        .padding(.horizontal, 16)
        .padding(.vertical, 8)
        .disabled(!connected)
        .sensoryFeedback(.selection, trigger: selected)
    }

    private var header: some View {
        HStack {
            VStack(alignment: .leading, spacing: 2) {
                Text("Tweak Q").font(.custom("Didot-Bold", size: 28, relativeTo: .title))
                Text(status).font(.footnote).foregroundStyle(connected ? Color.secondary : .orange).lineLimit(1)
            }
            Spacer()
            Menu {
                Section(client.paired ?? "") { Button("Disconnect and forget this Mac", role: .destructive) { client.forget() } }
            } label: {
                Image(systemName: "ellipsis.circle").font(.title2).frame(width: 44, height: 44)
            }
            .accessibilityLabel("More")
            .environment(\.isEnabled, true)
            Toggle("EQ", isOn: Binding(get: { state.enabled }, set: { on in client.change { $0.enabled = on } }))
                .labelsHidden().tint(.green).accessibilityLabel("EQ")
        }
    }

    private var status: String {
        if !connected { return "Reconnecting to \(client.paired ?? "your Mac")…" }
        if !state.enabled { return "EQ is off" }
        return state.output.isEmpty ? "Starting…" : "Playing through \(state.output)"
    }

    @ViewBuilder private var volume: some View {
        if let volume = state.volume {
            HStack(spacing: 12) {
                if let muted = state.muted {
                    Button { client.change { $0.muted = !muted } } label: {
                        Image(systemName: muted ? "speaker.slash.fill" : "speaker.wave.2.fill").frame(width: 44, height: 44)
                    }
                    .foregroundStyle(muted ? .red : bone)
                    .accessibilityLabel(muted ? "Unmute" : "Mute")
                }
                Slider(value: Binding(get: { volume }, set: { new in
                    client.change {
                        $0.volume = new
                        if new > 0, state.muted == true { $0.muted = false }
                    }
                }), in: 0...1)
                .accessibilityLabel("Mac volume")
                Text("\(Int((volume * 100).rounded()))%").monospacedDigit().frame(width: 52, alignment: .trailing)
            }
            .padding(.horizontal, 10).padding(.vertical, 4)
            .background(.white.opacity(0.07), in: RoundedRectangle(cornerRadius: 16))
        } else {
            Text("This output’s volume can’t be set from the Mac. Use Level instead.")
                .font(.footnote).foregroundStyle(.secondary).frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private var presets: some View {
        Menu {
            ForEach(state.presets, id: \.self) { name in Button(name) { client.change { $0.bands = nil; $0.preset = name } } }
        } label: {
            HStack {
                Text(state.preset)
                Spacer()
                Image(systemName: "chevron.up.chevron.down").font(.footnote)
            }
            .padding(.horizontal, 14).frame(minHeight: 44)
            .background(.white.opacity(0.07), in: RoundedRectangle(cornerRadius: 12))
        }
        .foregroundStyle(bone)
        .accessibilityLabel("Preset, \(state.preset)")
    }

    private var bandControls: some View {
        let band = state.bands[selected], span = log(Band.frequencies.upperBound / Band.frequencies.lowerBound)
        return VStack(spacing: 6) {
            row("Frequency", hertz(band.frequency) + " Hz", 0...1, log(band.frequency / Band.frequencies.lowerBound) / span) { v in
                edit(selected) { $0.frequency = Band.frequencies.lowerBound * exp(v * span) }
            }
            row("Width (Q)", String(format: "%.2f", band.q), log(Band.qs.lowerBound)...log(Band.qs.upperBound), log(band.q)) { v in
                edit(selected) { $0.q = exp(v) }
            }
        }
    }

    private var output: some View {
        let percent = Int((abs(state.pan) * 100).rounded())
        return VStack(spacing: 6) {
            row("Level", decibels(state.preamp + state.headroom) + " dB", -12...12, state.preamp) { v in client.change { $0.preamp = v } }
            row("Pan", percent == 0 ? "Centre" : "\(percent)% \(state.pan < 0 ? "L" : "R")", -1...1, state.pan) { v in
                client.change { $0.pan = abs(v) < 0.04 ? 0 : v }
            }
            Toggle("Prevent clipping", isOn: Binding(get: { state.preventClipping }, set: { on in client.change { $0.preventClipping = on } }))
        }
    }

    private func row(_ title: String, _ value: String, _ range: ClosedRange<Float>, _ current: Float, _ set: @escaping (Float) -> Void) -> some View {
        HStack(spacing: 12) {
            Text(title).frame(width: 84, alignment: .leading)
            Slider(value: Binding(get: { current }, set: set), in: range).accessibilityLabel(title).accessibilityValue(value)
            Text(value).monospacedDigit().frame(width: 76, alignment: .trailing)
        }
        .lineLimit(1).minimumScaleFactor(0.7)
    }

    private func edit(_ index: Int, _ change: (inout Band) -> Void) {
        var band = client.state?.bands[index] ?? state.bands[index]
        change(&band)
        client.change { $0.bands = ($0.bands ?? [:]).merging([index: band]) { $1 } }
    }
}

struct BandSlider: View {
    let band: Band, color: Color, selected: Bool
    let select: () -> Void, change: (Float) -> Void
    @State private var startGain: Float?

    var body: some View {
        VStack(spacing: 6) {
            Text(decibels(band.gain))
            GeometryReader { geometry in
                let height = geometry.size.height - 30, y = CGFloat(0.5 - band.gain / 24) * height + 15, middle = geometry.size.height / 2
                ZStack(alignment: .top) {
                    Capsule().fill(.white.opacity(0.16)).frame(width: 6)
                    Capsule().fill(color).frame(width: 6, height: abs(middle - y)).offset(y: min(middle, y))
                    Circle().fill(.white).frame(width: 30, height: 30).shadow(radius: 2).offset(y: y - 15)
                }
                .frame(maxWidth: .infinity)
                .contentShape(Rectangle())
                .gesture(DragGesture(minimumDistance: 2).onChanged { drag in
                    if startGain == nil { startGain = band.gain; select() }
                    let gain = (startGain! - Float(drag.translation.height / height) * 24)
                    change(abs(gain) < 0.4 ? 0 : min(12, max(-12, gain)))
                }.onEnded { _ in startGain = nil })
                .simultaneousGesture(TapGesture(count: 2).onEnded { change(0) })
                .simultaneousGesture(TapGesture().onEnded { select() })
            }
            Text(hertz(band.frequency))
        }
        .font(.caption2.monospacedDigit())
        .lineLimit(1).minimumScaleFactor(0.7)
        .padding(.vertical, 8)
        .background(.white.opacity(selected ? 0.1 : 0), in: RoundedRectangle(cornerRadius: 12))
        .sensoryFeedback(.impact(weight: .light), trigger: band.gain == 0) { _, zero in zero && startGain != nil }
        .accessibilityElement()
        .accessibilityLabel("\(hertz(band.frequency)) hertz")
        .accessibilityValue(decibels(band.gain) + " decibels")
        .accessibilityAdjustableAction { change(min(12, max(-12, band.gain + ($0 == .increment ? 1 : -1)))) }
    }
}
