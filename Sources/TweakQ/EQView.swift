import CoreAudio
import SwiftUI

private let bandColors: [Color] = [.red, .orange, .yellow, .green, .mint, .cyan, .blue, .purple]

private func label(hz: Float) -> String {
    hz >= 1_000 ? String(format: hz >= 10_000 ? "%.1fk" : "%.2fk", hz / 1_000) : String(format: "%.0f", hz)
}

private func label(dB: Float) -> String {
    let rounded = (dB * 10).rounded() / 10
    return String(format: "%+.1f", rounded == 0 ? 0 : rounded)
}

private func logPosition(of hz: Float) -> CGFloat {
    CGFloat(log(hz / Band.frequencies.lowerBound) / log(Band.frequencies.upperBound / Band.frequencies.lowerBound))
}

private func frequency(at position: CGFloat) -> Float {
    let r = Band.frequencies
    return (r.lowerBound * pow(r.upperBound / r.lowerBound, Float(position))).clamped(to: r)
}

extension Comparable {
    func clamped(to range: ClosedRange<Self>) -> Self { min(max(self, range.lowerBound), range.upperBound) }
}

struct EQView: View {
    @ObservedObject var model: EQModel
    @ObservedObject var updates: UpdateChecker
    @ObservedObject var widget: DesktopWidget
    @ObservedObject var devices: AudioDevices
    let remote: RemoteServer
    @State private var showingRemote = false
    @State private var naming = false
    @State private var newName = ""

    var body: some View {
        VStack(spacing: 14) {
            if let version = updates.newVersion { updateNotice(version) }
            header
            if naming { nameField }
            Group {
                CurveView(model: model).frame(height: 170)
                HStack(spacing: 0) {
                    ForEach(model.bands.indices, id: \.self) { BandColumn(model: model, index: $0) }
                }
                bandControls
            }
            .opacity(model.enabled ? 1 : 0.45)
            Divider()
            outputControls
            panControl
            devicePickers
            statusRow
            optionsRow
        }
        .padding(16)
        .frame(width: 520)
    }

    private func updateNotice(_ version: String) -> some View {
        HStack {
            Label("Tweak Q \(version) is available", systemImage: "arrow.down.circle.fill")
            Spacer()
            Button("Download") { NSWorkspace.shared.open(UpdateChecker.downloadPage) }
        }
        .padding(10)
        .background(Color.accentColor.opacity(0.2), in: RoundedRectangle(cornerRadius: 8))
    }

    private var header: some View {
        HStack {
            Toggle("Tweak Q", isOn: $model.enabled).toggleStyle(.switch).font(.headline)
            Spacer()
            Menu(model.presetName) {
                PresetButtons(model: model)
                Divider()
                Button("Save as preset…") { newName = ""; naming = true }
                if !model.custom.isEmpty {
                    Menu("Delete preset") {
                        ForEach(model.custom) { preset in
                            Button(preset.name) { model.custom.removeAll { $0.id == preset.id } }
                        }
                    }
                }
            }
            .frame(width: 160)
            Button("Reset") { model.bands = Band.flat }
        }
    }

    private var nameField: some View {
        HStack {
            TextField("Preset name", text: $newName).onSubmit(savePreset)
            Button("Save", action: savePreset)
            Button("Cancel") { naming = false }
        }
    }

    private func savePreset() {
        model.saveCustom(named: newName)
        naming = false
    }

    private var bandControls: some View {
        let i = model.selected
        return Grid(alignment: .leading, verticalSpacing: 6) {
            GridRow {
                Text("Frequency")
                Slider(value: Binding(get: { Double(logPosition(of: model.bands[i].frequency)) },
                                      set: { model.bands[i].frequency = frequency(at: $0) }), in: 0...1)
                Text("\(label(hz: model.bands[i].frequency)) Hz").monospacedDigit().frame(width: 70, alignment: .trailing)
            }
            GridRow {
                Text("Width (Q)")
                Slider(value: Binding(get: { log(model.bands[i].q) }, set: { model.bands[i].q = exp($0) }),
                       in: log(Band.qs.lowerBound)...log(Band.qs.upperBound))
                Text(String(format: "%.2f", model.bands[i].q)).monospacedDigit().frame(width: 70, alignment: .trailing)
            }
        }
        .tint(bandColors[i])
    }

