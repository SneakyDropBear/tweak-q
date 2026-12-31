// Shared by the Mac app and the iPhone app.
import CommonCrypto
import Foundation
import Network

struct Band: Codable, Equatable {
    var frequency: Float
    var gain: Float
    var q: Float

    static let frequencies: ClosedRange<Float> = 300...20_000
    static let gains: ClosedRange<Float> = -12...12
    static let qs: ClosedRange<Float> = 0.3...10
}

struct RemoteState: Codable, Equatable {
    var enabled: Bool, bands: [Band], preamp: Float, headroom: Float, pan: Float
    var preventClipping: Bool, preset: String, presets: [String], output: String
    /// Nil when the Mac can't set this output's volume or mute.
    var volume: Float?, muted: Bool?
}

/// Only what the phone changed. An empty change asks for the current state.
struct RemoteChange: Codable, Equatable {
    var enabled: Bool?, bands: [Int: Band]?, preamp: Float?, pan: Float?
    var preventClipping: Bool?, preset: String?, volume: Float?, muted: Bool?
}

enum Remote {
    static let service = "_tweakq._tcp"

    static func clean(_ code: String) -> String {
        String(code.uppercased().filter { $0.isASCII && ($0.isLetter || $0.isNumber) })
    }

    /// TLS keyed by the pairing code: without the code a device can neither connect nor read the traffic.
    static func parameters(code: String) -> NWParameters {
        let tls = NWProtocolTLS.Options(), options = tls.securityProtocolOptions
        let secret = key(for: code).withUnsafeBytes { DispatchData(bytes: $0) }
        let identity = Data("Tweak Q".utf8).withUnsafeBytes { DispatchData(bytes: $0) }
        sec_protocol_options_add_pre_shared_key(options, secret as __DispatchData, identity as __DispatchData)
        sec_protocol_options_append_tls_ciphersuite(options, tls_ciphersuite_t(rawValue: UInt16(TLS_PSK_WITH_AES_128_GCM_SHA256))!)
        sec_protocol_options_set_min_tls_protocol_version(options, .TLSv12)
        sec_protocol_options_set_max_tls_protocol_version(options, .TLSv12)
        let tcp = NWProtocolTCP.Options()
        tcp.noDelay = true
        tcp.connectionTimeout = 5
        let parameters = NWParameters(tls: tls, tcp: tcp)
        parameters.prohibitedInterfaceTypes = [.cellular]
        parameters.includePeerToPeer = false
        return parameters
    }

    /// Slow on purpose, so a recorded connection can't be used to work out the short code.
    private static func key(for code: String) -> Data {
        var key = [UInt8](repeating: 0, count: 32)
        let salt = Array("Tweak Q remote".utf8)
        CCKeyDerivationPBKDF(CCPBKDFAlgorithm(kCCPBKDF2), code, code.utf8.count, salt, salt.count,
                             CCPseudoRandomAlgorithm(kCCPRFHmacAlgSHA256), 300_000, &key, key.count)
        return Data(key)
    }
}

/// One JSON message per line.
@MainActor
final class RemoteLink {
    let connection: NWConnection
    var onState: (NWConnection.State) -> Void = { _ in }
    var onMessage: (Data) -> Void = { _ in }
    private var buffer = Data()

    init(_ connection: NWConnection) { self.connection = connection }

    func start() {
        connection.stateUpdateHandler = { [weak self] state in MainActor.assumeIsolated { self?.onState(state) } }
        connection.start(queue: .main)
        receive()
    }

    func close() {
        onState = { _ in }
        onMessage = { _ in }
        connection.cancel()
    }

    func send<T: Encodable>(_ message: T, done: @escaping @MainActor () -> Void = {}) {
        guard let data = try? JSONEncoder().encode(message) else { return }
        connection.send(content: data + Data("\n".utf8), completion: .contentProcessed { _ in MainActor.assumeIsolated { done() } })
    }

    private func receive() {
        connection.receive(minimumIncompleteLength: 1, maximumLength: 16_384) { [weak self] data, _, isComplete, error in
            MainActor.assumeIsolated {
                guard let self else { return }
                self.buffer += data ?? Data()
                while let end = self.buffer.firstIndex(of: 10) {
                    let line = Data(self.buffer[..<end])
                    self.buffer = Data(self.buffer[(end + 1)...])
                    self.onMessage(line)
                }
                if error != nil || isComplete || self.buffer.count > 65_536 {
                    self.connection.cancel()
                } else {
                    self.receive()
                }
            }
        }
    }
}
