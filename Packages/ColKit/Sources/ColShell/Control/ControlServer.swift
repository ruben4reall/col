import Foundation

struct HTTPRequest: Sendable {
    var method: String
    var path: String
    var query: [String: String]
    var body: Data
    /// Says when the client goes away before its answer, for a route that makes it wait.
    var hangUp: HangUp? = nil
}

/// The client of a request that waits went away: the hook was stopped, because the agent took the user's answer in
/// its own window. Told once, on the main actor.
final class HangUp: @unchecked Sendable {
    private let lock = NSLock()
    private var handler: (@MainActor () -> Void)?
    private var happened = false

    @MainActor func onHangUp(_ handler: @escaping @MainActor () -> Void) {
        lock.lock()
        let already = happened
        if !already { self.handler = handler }
        lock.unlock()
        if already { handler() }
    }

    func fire() {
        lock.lock()
        guard !happened else { return lock.unlock() }
        happened = true
        let handler = self.handler
        self.handler = nil
        lock.unlock()
        guard let handler else { return }
        DispatchQueue.main.async { MainActor.assumeIsolated { handler() } }
    }
}

/// One client: answered once and closed once, and watched meanwhile for a client that goes away without waiting. A
/// client that only stops sending (half-closed) still gets its answer; the route of a waiting request is told.
private final class Connection: @unchecked Sendable {
    private let client: Int32
    private let queue: DispatchQueue
    private let lock = NSLock()
    private var source: DispatchSourceRead?
    /// The watch is over: cancelled, so the descriptor is no longer in its hands.
    private var unwatched = false
    private var answer: HTTPResponse?

    init(client: Int32, queue: DispatchQueue) {
        self.client = client
        self.queue = queue
    }

    /// Calls `left` once if the client closes its end before the answer.
    func watch(_ left: @escaping @Sendable () -> Void) {
        let client = client
        let source = DispatchSource.makeReadSource(fileDescriptor: client, queue: queue)
        source.setEventHandler {
            var bytes = [UInt8](repeating: 0, count: 512)
            let count = recv(client, &bytes, bytes.count, MSG_DONTWAIT)
            // Anything sent after the request is read and dropped; nothing at all is the client's end closing.
            if count > 0 || (count < 0 && (errno == EAGAIN || errno == EWOULDBLOCK || errno == EINTR)) { return }
            self.stopWatching(left)
        }
        source.setCancelHandler { self.watchEnded() }
        lock.lock()
        self.source = source
        lock.unlock()
        source.resume()
    }

    /// Writes the answer and closes, once: here if the watch is over, else when it ends.
    func finish(_ response: HTTPResponse) {
        lock.lock()
        guard answer == nil else { return lock.unlock() }
        answer = response
        let unwatched = unwatched
        let source = source
        lock.unlock()
        if unwatched {
            queue.async { self.send(response) }
        } else {
            source?.cancel()
        }
    }

    private func stopWatching(_ left: @Sendable () -> Void) {
        lock.lock()
        let answered = answer != nil
        let source = source
        lock.unlock()
        if !answered { left() }
        source?.cancel()
    }

    private func watchEnded() {
        lock.lock()
        unwatched = true
        // The watch and the connection held each other until now.
        source = nil
        let answer = answer
        lock.unlock()
        if let answer { send(answer) }
    }

    private func send(_ response: HTTPResponse) {
        ControlServer.write(response, to: client)
        Darwin.close(client)
    }
}

struct HTTPResponse: Sendable {
    var status: Int
    var body: Data

    static func json(_ object: Any, status: Int = 200) -> HTTPResponse {
        let data = (try? JSONSerialization.data(withJSONObject: object, options: [.sortedKeys])) ?? Data("{}".utf8)
        return HTTPResponse(status: status, body: data)
    }

    static func error(_ message: String, status: Int) -> HTTPResponse {
        json(["error": message], status: status)
    }
}

/// A tiny HTTP server on a Unix domain socket in the user's Application Support folder.
///
/// A socket file rather than a TCP port: only processes running as this user can reach it (the file is 0600), and
/// no web page can, since browsers cannot open Unix sockets. Requests are read on a background queue and routed on
/// the main actor; a route may answer later, which is how a permission request waits for the user.
final class ControlServer: @unchecked Sendable {
    typealias Respond = @Sendable (HTTPResponse) -> Void