    private var outputControls: some View {
        HStack(spacing: 12) {
            Text("Level")
            Slider(value: $model.preamp, in: -12...12)
            Text("\(label(dB: model.preamp + model.headroom)) dB").monospacedDigit().frame(width: 64, alignment: .trailing)
            Toggle("Prevent clipping", isOn: $model.preventClipping)
        }
    }

    private var panControl: some View {
        HStack(spacing: 12) {
            Text("Pan")
            Text("L").foregroundStyle(.secondary)
            Slider(value: Binding(get: { model.pan }, set: { model.pan = abs($0) < 0.04 ? 0 : $0 }), in: -1...1)
                .accessibilityLabel("Pan")
                .accessibilityValue(panLabel)
            Text("R").foregroundStyle(.secondary)
            Text(panLabel).monospacedDigit().frame(width: 72, alignment: .trailing)
            Button("Centre") { model.pan = 0 }.disabled(model.pan == 0)
        }
    }

    private var panLabel: String {
        let percent = Int((abs(model.pan) * 100).rounded())
        return percent == 0 ? "0%" : "\(percent)% \(model.pan < 0 ? "left" : "right")"
    }

    private var devicePickers: some View {
        Grid(alignment: .leading, verticalSpacing: 6) {
            GridRow {
                Text("Output")
                devicePicker("Output", devices.outputs, devices.output, devices.select(output:))
            }
            GridRow {
                Text("Input")
                devicePicker("Input", devices.inputs, devices.input, devices.select(input:))
            }
        }
    }

    private func devicePicker(_ title: String, _ list: [AudioDevice], _ current: AudioObjectID,
                              _ select: @escaping (AudioObjectID) -> Void) -> some View {
        Picker(title, selection: Binding(get: { current }, set: select)) {
            if !list.contains(where: { $0.id == current }) { Text(list.isEmpty ? "None found" : "Not selected").tag(current) }
            ForEach(list) { Text($0.label).tag($0.id) }
        }
        .labelsHidden()
        .frame(maxWidth: .infinity)
    }

    private var statusRow: some View {
        HStack {
            switch model.status {
            case .off:
                Text("Off. Audio is untouched.").foregroundStyle(.secondary)
            case .starting:
                Text("Starting…").foregroundStyle(.secondary)
            case .running(let device):
                Circle().fill(.green).frame(width: 8, height: 8)
                Text("On: \(device)")
            case .noSignal:
                Text("No sound reaching the EQ.").foregroundStyle(.orange)
                Button("Allow audio recording…") {
                    NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_ScreenCapture")!)
                }
            case .failed(let message):
                Text(message).foregroundStyle(.red)
            }
            Spacer()
        }
        .font(.callout)
    }

    private var optionsRow: some View {
        HStack(spacing: 16) {
            Toggle("Show widget", isOn: $widget.isShown)
            Toggle("Open at login", isOn: $model.launchAtLogin)
            Button("Phone remote…") { showingRemote = true }
                .sheet(isPresented: $showingRemote) { RemoteView(remote: remote) }
            Spacer()
            Button("Quit") { NSApp.terminate(nil) }
        }
        .font(.callout)
    }
}

