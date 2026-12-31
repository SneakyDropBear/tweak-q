import AppKit
import Combine
import CoreImage.CIFilterBuiltins
import Network
import SystemConfiguration

/// Lets a phone control this Mac over the local network, from the web remote or the iPhone app.
@MainActor
final class RemoteServer: ObservableObject {
    enum Status: Equatable { case off, starting, on, failed(String) }

    @Published var isOn = UserDefaults.standard.bool(forKey: "remote") {
        didSet {
            UserDefaults.standard.set(isOn, forKey: "remote")
            isOn ? start() : stop()
        }
    }
    @Published private(set) var status = Status.off
    @Published private(set) var phones = 0
    @Published private(set) var code: String

    private let model: EQModel
    private let devices: AudioDevices
    private var listener: NWListener?
    private var web: WebServer?
    private var awake: NSObjectProtocol?
    private var links: [ObjectIdentifier: RemoteLink] = [:]
    private var ready = Set<ObjectIdentifier>()
    private var changes: AnyCancellable?

    init(model: EQModel, devices: AudioDevices) {
        self.model = model
        self.devices = devices
        code = UserDefaults.standard.string(forKey: "pairingCode") ?? ""
        if code.isEmpty { makeCode() }
        changes = model.objectWillChange.merge(with: devices.objectWillChange)
            .throttle(for: .milliseconds(50), scheduler: DispatchQueue.main, latest: true)
            .receive(on: DispatchQueue.main)
            .sink { [weak self] in MainActor.assumeIsolated { self?.broadcast() } }
    }

    /// Disconnects every phone, since the old code no longer works.
    func newCode() {
        makeCode()
        if isOn { start() }
    }

    private func makeCode() {
        // No 0, O, 1, I, L or U, which are easy to misread.
        code = String((0..<8).map { _ in "ABCDEFGHJKMNPQRSTVWXYZ23456789".randomElement()! })
        UserDefaults.standard.set(code, forKey: "pairingCode")
    }

    var displayCode: String { "\(code.prefix(4))-\(code.suffix(4))" }

    var macName: String { SCDynamicStoreCopyComputerName(nil, nil) as String? ?? "Mac" }

    var address: String { "http://\(SCDynamicStoreCopyLocalHostName(nil) as String? ?? "localhost").local:\(WebServer.port)" }

    /// Opens the web remote, already paired. Browsers never send the part after # over the network.
    var qrCode: NSImage? {
        let filter = CIFilter.qrCodeGenerator()
        filter.message = Data("\(address)/#\(code)".utf8)
        guard let output = filter.outputImage?.transformed(by: CGAffineTransform(scaleX: 8, y: 8)),
              let image = CIContext().createCGImage(output, from: output.extent) else { return nil }
        return NSImage(cgImage: image, size: output.extent.size)
    }

    func startIfOn() { if isOn { start() } }

    private func start() {
        stop()
        let parameters = Remote.parameters(code: code)
        parameters.acceptLocalOnly = true
        do {
            let listener = try NWListener(using: parameters)
            listener.service = NWListener.Service(name: macName, type: Remote.service)
            listener.stateUpdateHandler = { [weak self, weak listener] state in
                MainActor.assumeIsolated {
                    guard let self, self.listener === listener else { return }
                    switch state {
                    case .ready: if self.status == .starting { self.status = .on }
                    case .failed(let error), .waiting(let error): self.status = .failed(error.localizedDescription)
                    default: break
                    }
                }
            }
            listener.newConnectionHandler = { [weak self] connection in MainActor.assumeIsolated { self?.accept(connection) } }
            // The screen can still turn off; only idle sleep is held back, so the phone can always reach the Mac.
            awake = ProcessInfo.processInfo.beginActivity(options: .idleSystemSleepDisabled, reason: "iPhone remote is on")
            status = .starting
            self.listener = listener
            listener.start(queue: .main)
            let web = WebServer(code: code, state: { [unowned self] in self.state }, apply: { [unowned self] in self.apply($0) })
            self.web = web
            web.onFailure = { [weak self] in self?.status = .failed($0) }
            web.start()
        } catch {
            status = .failed(error.localizedDescription)
        }
    }

    private func stop() {
        listener?.cancel()
        listener = nil
        web?.stop()
        web = nil
        if let awake { ProcessInfo.processInfo.endActivity(awake) }
        awake = nil
        links.values.forEach { $0.close() }
        links = [:]
        ready = []
        phones = 0
        status = .off
    }

    private func accept(_ connection: NWConnection) {
        guard links.count < 16 else { return connection.cancel() }
        let link = RemoteLink(connection), id = ObjectIdentifier(link)
        links[id] = link
        link.onState = { [weak self, weak link] state in
            switch state {
            case .ready:
                self?.ready.insert(id)
                self?.phones = self?.ready.count ?? 0
            case .failed, .waiting, .cancelled:
                link?.close()
                self?.drop(id)
            default: break
            }
        }
        link.onMessage = { [weak self, weak link] data in
            guard let self, let link, let change = try? JSONDecoder().decode(RemoteChange.self, from: data) else { return }
            if change == RemoteChange() { return link.send(self.state) }
            self.apply(change)
        }
        link.start()
        // Drops devices that connect but never prove they have the code.
        DispatchQueue.main.asyncAfter(deadline: .now() + 5) { [weak self, weak link] in
            MainActor.assumeIsolated {
                guard let self, let link, !self.ready.contains(id) else { return }
                link.close()
                self.drop(id)
            }
        }
    }

    private func drop(_ id: ObjectIdentifier) {
        links[id] = nil
        ready.remove(id)
        phones = ready.count
    }

    private var state: RemoteState { model.remoteState(volume: devices.volume, muted: devices.muted) }

    private func apply(_ change: RemoteChange) {
        model.apply(change)
        if let value = change.volume { devices.setVolume(value.clamped(to: 0...1)) }
        if let value = change.muted { devices.setMuted(value) }
    }

    private func broadcast() {
        guard !ready.isEmpty else { return }
        let state = state
        ready.forEach { links[$0]?.send(state) }
    }
}

extension EQModel {
    func remoteState(volume: Float?, muted: Bool?) -> RemoteState {
        var output = ""
        if case .running(let device) = status { output = device }
        return RemoteState(enabled: enabled, bands: bands, preamp: preamp, headroom: headroom, pan: pan, preventClipping: preventClipping,
                           preset: presetName, presets: (Preset.builtIn + custom).map(\.name), output: output, volume: volume, muted: muted)
    }

    func apply(_ change: RemoteChange) {
        if let on = change.enabled, on != enabled { enabled = on }
        if let value = change.preamp { preamp = value.clamped(to: -12...12) }
        if let value = change.pan { pan = value.clamped(to: -1...1) }
        if let value = change.preventClipping { preventClipping = value }
        if let name = change.preset, let preset = (Preset.builtIn + custom).first(where: { $0.name == name }) { bands = preset.bands }
        for (index, band) in change.bands ?? [:] where bands.indices.contains(index) {
            bands[index] = Band(frequency: band.frequency.clamped(to: Band.frequencies), gain: band.gain.clamped(to: Band.gains),
                                q: band.q.clamped(to: Band.qs))
        }
    }
}
