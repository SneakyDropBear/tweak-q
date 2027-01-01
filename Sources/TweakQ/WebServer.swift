import AppKit
import Network

/// Serves the web remote to browsers on the local network. Changing or reading anything needs the pairing code.
@MainActor
final class WebServer {
    static let port: UInt16 = 8377
    var onFailure: (String) -> Void = { _ in }
    private let code: String
    private let state: () -> RemoteState
    private let apply: (RemoteChange) -> Void
    private let queue = DispatchQueue(label: "tweakq.web")
    private var listener: NWListener?
    private var connections: [ObjectIdentifier: NWConnection] = [:]

    init(code: String, state: @escaping () -> RemoteState, apply: @escaping (RemoteChange) -> Void) {
        self.code = code
        self.state = state
        self.apply = apply
    }

    func start() {
        let parameters = NWParameters.tcp
        parameters.acceptLocalOnly = true
        parameters.allowLocalEndpointReuse = true
        parameters.prohibitedInterfaceTypes = [.cellular]
        do {
            let listener = try NWListener(using: parameters, on: NWEndpoint.Port(rawValue: Self.port)!)
            listener.stateUpdateHandler = { [weak self] state in
                switch state {
                case .failed(let error), .waiting(let error):
                    DispatchQueue.main.async { MainActor.assumeIsolated { self?.onFailure(error.localizedDescription) } }
                default: break
                }
            }
            listener.newConnectionHandler = { [weak self] connection in
                DispatchQueue.main.async { MainActor.assumeIsolated { self?.accept(connection) } }
            }
            self.listener = listener
            listener.start(queue: queue)
        } catch {
            onFailure(error.localizedDescription)
        }
    }

    func stop() {
        onFailure = { _ in }
        listener?.cancel()
        listener = nil
        connections.values.forEach { $0.cancel() }
        connections = [:]
    }

    private func accept(_ connection: NWConnection) {
        guard listener != nil, connections.count < 32 else { return connection.cancel() }
        let id = ObjectIdentifier(connection)
        connections[id] = connection
        connection.stateUpdateHandler = { [weak self] state in
            switch state {
            case .cancelled, .failed: DispatchQueue.main.async { MainActor.assumeIsolated { self?.connections[id] = nil } }
            default: break
            }
        }
        connection.start(queue: queue)
        queue.asyncAfter(deadline: .now() + 10) { connection.cancel() }
        receive(connection, Data())
    }

    nonisolated private func receive(_ connection: NWConnection, _ buffer: Data) {
        connection.receive(minimumIncompleteLength: 1, maximumLength: 16_384) { [weak self] data, _, isComplete, error in
            guard let self, error == nil else { return connection.cancel() }
            let buffer = buffer + (data ?? Data())
            if let request = Request(buffer) {
                DispatchQueue.main.async { MainActor.assumeIsolated { self.respond(to: request, on: connection) } }
            } else if isComplete || buffer.count > 32_768 {
                connection.cancel()
            } else {
                self.receive(connection, buffer)
            }
        }
    }

    private func respond(to request: Request, on connection: NWConnection) {
        switch (request.method, request.path) {
        case ("GET", "/"):
            send(connection, 200, "text/html; charset=utf-8", Data(remotePage.utf8))
        case ("GET", "/icon.png"):
            send(connection, 200, "image/png", icon)
        case ("GET", "/icon-512.png"):
            send(connection, 200, "image/png", largeIcon)
        case ("GET", "/manifest.webmanifest"):
            send(connection, 200, "application/manifest+json", Data(remoteManifest.utf8))
        case ("GET", "/state"), ("POST", "/set"):
            // A custom header also stops other websites from calling this: browsers won't send it across sites.
            guard isPaired(request.headers["x-tweak-q"]) else {
                // Slow enough that guessing the code isn't practical.
                queue.asyncAfter(deadline: .now() + 1) { [weak self] in
                    self?.send(connection, 401, "application/json", Data("{}".utf8))
                }
                return
            }
            if request.method == "POST" {
                guard let change = try? JSONDecoder().decode(RemoteChange.self, from: request.body) else {
                    return send(connection, 400, "application/json", Data("{}".utf8))
                }
                apply(change)
            }
            send(connection, 200, "application/json", (try? JSONEncoder().encode(state())) ?? Data())
        default:
            send(connection, 404, "text/plain", Data())
        }
    }

    private func isPaired(_ given: String?) -> Bool {
        let given = Array((given ?? "").utf8), expected = Array(code.utf8)
        guard given.count == expected.count else { return false }
        return zip(given, expected).reduce(0) { $0 | ($1.0 ^ $1.1) } == 0
    }

    private lazy var icon = Self.icon(size: 180)
    private lazy var largeIcon = Self.icon(size: 512)

    private static func icon(size: Int) -> Data {
        let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: size, pixelsHigh: size, bitsPerSample: 8, samplesPerPixel: 4,
                                   hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
        NSColor.black.setFill()
        let full = NSRect(x: 0, y: 0, width: size, height: size)
        full.fill()
        // Drawn oversize so the Mac icon's margin doesn't show inside the iPhone's own rounded shape.
        NSApp.applicationIconImage.draw(in: full.insetBy(dx: -CGFloat(size) * 0.122, dy: -CGFloat(size) * 0.122))
        NSGraphicsContext.restoreGraphicsState()
        return rep.representation(using: .png, properties: [:]) ?? Data()
    }

    nonisolated private func send(_ connection: NWConnection, _ status: Int, _ type: String, _ body: Data) {
        let head = """
        HTTP/1.1 \(status) \(status == 200 ? "OK" : "Error")\r
        Content-Type: \(type)\r
        Content-Length: \(body.count)\r
        Cache-Control: no-store\r
        X-Content-Type-Options: nosniff\r
        X-Frame-Options: DENY\r
        Referrer-Policy: no-referrer\r
        Connection: close\r
        \r

        """
        connection.send(content: Data(head.utf8) + body, isComplete: true, completion: .contentProcessed { _ in connection.cancel() })
    }
}

private struct Request {
    let method: String, path: String
    let headers: [String: String]
    let body: Data

    /// Nil until the whole request has arrived.
    init?(_ data: Data) {
        guard let end = data.range(of: Data("\r\n\r\n".utf8)) else { return nil }
        let lines = String(decoding: data[..<end.lowerBound], as: UTF8.self).components(separatedBy: "\r\n")
        let first = lines[0].split(separator: " ")
        method = first.first.map(String.init) ?? ""
        path = first.count > 1 ? String(first[1].prefix { $0 != "?" }) : ""
        var headers: [String: String] = [:]
        for line in lines.dropFirst() {
            guard let colon = line.firstIndex(of: ":") else { continue }
            headers[line[..<colon].lowercased()] = line[line.index(after: colon)...].trimmingCharacters(in: .whitespaces)
        }
        self.headers = headers
        let length = max(0, Int(headers["content-length"] ?? "") ?? 0)
        guard data.count - end.upperBound >= length else { return nil }
        body = Data(data[end.upperBound...].prefix(length))
    }
}
