import AudioToolbox
import CoreAudio
import Foundation

struct AudioDevice: Identifiable, Hashable {
    let id: AudioObjectID
    let name: String
    let connection: String

    var label: String { connection.isEmpty ? name : "\(name) (\(connection))" }
}

/// The inputs and outputs macOS currently knows about, and which ones it is using.
@MainActor
final class AudioDevices: ObservableObject {
    @Published private(set) var outputs: [AudioDevice] = []
    @Published private(set) var inputs: [AudioDevice] = []
    @Published private(set) var output = AudioObjectID(kAudioObjectUnknown)
    @Published private(set) var input = AudioObjectID(kAudioObjectUnknown)
    /// Nil when the output has no volume or mute that the Mac can set, as with some interfaces and HDMI.
    @Published private(set) var volume: Float?
    @Published private(set) var muted: Bool?

    private struct Snapshot {
        var outputs: [AudioDevice], inputs: [AudioDevice]
        var output: AudioObjectID, input: AudioObjectID
        var volume: Float?, muted: Bool?
    }

    // Core Audio can block, so it is never called on the main thread.
    private let queue = DispatchQueue(label: "tweakq.devices")
    nonisolated(unsafe) private var watched = Set<AudioObjectID>() // Used on queue only.

    func start() {
        queue.async { [weak self, queue] in
            for selector in [kAudioHardwarePropertyDevices, kAudioHardwarePropertyDefaultOutputDevice, kAudioHardwarePropertyDefaultInputDevice] {
                var addr = address(selector)
                AudioObjectAddPropertyListenerBlock(AudioObjectID(kAudioObjectSystemObject), &addr, queue) { _, _ in
                    self?.publish(Self.snapshot())
                }
            }
            self?.publish(Self.snapshot())
        }
    }

    /// Changes the Mac's own sound setting. The EQ follows the output by itself.
    func select(output id: AudioObjectID) { setDefault(id, kAudioHardwarePropertyDefaultOutputDevice) }
    func select(input id: AudioObjectID) { setDefault(id, kAudioHardwarePropertyDefaultInputDevice) }

    private func setDefault(_ id: AudioObjectID, _ selector: AudioObjectPropertySelector) {
        queue.async { [weak self] in
            var addr = address(selector), id = id
            AudioObjectSetPropertyData(AudioObjectID(kAudioObjectSystemObject), &addr, 0, nil, UInt32(MemoryLayout<AudioObjectID>.size), &id)
            self?.publish(Self.snapshot())
        }
    }

    func setVolume(_ value: Float) {
        guard volume != nil else { return }
        volume = value
        let unmute = muted == true && value > 0
        if unmute { muted = false }
        let device = output
        queue.async {
            var addr = address(kAudioHardwareServiceDeviceProperty_VirtualMainVolume, kAudioObjectPropertyScopeOutput), value = value
            AudioObjectSetPropertyData(device, &addr, 0, nil, UInt32(MemoryLayout<Float>.size), &value)
            if unmute { Self.write(mute: false, to: device) }
        }
    }

    func setMuted(_ value: Bool) {
        guard muted != nil else { return }
        muted = value
        let device = output
        queue.async { Self.write(mute: value, to: device) }
    }

    nonisolated private static func write(mute: Bool, to device: AudioObjectID) {
        var addr = address(kAudioDevicePropertyMute, kAudioObjectPropertyScopeOutput), value: UInt32 = mute ? 1 : 0
        AudioObjectSetPropertyData(device, &addr, 0, nil, UInt32(MemoryLayout<UInt32>.size), &value)
    }

    nonisolated private static func canSet(_ device: AudioObjectID, _ selector: AudioObjectPropertySelector) -> Bool {
        var addr = address(selector, kAudioObjectPropertyScopeOutput), settable: DarwinBoolean = false
        return AudioObjectIsPropertySettable(device, &addr, &settable) == noErr && settable.boolValue
    }

