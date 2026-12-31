import Foundation
import Network

/// Finds Macs running Tweak Q on this network, and stays connected to the paired one while the app is open.
@MainActor
final class RemoteClient: ObservableObject {
    enum Phase: Equatable { case looking, connecting, connected, wrongCode }

    @Published private(set) var phase = Phase.looking
    @Published private(set) var macs: [String] = []
    @Published private(set) var blocked = false
    @Published private(set) var state: RemoteState?
    @Published private(set) var paired: String?

    private var code: String
    private var endpoints: [String: NWEndpoint] = [:]
    private var browser: NWBrowser?
    private var link: RemoteLink?
    private var lookup: NWConnection?
    private var timer: Timer?
    private var lastHeard = Date.distantPast
    private var lastTouched = Date.distantPast
    private var queued = RemoteChange()
    private var sending = false

    init() {
        paired = UserDefaults.standard.string(forKey: "mac")
        code = UserDefaults.standard.string(forKey: "code") ?? ""
    }

    func start() {
        guard browser == nil else { return }
        let parameters = NWParameters()
        parameters.prohibitedInterfaceTypes = [.cellular]
        let browser = NWBrowser(for: .bonjour(type: Remote.service, domain: "local."), using: parameters)
        browser.stateUpdateHandler = { [weak self, weak browser] state in
            MainActor.assumeIsolated {
                guard let self, let browser, self.browser === browser else { return }
                switch state {
                case .ready: self.blocked = false
                // iOS reports a refused Local Network permission this way.
                case .waiting(.dns(let error)): self.blocked = error == DNSServiceErrorType(kDNSServiceErr_PolicyDenied)
                case .failed:
                    self.stop()
                    self.start()
                default: break
                }
            }
        }
        browser.browseResultsChangedHandler = { [weak self] results, _ in
            MainActor.assumeIsolated {
                guard let self else { return }
                self.endpoints = [:]
                for result in results {
                    if case .service(let name, _, _, _) = result.endpoint { self.endpoints[name] = result.endpoint }
                }
                self.macs = self.endpoints.keys.sorted()
                self.connectIfPossible()
            }
        }
        self.browser = browser
        browser.start(queue: .main)
        timer = Timer.scheduledTimer(withTimeInterval: 2, repeats: true) { [weak self] _ in MainActor.assumeIsolated { self?.tick() } }
    }

    func stop() {
        browser?.cancel()
        browser = nil
        timer?.invalidate()
        disconnect()
    }

    func pair(with mac: String, code: String) {
        disconnect()
        state = nil
        paired = mac
        self.code = Remote.clean(code)
        connectIfPossible()
    }

    @discardableResult
    func pair(from url: URL) -> Bool {
        guard url.scheme == "tweakq", url.host() == "pair",
              let items = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems,
              let mac = items.first(where: { $0.name == "mac" })?.value,
              let code = items.first(where: { $0.name == "code" })?.value else { return false }
        pair(with: mac, code: code)
        return true
    }

    func forget() {
        disconnect()
        state = nil
        paired = nil
        code = ""
        UserDefaults.standard.removeObject(forKey: "mac")
        UserDefaults.standard.removeObject(forKey: "code")
    }

    /// Shows the change straight away, then sends it. Anything moved while a message is going out is merged into the next one.
    func change(_ edit: (inout RemoteChange) -> Void) {
        guard phase == .connected else { return }
        lastTouched = Date()
        edit(&queued)
        if state != nil {
            if let v = queued.enabled { state!.enabled = v }
            if let v = queued.preamp { state!.preamp = v }
            if let v = queued.pan { state!.pan = v }
            if let v = queued.preventClipping { state!.preventClipping = v }
            if let v = queued.volume { state!.volume = v }
            if let v = queued.muted { state!.muted = v }
            for (index, band) in queued.bands ?? [:] where state!.bands.indices.contains(index) {
                state!.bands[index] = band
                state!.preset = "Custom"
            }
        }
        flush()
    }

    private func flush() {
        guard let link, !sending, queued != RemoteChange() else { return }
        sending = true
        link.send(queued) { [weak self, weak link] in
            guard let self, self.link === link else { return }
            self.sending = false
            self.flush()
        }
        queued = RemoteChange()
    }

    private func connectIfPossible() {
        guard link == nil, lookup == nil, phase != .wrongCode, let paired, !code.isEmpty, let service = endpoints[paired] else { return }
        phase = .connecting
        lastHeard = Date()
        // Connecting to a Bonjour name hides a refused code: the system just keeps retrying. So find the address first.
        let tcp = NWProtocolTCP.Options()
        tcp.connectionTimeout = 5
        let parameters = NWParameters(tls: nil, tcp: tcp)
        parameters.prohibitedInterfaceTypes = [.cellular]
        let lookup = NWConnection(to: service, using: parameters)
        self.lookup = lookup
        lookup.stateUpdateHandler = { [weak self, weak lookup] state in
            MainActor.assumeIsolated {
                guard let self, let lookup, self.lookup === lookup else { return }
                switch state {
                case .ready:
                    let address = lookup.currentPath?.remoteEndpoint
                    self.lookup = nil
                    lookup.cancel()
                    if let address { self.connect(to: address) } else { self.disconnect() }
                case .failed, .waiting: self.disconnect()
                default: break
                }
            }
        }
        lookup.start(queue: .main)
    }

    private func connect(to endpoint: NWEndpoint) {
        let link = RemoteLink(NWConnection(to: endpoint, using: Remote.parameters(code: code)))
        self.link = link
        lastHeard = Date()
        link.onState = { [weak self] state in
            guard let self else { return }
            switch state {
            case .ready: self.link?.send(RemoteChange())
            case .waiting(.tls), .failed(.tls):
                self.disconnect()
                self.phase = .wrongCode
            case .waiting, .failed, .cancelled: self.disconnect()
            default: break
            }
        }
        link.onMessage = { [weak self] data in
            guard let self, let new = try? JSONDecoder().decode(RemoteState.self, from: data) else { return }
            self.lastHeard = Date()
            if self.phase != .connected {
                self.phase = .connected
                UserDefaults.standard.set(self.paired, forKey: "mac")
                UserDefaults.standard.set(self.code, forKey: "code")
            }
            // While a finger is moving, the Mac's slightly older position would make the slider jump back.
            if Date().timeIntervalSince(self.lastTouched) < 0.5, self.state != nil {
                self.state!.headroom = new.headroom
            } else if self.state != new {
                self.state = new
            }
        }
        link.start()
    }

    private func disconnect() {
        lookup?.cancel()
        lookup = nil
        link?.close()
        link = nil
        sending = false
        queued = RemoteChange()
        phase = .looking
    }

    private func tick() {
        if link != nil || lookup != nil, Date().timeIntervalSince(lastHeard) > 6 { disconnect() }
        if phase == .connected { link?.send(RemoteChange()) }
        connectIfPossible()
    }
}
