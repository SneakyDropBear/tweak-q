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

    private struct Snapshot {
        var outputs: [AudioDevice], inputs: [AudioDevice]
        var output: AudioObjectID, input: AudioObjectID
    }

    // Core Audio can block, so it is never called on the main thread.
    private let queue = DispatchQueue(label: "tweakq.devices")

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

    nonisolated private func publish(_ s: Snapshot) {
        DispatchQueue.main.async {
            MainActor.assumeIsolated { (self.outputs, self.inputs, self.output, self.input) = (s.outputs, s.inputs, s.output, s.input) }
        }
    }

    nonisolated private static func snapshot() -> Snapshot {
        let system = AudioObjectID(kAudioObjectSystemObject)
        let all = readIDs(system, kAudioHardwarePropertyDevices)
        return Snapshot(outputs: devices(all, kAudioObjectPropertyScopeOutput),
                        inputs: devices(all, kAudioObjectPropertyScopeInput),
                        output: (try? read(system, kAudioHardwarePropertyDefaultOutputDevice, AudioObjectID(0))) ?? 0,
                        input: (try? read(system, kAudioHardwarePropertyDefaultInputDevice, AudioObjectID(0))) ?? 0)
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
