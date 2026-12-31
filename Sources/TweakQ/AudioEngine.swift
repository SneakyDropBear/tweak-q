import AppKit
import CEQ
import CoreAudio
import OSLog

private let log = Logger(subsystem: "local.tweakq", category: "audio")

struct AudioError: LocalizedError {
    let step: String
    let status: OSStatus
    var errorDescription: String? { "\(step) failed (\(status))" }
}

private func check(_ status: OSStatus, _ step: String) throws {
    if status != noErr { throw AudioError(step: step, status: status) }
}

func address(_ selector: AudioObjectPropertySelector,
                     _ scope: AudioObjectPropertyScope = kAudioObjectPropertyScopeGlobal) -> AudioObjectPropertyAddress {
    AudioObjectPropertyAddress(mSelector: selector, mScope: scope, mElement: kAudioObjectPropertyElementMain)
}

func read<T>(_ object: AudioObjectID, _ selector: AudioObjectPropertySelector, _ initial: T,
                     scope: AudioObjectPropertyScope = kAudioObjectPropertyScopeGlobal) throws -> T {
    var addr = address(selector, scope)
    var value = initial
    var size = UInt32(MemoryLayout<T>.size)
    try withUnsafeMutablePointer(to: &value) {
        try check(AudioObjectGetPropertyData(object, &addr, 0, nil, &size, $0), "Reading audio property")
    }
    return value
}

func readIDs(_ object: AudioObjectID, _ selector: AudioObjectPropertySelector,
                     scope: AudioObjectPropertyScope = kAudioObjectPropertyScopeGlobal) -> [AudioObjectID] {
    var addr = address(selector, scope)
    var size: UInt32 = 0
    guard AudioObjectGetPropertyDataSize(object, &addr, 0, nil, &size) == noErr, size > 0 else { return [] }
    var ids = [AudioObjectID](repeating: 0, count: Int(size) / MemoryLayout<AudioObjectID>.size)
    guard AudioObjectGetPropertyData(object, &addr, 0, nil, &size, &ids) == noErr else { return [] }
    return Array(ids.prefix(Int(size) / MemoryLayout<AudioObjectID>.size))
}

func readString(_ object: AudioObjectID, _ selector: AudioObjectPropertySelector) throws -> String {
    try read(object, selector, "" as CFString) as String
}

/// Taps everything the Mac is playing, mutes the original, and plays the equalised copy
/// on the current output device.
final class AudioEngine {
    enum Status: Equatable {
        case off
        case starting
        case running(device: String)
        case noSignal
        case failed(String)
    }

    static let deviceUIDPrefix = "local.tweakq."

    var onStatus: (Status) -> Void = { _ in }

    let eq = EQCreate()
    private(set) var sampleRate = 48_000.0

    private let system = AudioObjectID(kAudioObjectSystemObject)
    private let queue = DispatchQueue(label: "tweakq.engine")
    private var wanted = false
    private var tap = AudioObjectID(kAudioObjectUnknown)
    private var aggregate = AudioObjectID(kAudioObjectUnknown)
    private var proc: AudioDeviceIOProcID?
    private var output = AudioObjectID(kAudioObjectUnknown)
    private var outputName = ""
    private var watchedDevices = Set<AudioObjectID>()
    private var pendingRestart: DispatchWorkItem?
    private var timer: DispatchSourceTimer?
    private var hasHeardSignal = false
    private var silentTicks = 0

    init() {
        // Any first call into Core Audio can block on the system's audio service, so none run on the main thread.
        queue.async { [self] in
            var addr = address(kAudioHardwarePropertyDefaultOutputDevice)
            AudioObjectAddPropertyListenerBlock(system, &addr, queue) { [weak self] _, _ in
                guard let self, self.wanted, self.currentOutput() != self.output else { return }
                self.scheduleRestart()
            }
        }
        NSWorkspace.shared.notificationCenter.addObserver(forName: NSWorkspace.didWakeNotification, object: nil, queue: nil) { [weak self] _ in
            self?.queue.async { self?.scheduleRestart(after: 1) }
        }
    }

    func setEnabled(_ enabled: Bool) {
        queue.async { [self] in
            wanted = enabled
            pendingRestart?.cancel()
            if enabled { report(.starting); start() } else { stop(); report(.off) }
        }
    }

    /// Starting audio blocks while macOS asks for permission, so don't let that hold up quitting.
    /// The tap is private to this process: if time runs out, macOS removes it on exit.
    func shutDown() {
        let done = DispatchSemaphore(value: 0)
        queue.async { [self] in wanted = false; stop(); done.signal() }
        _ = done.wait(timeout: .now() + 1)
    }

    private func report(_ status: Status) {
        DispatchQueue.main.async { self.onStatus(status) }
    }

    private func currentOutput() -> AudioObjectID {
        (try? read(system, kAudioHardwarePropertyDefaultOutputDevice, AudioObjectID(0))) ?? 0
    }

    private func scheduleRestart(after delay: Double = 0.3) {
        pendingRestart?.cancel()
        let item = DispatchWorkItem { [weak self] in
            guard let self, self.wanted else { return }
            self.start()
        }
        pendingRestart = item
        queue.asyncAfter(deadline: .now() + delay, execute: item)
    }

