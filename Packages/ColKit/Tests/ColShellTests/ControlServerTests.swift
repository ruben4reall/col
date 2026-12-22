import Foundation
import Testing
@testable import ColShell

@Suite struct ControlServerTests {
    /// What the server reads from a client that wrote `raw` and nothing more.
    private func read(_ raw: String) -> HTTPRequest? {
        var ends: [Int32] = [0, 0]
        guard socketpair(AF_UNIX, SOCK_STREAM, 0, &ends) == 0 else { return nil }
        defer { close(ends[0]) }
        let bytes = Array(raw.utf8)
        _ = bytes.withUnsafeBytes { send(ends[1], $0.baseAddress, $0.count, 0) }
        // The client is done: a body that never comes ends the read instead of waiting for it.
        close(ends[1])
        return ControlServer.read(ends[0])
    }

    /// A client that sends a request on the server's socket; `wait` keeps it open for the answer.
    private func client(_ path: String, raw: String) -> Int32 {
        let fd = socket(AF_UNIX, SOCK_STREAM, 0)
        var address = sockaddr_un()
        address.sun_family = sa_family_t(AF_UNIX)
        let bytes = Array(path.utf8CString)
        withUnsafeMutableBytes(of: &address.sun_path) { buffer in bytes.withUnsafeBytes { buffer.copyMemory(from: $0) } }
        _ = withUnsafePointer(to: &address) { $0.withMemoryRebound(to: sockaddr.self, capacity: 1) { connect(fd, $0, socklen_t(MemoryLayout<sockaddr_un>.size)) } }
        let request = Array(raw.utf8)
        _ = request.withUnsafeBytes { send(fd, $0.baseAddress, $0.count, 0) }
        return fd
    }

    @MainActor
    @Test func aClientThatLeavesBeforeItsAnswerIsNoticed() async throws {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("col-\(UUID().uuidString.prefix(8))")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        let path = folder.appendingPathComponent("col.sock").path
        let server = ControlServer(socketURL: URL(fileURLWithPath: path))
        let left = Flag()
        server.route = { request, respond in
            if request.path == "/wait" {
                request.hangUp?.onHangUp { left.set() }
            } else {
                respond(.json(["ok": true]))
            }
        }
        try server.start()
        defer { server.stop() }

        // A request answered at once still gets its answer.
        let quick = client(path, raw: "GET /now HTTP/1.1\r\nContent-Length: 0\r\n\r\n")
        // Read off the main actor, where the route answers; the wait is long for a machine busy with other tests.
        let answer = await Task.detached { () -> String in
            var timeout = timeval(tv_sec: 30, tv_usec: 0)
            setsockopt(quick, SOL_SOCKET, SO_RCVTIMEO, &timeout, socklen_t(MemoryLayout<timeval>.size))
            var bytes = [UInt8](repeating: 0, count: 512)
            let count = recv(quick, &bytes, bytes.count, 0)
            close(quick)
            return String(decoding: bytes.prefix(max(count, 0)), as: UTF8.self)
        }.value
        #expect(answer.contains("\"ok\":true"))

        // A client that stops sending once its request is out still gets its answer.
        let half = client(path, raw: "GET /now HTTP/1.1\r\nContent-Length: 0\r\n\r\n")
        shutdown(half, SHUT_WR)
        let halfAnswer = await Task.detached { () -> String in
            var timeout = timeval(tv_sec: 30, tv_usec: 0)
            setsockopt(half, SOL_SOCKET, SO_RCVTIMEO, &timeout, socklen_t(MemoryLayout<timeval>.size))
            var bytes = [UInt8](repeating: 0, count: 512)
            let count = recv(half, &bytes, bytes.count, 0)
            close(half)
            return String(decoding: bytes.prefix(max(count, 0)), as: UTF8.self)
        }.value
        #expect(halfAnswer.contains("\"ok\":true"))

        // One that waits, then goes away: the route hears of it.
        let waiting = client(path, raw: "POST /wait HTTP/1.1\r\nContent-Length: 0\r\n\r\n")
        try await Task.sleep(for: .milliseconds(150))
        #expect(!left.value)
        close(waiting)
        // Generous: on a busy machine the main thread, where routes run, may be held for seconds by other tests.
        for _ in 0..<1200 where !left.value { try await Task.sleep(for: .milliseconds(25)) }
        #expect(left.value)
    }

    /// Two servers side by side, as a development build and the installed Col: the one that stops takes its own
    /// socket away and no other.
    @Test func aServerThatStopsLeavesTheOthersTheirSocket() throws {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("col-\(UUID().uuidString.prefix(8))")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        let one = ControlServer(socketURL: folder.appendingPathComponent("one.sock"))
        let other = ControlServer(socketURL: folder.appendingPathComponent("other.sock"))
        try one.start()
        try other.start()
        other.stop()
        #expect(!FileManager.default.fileExists(atPath: other.socketURL.path))
        #expect(ControlServer.isAnswered(at: one.socketURL))
        one.stop()
        #expect(!FileManager.default.fileExists(atPath: one.socketURL.path))
    }

    @Test func readsARequestAndItsBody() throws {
        let request = try #require(read("POST /v1/activities?x=1 HTTP/1.1\r\nContent-Length: 2\r\n\r\n{}"))
        #expect(request.method == "POST")
        #expect(request.path == "/v1/activities")
        #expect(request.query == ["x": "1"])
        #expect(request.body == Data("{}".utf8))
    }

    @Test func aNegativeLengthIsABadRequest() {
        #expect(read("POST /v1/activities HTTP/1.1\r\nContent-Length: -5\r\n\r\n") == nil)
        #expect(read("POST /v1/activities HTTP/1.1\r\ncontent-length:-1\r\n\r\nabc") == nil)
    }

    @Test func aLengthThatIsNotANumberIsABadRequest() {
        #expect(read("POST /v1/activities HTTP/1.1\r\nContent-Length: five\r\n\r\n") == nil)
        #expect(read("POST /v1/activities HTTP/1.1\r\nContent-Length: 99999999999999999999\r\n\r\n") == nil)
    }

    @Test func noLengthMeansNoBody() throws {
        let request = try #require(read("GET /v1/status HTTP/1.1\r\n\r\n"))
        #expect(request.body.isEmpty)
    }
}

private final class Flag: @unchecked Sendable {
    private let lock = NSLock()
    private var flag = false
    var value: Bool { lock.lock(); defer { lock.unlock() }; return flag }
    func set() { lock.lock(); flag = true; lock.unlock() }
}