private struct RemoteView: View {
    @ObservedObject var remote: RemoteServer
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Toggle("Phone remote", isOn: $remote.isOn).toggleStyle(.switch).font(.headline)
            switch remote.status {
            case .off:
                Text("Control this Mac’s sound from a phone on the same Wi-Fi.").foregroundStyle(.secondary)
            case .starting:
                Text("Starting…").foregroundStyle(.secondary)
            case .failed(let message):
                Text("Couldn’t start: \(message)").foregroundStyle(.red)
            case .on:
                Text("Scan this with your phone’s camera to open the remote. On an iPhone, tap Share, then Add to Home Screen to keep it like an app.")
                if let image = remote.qrCode {
                    Image(nsImage: image).interpolation(.none).resizable().frame(width: 200, height: 200)
                        .padding(10).background(.white, in: RoundedRectangle(cornerRadius: 10))
                        .frame(maxWidth: .infinity)
                        .accessibilityLabel("QR code that opens the phone remote")
                }
                Grid(alignment: .leading, verticalSpacing: 4) {
                    GridRow { Text("Address").foregroundStyle(.secondary); Text(remote.address).textSelection(.enabled) }
                    GridRow { Text("Code").foregroundStyle(.secondary); Text(remote.displayCode).monospaced().textSelection(.enabled) }
                }
                Text("Works only on your local network. The connection isn’t encrypted, so use it on Wi-Fi you trust. Your Mac won’t sleep on its own while this is on, but closing a laptop’s lid still puts it to sleep.").foregroundStyle(.secondary)
            }
            HStack {
                if remote.status == .on {
                    Button("New code") { remote.newCode() }.help("Disconnects every phone paired so far")
                }
                Spacer()
                Button("Done") { dismiss() }.keyboardShortcut(.defaultAction)
            }
        }
        .font(.callout)
        .fixedSize(horizontal: false, vertical: true)
        .padding(16)
        .frame(width: 320)
    }
}

struct PresetButtons: View {
    @ObservedObject var model: EQModel

    var body: some View {
        ForEach(Preset.builtIn) { preset in Button(preset.name) { model.bands = preset.bands } }
        if !model.custom.isEmpty {
            Divider()
            ForEach(model.custom) { preset in Button(preset.name) { model.bands = preset.bands } }
        }
    }
}

/// The combined response, with one draggable handle per band: across for frequency, up and down for gain.
private struct CurveView: View {
    @ObservedObject var model: EQModel
    @State private var dragging: Int?
    private let span: CGFloat = 15

    var body: some View {
        GeometryReader { geo in
            let size = geo.size
            ZStack {
                Canvas { context, size in draw(context, size) }
                ForEach(model.bands.indices, id: \.self) { i in
                    Circle()
                        .fill(bandColors[i])
                        .overlay(Circle().stroke(.primary, lineWidth: model.selected == i ? 2 : 0))
                        .frame(width: 14, height: 14)
                        .position(point(for: model.bands[i], in: size))
                }
            }
            .contentShape(Rectangle())
            .gesture(DragGesture(minimumDistance: 0)
                .onChanged { drag in
                    if dragging == nil {
                        let start = drag.startLocation
                        let nearest = model.bands.indices.min { distance($0, start, size) < distance($1, start, size) }!
                        guard distance(nearest, start, size) < 24 else { return }
                        dragging = nearest
                        model.selected = nearest
                    }
                    guard let i = dragging, drag.translation != .zero else { return }
                    var band = model.bands[i]
                    band.frequency = frequency(at: ((drag.location.x - inset) / (size.width - 2 * inset)).clamped(to: 0...1))
                    band.gain = Float((0.5 - drag.location.y / size.height) * 2 * span).clamped(to: Band.gains)
                    model.bands[i] = band
                }
                .onEnded { _ in dragging = nil })
        }
        .background(.quaternary.opacity(0.5), in: RoundedRectangle(cornerRadius: 8))
        .accessibilityHidden(true)
    }

    private let inset: CGFloat = 12

    private func x(_ hz: Float, _ size: CGSize) -> CGFloat { inset + logPosition(of: hz) * (size.width - 2 * inset) }
    private func y(_ dB: Float, _ size: CGSize) -> CGFloat { size.height * (0.5 - CGFloat(dB) / (2 * span)) }
    private func point(for band: Band, in size: CGSize) -> CGPoint {
        CGPoint(x: x(band.frequency, size), y: y(band.gain, size))
    }
    private func distance(_ i: Int, _ p: CGPoint, _ size: CGSize) -> CGFloat {
        let q = point(for: model.bands[i], in: size)
        return hypot(p.x - q.x, p.y - q.y)
    }