    /// Called on the main actor for each request.
    var route: (@MainActor (HTTPRequest, @escaping Respond) -> Void)?

    /// Where it listens, settled once: `stop` removes the file this server made, whatever `COL_SOCKET` says by then.
    let socketURL: URL
    private let queue = DispatchQueue(label: "ch.rubencatalao.islet.control", attributes: .concurrent)
    private var listener: Int32 = -1
    private var source: DispatchSourceRead?

    init(socketURL: URL = ControlServer.defaultSocketURL) {
        self.socketURL = socketURL
    }

    /// `COL_SOCKET` moves it, so a development build can run beside the installed Col without taking its socket.
    static var defaultSocketURL: URL {
        if let path = ProcessInfo.processInfo.environment["COL_SOCKET"], !path.isEmpty { return URL(fileURLWithPath: path) }
        return installedSocketURL
    }

    /// The installed Col's own.
    private static var installedSocketURL: URL {
        supportFolder.appendingPathComponent("Col", isDirectory: true).appendingPathComponent("col.sock")
    }

    private static var supportFolder: URL {
        FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
    }

    func start() throws {
        let url = socketURL
        try FileManager.default.createDirectory(
            at: url.deletingLastPathComponent(), withIntermediateDirectories: true,
            attributes: [.posixPermissions: 0o700]
        )
        // A socket that answers belongs to a Col that runs: taking it would cut that one off from its agents.
        guard !Self.isAnswered(at: url) else { throw POSIXError(.EADDRINUSE) }
        guard var address = Self.address(of: url) else { throw POSIXError(.ENAMETOOLONG) }
        unlink(url.path)

        let fd = socket(AF_UNIX, SOCK_STREAM, 0)
        guard fd >= 0 else { throw POSIXError(.EIO) }
        let bound = withUnsafePointer(to: &address) {
            $0.withMemoryRebound(to: sockaddr.self, capacity: 1) { bind(fd, $0, socklen_t(MemoryLayout<sockaddr_un>.size)) }
        }
        guard bound == 0, chmod(url.path, 0o600) == 0, listen(fd, 16) == 0 else {
            close(fd)
            throw POSIXError(.EADDRINUSE)
        }
        listener = fd
        let source = DispatchSource.makeReadSource(fileDescriptor: fd, queue: queue)
        source.setEventHandler { [weak self] in self?.accept(on: fd) }
        // Closed only once no handler can run on it: its number may be another file's a moment later.
        source.setCancelHandler { close(fd) }
        source.resume()
        self.source = source
        if url == Self.installedSocketURL { Self.answerAsIslet(in: Self.supportFolder) }
    }

    /// Islet listened on Application Support/Islet/islet.sock, and scripts written for it still call there. Its
    /// folder, moved into Col's, became a link to Col's (NameChange); there, Islet's socket is a link to this one. An
    /// Islet folder that is a link elsewhere, of the user's own, is not Col's: nothing is put there.
    static func answerAsIslet(in support: URL) {
        guard NameChange.leads(support.appendingPathComponent("Islet"), to: support.appendingPathComponent("Col")) else { return }
        let socket = support.appendingPathComponent("Col/islet.sock").path
        unlink(socket)
        symlink("col.sock", socket)
    }

    func stop() {
        source?.cancel()
        // Only the Col that made the socket removes it.
        guard listener >= 0 else { return }
        listener = -1
        unlink(socketURL.path)
    }

    /// Whether a Col listens on the socket now. A file left by a Col that quit refuses the connection.
    static func isAnswered(at url: URL) -> Bool {
        guard var address = address(of: url) else { return false }
        let fd = socket(AF_UNIX, SOCK_STREAM, 0)
        guard fd >= 0 else { return false }
        defer { close(fd) }
        let connected = withUnsafePointer(to: &address) {
            $0.withMemoryRebound(to: sockaddr.self, capacity: 1) { connect(fd, $0, socklen_t(MemoryLayout<sockaddr_un>.size)) }
        }
        return connected == 0
    }

