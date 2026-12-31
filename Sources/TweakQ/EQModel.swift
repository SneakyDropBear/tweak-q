import CEQ
import ServiceManagement
import SwiftUI

struct Band: Codable, Equatable {
    var frequency: Float
    var gain: Float
    var q: Float

    static let frequencies: ClosedRange<Float> = 300...20_000
    static let gains: ClosedRange<Float> = -12...12
    static let qs: ClosedRange<Float> = 0.3...10

    static let flat: [Band] = (0..<Int(EQ_BANDS)).map { i in
        let f = 300 * pow(20_000 / 300, Float(i) / Float(EQ_BANDS - 1))
        return Band(frequency: f.rounded(), gain: 0, q: 1.2)
    }

    var c: EQBand { EQBand(frequency: frequency, gain: gain, q: q) }
}

struct Preset: Codable, Identifiable, Equatable {
    var name: String
    var bands: [Band]
    var id: String { name }

    private static func make(_ name: String, _ gains: [Float]) -> Preset {
        Preset(name: name, bands: zip(Band.flat, gains).map { Band(frequency: $0.frequency, gain: $1, q: $0.q) })
    }

    static let builtIn = [
        make("Flat", [0, 0, 0, 0, 0, 0, 0, 0]),
        make("Warm", [3, 2, 0, 0, -1, -2, -3, -3]),
        make("Bright", [-1, -1, 0, 0, 1, 3, 4, 4]),
        make("Vocal clarity", [-3, -2, 1, 3, 4, 2, 0, 0]),
        make("Smile", [4, 1, -2, -3, -1, 2, 4, 4]),
        make("Less harsh", [0, 0, 0, -2, -4, -3, -1, 0]),
    ]
}

@MainActor
final class EQModel: ObservableObject {
    @Published var enabled: Bool { didSet { save(); engine.setEnabled(enabled) } }
    @Published var bands: [Band] { didSet { apply(); save() } }
    @Published var preamp: Float { didSet { apply(); save() } }
    @Published var preventClipping: Bool { didSet { apply(); save() } }
    @Published var custom: [Preset] { didSet { save() } }
    @Published var selected = 0
    @Published private(set) var status = AudioEngine.Status.off
    @Published private(set) var headroom: Float = 0
    @Published var launchAtLogin = SMAppService.mainApp.status == .enabled {
        didSet {
            guard launchAtLogin != (SMAppService.mainApp.status == .enabled) else { return }
            do {
                if launchAtLogin { try SMAppService.mainApp.register() } else { try SMAppService.mainApp.unregister() }
            } catch {
                launchAtLogin = SMAppService.mainApp.status == .enabled
            }
        }
    }

    let engine = AudioEngine()

    private struct Saved: Codable {
        var enabled = true
        var bands = Band.flat
        var preamp: Float = 0
        var preventClipping = true
        var custom: [Preset] = []
    }

    init(start: Bool = true) {
        var saved = UserDefaults.standard.data(forKey: "state").flatMap { try? JSONDecoder().decode(Saved.self, from: $0) } ?? Saved()
        if saved.bands.count != Band.flat.count { saved.bands = Band.flat }
        enabled = saved.enabled
        bands = saved.bands
        preamp = saved.preamp
        preventClipping = saved.preventClipping
        custom = saved.custom
        engine.onStatus = { [weak self] status in MainActor.assumeIsolated { self?.status = status } }
        apply()
        if start { engine.setEnabled(enabled) }
    }

    var presetName: String {
        (Preset.builtIn + custom).first { $0.bands == bands }?.name ?? "Custom"
    }

    func response(at frequency: Double) -> Float {
        bands.map(\.c).withUnsafeBufferPointer { EQResponse($0.baseAddress!, engine.sampleRate, frequency) }
    }

    func saveCustom(named name: String) {
        let name = name.trimmingCharacters(in: .whitespaces)
        guard !name.isEmpty, !Preset.builtIn.contains(where: { $0.name == name }) else { return }
        custom.removeAll { $0.name == name }
        custom.append(Preset(name: name, bands: bands))
    }

    private func apply() {
        for (i, band) in bands.enumerated() { EQSetBand(engine.eq, Int32(i), band.c) }
        let limit = min(20_000, engine.sampleRate * 0.49)
        let peak = (0...200).map { response(at: 20 * pow(limit / 20, Double($0) / 200)) }.max() ?? 0
        headroom = preventClipping ? min(0, -(peak + preamp)) : 0
        EQSetPreamp(engine.eq, preamp + headroom)
    }

    private func save() {
        let state = Saved(enabled: enabled, bands: bands, preamp: preamp, preventClipping: preventClipping, custom: custom)
        UserDefaults.standard.set(try? JSONEncoder().encode(state), forKey: "state")
    }
}