    private func draw(_ context: GraphicsContext, _ size: CGSize) {
        for dB: Float in [-12, -6, 0, 6, 12] {
            var line = Path()
            line.move(to: CGPoint(x: 0, y: y(dB, size)))
            line.addLine(to: CGPoint(x: size.width, y: y(dB, size)))
            context.stroke(line, with: .color(.primary.opacity(dB == 0 ? 0.25 : 0.08)))
        }
        for hz: Float in [500, 1_000, 2_000, 5_000, 10_000] {
            var line = Path()
            line.move(to: CGPoint(x: x(hz, size), y: 0))
            line.addLine(to: CGPoint(x: x(hz, size), y: size.height))
            context.stroke(line, with: .color(.primary.opacity(0.08)))
            let text = hz >= 1_000 ? "\(Int(hz / 1_000))k" : "\(Int(hz))"
            context.draw(Text(text).font(.caption2).foregroundStyle(.secondary),
                         at: CGPoint(x: x(hz, size) + 3, y: size.height - 3), anchor: .bottomLeading)
        }
        var curve = Path()
        for step in 0...240 {
            let hz = frequency(at: CGFloat(step) / 240)
            let p = CGPoint(x: x(hz, size), y: y(model.response(at: Double(hz)), size))
            if step == 0 { curve.move(to: p) } else { curve.addLine(to: p) }
        }
        context.stroke(curve, with: .color(.accentColor), lineWidth: 2)
    }
}

struct BandColumn: View {
    @ObservedObject var model: EQModel
    let index: Int
    var compact = false
    private var height: CGFloat { compact ? 100 : 130 }
    private let knob: CGFloat = 16

    private var band: Band { model.bands[index] }

    var body: some View {
        let isSelected = !compact && model.selected == index
        VStack(spacing: 6) {
            Text(label(dB: band.gain)).monospacedDigit()
            track
            Text(label(hz: band.frequency)).monospacedDigit().foregroundStyle(.secondary)
        }
        .font(.caption)
        .padding(.vertical, 6)
        .frame(maxWidth: .infinity)
        .background(isSelected ? AnyShapeStyle(.quaternary.opacity(0.6)) : AnyShapeStyle(.clear), in: RoundedRectangle(cornerRadius: 8))
        .contentShape(Rectangle())
        .onTapGesture { model.selected = index }
        .accessibilityElement()
        .accessibilityLabel("Band \(index + 1), \(label(hz: band.frequency)) hertz")
        .accessibilityValue("\(label(dB: band.gain)) decibels")
        .accessibilityAdjustableAction { direction in
            model.selected = index
            model.bands[index].gain = (band.gain + (direction == .increment ? 1 : -1)).clamped(to: Band.gains)
        }
    }

    private var track: some View {
        let travel = height - knob
        let offset = -CGFloat(band.gain / Band.gains.upperBound) * travel / 2
        return ZStack {
            Capsule().fill(.quaternary).frame(width: 4)
            Capsule().fill(bandColors[index]).frame(width: 4, height: abs(offset)).offset(y: offset / 2)
            Circle().fill(.white).shadow(radius: 1.5).frame(width: knob, height: knob).offset(y: offset)
        }
        .frame(width: 44, height: height)
        .contentShape(Rectangle())
        .gesture(DragGesture(minimumDistance: 2).onChanged { drag in
            model.selected = index
            let gain = Float((height / 2 - drag.location.y) / (travel / 2)) * Band.gains.upperBound
            model.bands[index].gain = abs(gain) < 0.4 ? 0 : gain.clamped(to: Band.gains)
        })
        .simultaneousGesture(TapGesture(count: 2).onEnded { model.bands[index].gain = 0 })
        .help("Drag to change gain, double-click to reset")
    }
}