    private static func address(of url: URL) -> sockaddr_un? {
        var address = sockaddr_un()
        address.sun_family = sa_family_t(AF_UNIX)
        let path = Array(url.path.utf8CString)
        guard path.count <= MemoryLayout.size(ofValue: address.sun_path) else { return nil }
        withUnsafeMutableBytes(of: &address.sun_path) { buffer in
            path.withUnsafeBytes { buffer.copyMemory(from: $0) }
        }
        return address
    }

    private func accept(on listener: Int32) {
        let client = Darwin.accept(listener, nil, nil)
        guard client >= 0 else { return }
        var timeout = timeval(tv_sec: 5, tv_usec: 0)
        setsockopt(client, SOL_SOCKET, SO_RCVTIMEO, &timeout, socklen_t(MemoryLayout<timeval>.size))
        var noSigPipe: Int32 = 1
        setsockopt(client, SOL_SOCKET, SO_NOSIGPIPE, &noSigPipe, socklen_t(MemoryLayout<Int32>.size))
        queue.async { [weak self] in self?.serve(client) }
    }

    private func serve(_ client: Int32) {
        guard var request = Self.read(client) else {
            Self.write(.error("bad request", status: 400), to: client)
            close(client)
            return
        }
        let connection = Connection(client: client, queue: queue)
        let hangUp = HangUp()
        request.hangUp = hangUp
        connection.watch { hangUp.fire() }
        let respond: Respond = { response in connection.finish(response) }
        DispatchQueue.main.async { [weak self] in
            MainActor.assumeIsolated {
                guard let route = self?.route else { return respond(.error("unavailable", status: 503)) }
                route(request, respond)
            }
        }
    }

    private static let maximumBody = 1 << 20

    /// One request off the socket; nil for anything that is not a whole, well-formed request, which is answered 400.
    static func read(_ client: Int32) -> HTTPRequest? {
        var data = Data()
        var chunk = [UInt8](repeating: 0, count: 16_384)
        var headerEnd: Range<Data.Index>?
        while headerEnd == nil {
            let count = recv(client, &chunk, chunk.count, 0)
            guard count > 0 else { return nil }
            data.append(chunk, count: count)
            headerEnd = data.range(of: Data("\r\n\r\n".utf8))
            if data.count > 64 * 1024, headerEnd == nil { return nil }
        }
        guard let headerEnd, let head = String(data: data[..<headerEnd.lowerBound], encoding: .utf8) else { return nil }
        let lines = head.components(separatedBy: "\r\n")
        let parts = lines.first?.split(separator: " ") ?? []
        guard parts.count >= 2 else { return nil }
        var length = 0
        for line in lines.dropFirst() {
            let pair = line.split(separator: ":", maxSplits: 1)
            if pair.count == 2, pair[0].lowercased() == "content-length" {
                // A length that is not a count of bytes (negative, or not a number) makes the request a bad one.
                guard let value = Int(pair[1].trimmingCharacters(in: .whitespaces)), value >= 0 else { return nil }
                length = value
            }
        }
        guard length <= maximumBody else { return nil }
        var body = Data(data[headerEnd.upperBound...])
        while body.count < length {
            let count = recv(client, &chunk, chunk.count, 0)
            guard count > 0 else { return nil }
            body.append(chunk, count: count)
        }
        let target = URLComponents(string: String(parts[1]))
        var query: [String: String] = [:]
        target?.queryItems?.forEach { query[$0.name] = $0.value ?? "" }
        return HTTPRequest(method: String(parts[0]), path: target?.path ?? "/", query: query, body: body.prefix(length))
    }

    /// Writes a whole response; the caller closes the socket.
    static func write(_ response: HTTPResponse, to client: Int32) {
        let reason = [200: "OK", 400: "Bad Request", 404: "Not Found", 405: "Method Not Allowed", 409: "Conflict", 503: "Service Unavailable"][response.status] ?? "Status"
        var message = Data("HTTP/1.1 \(response.status) \(reason)\r\nContent-Type: application/json\r\nContent-Length: \(response.body.count)\r\nConnection: close\r\n\r\n".utf8)
        message.append(response.body)
        message.withUnsafeBytes { buffer in
            var offset = 0
            while offset < buffer.count {
                let sent = send(client, buffer.baseAddress! + offset, buffer.count - offset, 0)
                if sent <= 0 { break }
                offset += sent
            }
        }
    }
}