    /// Keeps up with the volume keys and Control Centre.
    nonisolated private func watchVolume(of device: AudioObjectID) {
        guard device != kAudioObjectUnknown, watched.insert(device).inserted else { return }
        for selector in [kAudioHardwareServiceDeviceProperty_VirtualMainVolume, kAudioDevicePropertyMute] {
            var addr = address(selector, kAudioObjectPropertyScopeOutput)
            AudioObjectAddPropertyListenerBlock(device, &addr, queue) { [weak self] _, _ in self?.publish(Self.snapshot()) }
        }
    }

    nonisolated private func publish(_ s: Snapshot) {
        watchVolume(of: s.output)
        DispatchQueue.main.async {
            MainActor.assumeIsolated {
                (self.outputs, self.inputs, self.output, self.input) = (s.outputs, s.inputs, s.output, s.input)
                (self.volume, self.muted) = (s.volume, s.muted)
            }
        }
    }

    nonisolated private static func snapshot() -> Snapshot {
        let system = AudioObjectID(kAudioObjectSystemObject)
        let all = readIDs(system, kAudioHardwarePropertyDevices)
        let output = (try? read(system, kAudioHardwarePropertyDefaultOutputDevice, AudioObjectID(0))) ?? 0
        let out = kAudioObjectPropertyScopeOutput
        let volume = canSet(output, kAudioHardwareServiceDeviceProperty_VirtualMainVolume)
            ? try? read(output, kAudioHardwareServiceDeviceProperty_VirtualMainVolume, Float(0), scope: out) : nil
        let muted = canSet(output, kAudioDevicePropertyMute) ? try? read(output, kAudioDevicePropertyMute, UInt32(0), scope: out) == 1 : nil
        return Snapshot(outputs: devices(all, kAudioObjectPropertyScopeOutput),
                        inputs: devices(all, kAudioObjectPropertyScopeInput),
                        output: output,
                        input: (try? read(system, kAudioHardwarePropertyDefaultInputDevice, AudioObjectID(0))) ?? 0,
                        volume: volume, muted: muted)
    }

    nonisolated private static func devices(_ ids: [AudioObjectID], _ scope: AudioObjectPropertyScope) -> [AudioDevice] {
        ids.compactMap { id in
            guard !readIDs(id, kAudioDevicePropertyStreams, scope: scope).isEmpty,
                  (try? read(id, kAudioDevicePropertyDeviceCanBeDefaultDevice, UInt32(0), scope: scope)) == 1,
                  let uid = try? readString(id, kAudioDevicePropertyDeviceUID), !uid.hasPrefix(AudioEngine.deviceUIDPrefix),
                  let name = try? readString(id, kAudioObjectPropertyName) else { return nil }
            let transport = (try? read(id, kAudioDevicePropertyTransportType, UInt32(0))) ?? 0
            return AudioDevice(id: id, name: name, connection: connection(transport))
        }
        .sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
    }

    nonisolated private static func connection(_ transport: UInt32) -> String {
        switch transport {
        case kAudioDeviceTransportTypeBuiltIn: "Built-in"
        case kAudioDeviceTransportTypeUSB: "USB"
        case kAudioDeviceTransportTypeThunderbolt: "Thunderbolt"
        case kAudioDeviceTransportTypeBluetooth, kAudioDeviceTransportTypeBluetoothLE: "Bluetooth"
        case kAudioDeviceTransportTypeHDMI: "HDMI"
        case kAudioDeviceTransportTypeDisplayPort: "DisplayPort"
        case kAudioDeviceTransportTypeAirPlay: "AirPlay"
        case kAudioDeviceTransportTypeAVB: "AVB"
        case kAudioDeviceTransportTypePCI: "PCI"
        case kAudioDeviceTransportTypeFireWire: "FireWire"
        case kAudioDeviceTransportTypeContinuityCaptureWired, kAudioDeviceTransportTypeContinuityCaptureWireless: "iPhone"
        case kAudioDeviceTransportTypeAggregate, kAudioDeviceTransportTypeVirtual: "Virtual"
        default: ""
        }
    }
}