    private func start() {
        stop()
        do {
            try build()
            log.notice("Running on \(self.outputName, privacy: .public) at \(self.sampleRate) Hz")
            report(hasHeardSignal || silentTicks < 3 ? .running(device: outputName) : .noSignal)
            startMonitor()
        } catch {
            log.error("\(error.localizedDescription, privacy: .public)")
            stop()
            report(.failed(error.localizedDescription))
            scheduleRestart(after: 3)
        }
    }

    private func stop() {
        timer?.cancel()
        timer = nil
        if let proc { EQStop(aggregate, proc) }
        proc = nil
        if aggregate != kAudioObjectUnknown { AudioHardwareDestroyAggregateDevice(aggregate) }
        aggregate = AudioObjectID(kAudioObjectUnknown)
        if tap != kAudioObjectUnknown { AudioHardwareDestroyProcessTap(tap) }
        tap = AudioObjectID(kAudioObjectUnknown)
    }

    private func ownProcess() throws -> AudioObjectID {
        var addr = address(kAudioHardwarePropertyTranslatePIDToProcessObject)
        var pid = getpid()
        var object = AudioObjectID(kAudioObjectUnknown)
        var size = UInt32(MemoryLayout<AudioObjectID>.size)
        try check(AudioObjectGetPropertyData(system, &addr, UInt32(MemoryLayout<pid_t>.size), &pid, &size, &object), "Finding own process")
        // Without this exclusion the app would tap and mute its own output.
        guard object != kAudioObjectUnknown else { throw AudioError(step: "Finding own process", status: 0) }
        return object
    }

    private func build() throws {
        output = currentOutput()
        guard output != kAudioObjectUnknown else { throw AudioError(step: "Finding an output device", status: 0) }
        outputName = try readString(output, kAudioObjectPropertyName)
        let uid = try readString(output, kAudioDevicePropertyDeviceUID)
        watchSampleRate(of: output)

        let description = CATapDescription(stereoGlobalTapButExcludeProcesses: [try ownProcess()])
        description.name = "Tweak Q"
        description.isPrivate = true
        description.muteBehavior = .mutedWhenTapped
        try check(AudioHardwareCreateProcessTap(description, &tap), "Creating the audio tap")

        let config: [String: Any] = [
            kAudioAggregateDeviceNameKey: "Tweak Q",
            kAudioAggregateDeviceUIDKey: Self.deviceUIDPrefix + UUID().uuidString,
            kAudioAggregateDeviceMainSubDeviceKey: uid,
            kAudioAggregateDeviceIsPrivateKey: true,
            kAudioAggregateDeviceIsStackedKey: false,
            kAudioAggregateDeviceTapAutoStartKey: false,
            kAudioAggregateDeviceSubDeviceListKey: [[kAudioSubDeviceUIDKey: uid]],
            kAudioAggregateDeviceTapListKey: [[
                kAudioSubTapUIDKey: description.uuid.uuidString,
                kAudioSubTapDriftCompensationKey: true,
            ]],
        ]
        try check(AudioHardwareCreateAggregateDevice(config as CFDictionary, &aggregate), "Creating the output device")

        for _ in 0..<20 where readIDs(aggregate, kAudioDevicePropertyStreams, scope: kAudioObjectPropertyScopeInput).isEmpty {
            usleep(50_000)
        }

        sampleRate = try read(aggregate, kAudioDevicePropertyNominalSampleRate, 0.0)
        let stereo = (try? read(output, kAudioDevicePropertyPreferredChannelsForStereo, (UInt32(1), UInt32(2)),
                                scope: kAudioObjectPropertyScopeOutput)) ?? (1, 2)
        EQPrepare(eq, sampleRate, Int32(stereo.0) - 1, Int32(stereo.1) - 1)
        try check(EQStart(eq, aggregate, &proc), "Starting audio")
    }

    private func watchSampleRate(of device: AudioObjectID) {
        guard watchedDevices.insert(device).inserted else { return }
        var addr = address(kAudioDevicePropertyNominalSampleRate)
        AudioObjectAddPropertyListenerBlock(device, &addr, queue) { [weak self] _, _ in
            guard let self, self.wanted, device == self.output,
                  let rate = try? read(device, kAudioDevicePropertyNominalSampleRate, 0.0),
                  rate != self.sampleRate else { return }
            self.scheduleRestart()
        }
    }

    private func otherAppsArePlaying() -> Bool {
        let own = try? ownProcess()
        return readIDs(system, kAudioHardwarePropertyProcessObjectList).contains {
            $0 != own && (try? read($0, kAudioProcessPropertyIsRunningOutput, UInt32(0))) == 1
        }
    }

    /// macOS delivers silence rather than an error when audio capture isn't permitted, and a
    /// tap made before permission was granted can stay silent, so keep retrying until sound arrives.
    private func startMonitor() {
        let source = DispatchSource.makeTimerSource(queue: queue)
        source.schedule(deadline: .now() + 1, repeating: 1)
        source.setEventHandler { [weak self] in
            guard let self else { return }
            let input = EQTakeInputPeak(self.eq), output = EQTakeOutputPeak(self.eq)
            log.debug("peak in \(input) out \(output)")
            if input > 0 {
                if !self.hasHeardSignal {
                    log.notice("Receiving system audio")
                    self.report(.running(device: self.outputName))
                }
                self.hasHeardSignal = true
            } else if !self.hasHeardSignal, self.otherAppsArePlaying() {
                self.silentTicks += 1
                if self.silentTicks == 3 { self.report(.noSignal) }
                if self.silentTicks % 5 == 0 { self.start() }
            }
        }
        source.resume()
        timer = source
    }
}
