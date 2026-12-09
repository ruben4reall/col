import Foundation

/// The bridge between Col's browser extension and the island (docs/browser.md). Zen and Firefox start `colctl` as the
/// native messaging host `ch.rubencatalao.col`, with the path of the host's manifest and the extension's id as
/// arguments, then speak to it over stdin and stdout: each message is a 32-bit length, in the Mac's byte order,
/// followed by that many bytes of JSON.
///
/// Only the extension's downloads come through: activities pushed, finished or removed, named `browser-…` so they
/// never touch another program's. Nothing else of Col's API is reachable from a browser: not the agents' requests,
/// not the widgets, not the extensions.
enum BrowserHost {
    static let name = "ch.rubencatalao.col"
    static let idPrefix = "browser-"
    /// What an activity may carry, as `colctl push` takes it.
    static let activityKeys: Set<String> = ["id", "title", "subtitle", "symbol", "tint", "progress", "text", "priority", "ttl"]
    static let largestMessage = 1 << 20
    /// What a query keeps as is: everything else, accents included, is percent-encoded.
    static let unreserved = CharacterSet(charactersIn: "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789-._~")

    struct Refusal: Error {
        let reason: String
    }

    /// True when a browser started this command: its first argument is the host's manifest.
    static func isStartedByBrowser(_ arguments: ArraySlice<String>) -> Bool {
        guard let manifest = arguments.first else { return false }
        return (manifest as NSString).lastPathComponent == "\(name).json"
    }

    /// Answers each message until the browser closes the pipe.
    static func run() -> Never {
        while let message = readMessage() {
            writeMessage(answer(message))
        }
        exit(0)
    }

    static func answer(_ message: [String: Any]) -> [String: Any] {
        var reply: [String: Any] = [:]
        if let seq = message["seq"] { reply["seq"] = seq }
        do {
            let (status, data) = try perform(message)
            reply["ok"] = status == 200
            if status != 200 {
                let reason = (try? JSONSerialization.jsonObject(with: data) as? [String: Any])?["error"] as? String
                reply["error"] = reason ?? "Col answered \(status)"
            }
        } catch let refusal as Refusal {
            reply["ok"] = false
            reply["error"] = refusal.reason
        } catch {
            reply["ok"] = false
            reply["error"] = "notRunning"
        }
        return reply
    }

    static func perform(_ message: [String: Any]) throws -> (Int, Data) {
        switch message["action"] as? String {
        case "status":
            return try request("GET", "/v1/status")
        case "push":
            guard var activity = message["activity"] as? [String: Any], let id = activityID(activity["id"]) else {
                throw Refusal(reason: "push needs an activity with an id")
            }
            activity = activity.filter { activityKeys.contains($0.key) }
            activity["id"] = id
            return try request("POST", "/v1/activities", body: json(activity))
        case "done":
            guard let id = activityID(message["id"]) else { throw Refusal(reason: "done needs an id") }
            let query = (message["text"] as? String)
                .flatMap { $0.addingPercentEncoding(withAllowedCharacters: unreserved) }
                .map { "?text=\($0)" } ?? ""
            return try request("POST", "/v1/activities/\(id)/done\(query)")
        case "remove":
            guard let id = activityID(message["id"]) else { throw Refusal(reason: "remove needs an id") }
            return try request("DELETE", "/v1/activities/\(id)")
        default:
            throw Refusal(reason: "unknown action")
        }
    }

    /// The extension's id for an activity, in Col's name for it: letters, digits, `-`, `_` and `.` only, so it is
    /// safe in a path.
    static func activityID(_ value: Any?) -> String? {
        guard let raw = value as? String, !raw.isEmpty, raw.count + idPrefix.count <= 64,
              raw.unicodeScalars.allSatisfy({ $0.isASCII && (CharacterSet.alphanumerics.contains($0) || "-_.".unicodeScalars.contains($0)) })
        else { return nil }
        return idPrefix + raw
    }

    // MARK: Messages

    static func readMessage() -> [String: Any]? {
        guard let header = readExactly(4) else { return nil }
        let length = Int(header.withUnsafeBytes { $0.loadUnaligned(as: UInt32.self) })
        guard length > 0, length <= largestMessage, let body = readExactly(length) else { return nil }
        return (try? JSONSerialization.jsonObject(with: body)) as? [String: Any] ?? [:]
    }

    static func readExactly(_ count: Int) -> Data? {
        var data = Data()
        var buffer = [UInt8](repeating: 0, count: min(count, 65_536))
        while data.count < count {
            let read = Darwin.read(STDIN_FILENO, &buffer, min(buffer.count, count - data.count))
            if read < 0, errno == EINTR { continue }
            guard read > 0 else { return nil }
            data.append(buffer, count: read)
        }
        return data
    }

    static func writeMessage(_ object: [String: Any]) {
        guard let body = try? JSONSerialization.data(withJSONObject: object) else { return }
        var length = UInt32(body.count)
        var frame = Data(bytes: &length, count: 4)
        frame.append(body)
        frame.withUnsafeBytes { bytes in
            var offset = 0
            while offset < bytes.count {
                let written = Darwin.write(STDOUT_FILENO, bytes.baseAddress! + offset, bytes.count - offset)
                if written < 0, errno == EINTR { continue }
                // The browser is gone.
                guard written > 0 else { exit(0) }
                offset += written
            }
        }
    }
}
