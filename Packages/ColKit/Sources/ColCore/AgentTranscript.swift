import Foundation

/// What a session's page shows from the transcript Claude Code keeps: the session's title, the agent's last message,
/// the model, the pull request it opened, the lines it added and removed. Read from the end of the file only, where
/// all of it sits; the user's own messages are never read out of it.
public struct AgentTranscript: Equatable, Sendable {
    public var title: String?
    /// The agent's last message to the user, in Markdown.
    public var lastMessage: String?
    public var model: String?
    public var pullRequest: URL?
    public var linesAdded: Int?
    public var linesRemoved: Int?

    public init(title: String? = nil, lastMessage: String? = nil, model: String? = nil, pullRequest: URL? = nil, linesAdded: Int? = nil, linesRemoved: Int? = nil) {
        self.title = title
        self.lastMessage = lastMessage
        self.model = model
        self.pullRequest = pullRequest
        self.linesAdded = linesAdded
        self.linesRemoved = linesRemoved
    }

    /// How much of the file's end is read: enough for the last answer and the entries written beside each turn.
    public static let tailBytes = 2 << 20
    /// The last message is cut here: the page shows it in a box that scrolls, not a book.
    public static let longestMessage = 6000

    /// Whether a path given by a hook may be read: a transcript of Claude Code, in the user's own folders.
    public static func mayRead(_ path: String, home: String) -> Bool {
        let url = URL(fileURLWithPath: path).standardizedFileURL
        let folder = URL(fileURLWithPath: home).standardizedFileURL.path + "/"
        guard url.pathExtension == "jsonl", url.path.hasPrefix(folder) else { return false }
        return url.path.contains("/.claude/") || url.path.contains("/projects/")
    }

    /// Reads the end of a transcript, newest entry first, until everything shown is found.
    public static func read(tail data: Data) -> AgentTranscript {
        var found = AgentTranscript()
        // The first line may be cut by where the tail starts: it is dropped.
        var lines = data.split(separator: UInt8(ascii: "\n"), omittingEmptySubsequences: true)
        if !lines.isEmpty, data.count >= tailBytes { lines.removeFirst() }
        var answerID: String?
        var answer: [String] = []
        var answerDone = false
        for line in lines.reversed() {
            guard let kind = Self.kind(of: line) else { continue }
            func entry() -> [String: Any]? {
                guard let entry = object(line), entry["type"] as? String == kind else { return nil }
                return entry
            }
            switch kind {
            case "custom-title":
                if found.title == nil, let entry = entry() { found.title = clean(entry["customTitle"] as? String, limit: 200) }
            case "pr-link":
                if found.pullRequest == nil, let entry = entry(), let text = entry["prUrl"] as? String,
                   let url = URL(string: text), url.scheme == "https" {
                    found.pullRequest = url
                }
            case "cost-state":
                if found.linesAdded == nil, let entry = entry() {
                    found.linesAdded = (entry["totalLinesAdded"] as? NSNumber).map { $0.doubleValue.wholeSeconds }
                    found.linesRemoved = (entry["totalLinesRemoved"] as? NSNumber).map { $0.doubleValue.wholeSeconds }
                }
            case "assistant":
                guard !answerDone, let entry = entry(), let message = entry["message"] as? [String: Any] else { break }
                if entry["isSidechain"] as? Bool == true { break }
                if found.model == nil, let model = message["model"] as? String, !model.hasPrefix("<") { found.model = model }
                let texts = (message["content"] as? [[String: Any]] ?? []).compactMap { block -> String? in
                    block["type"] as? String == "text" ? block["text"] as? String : nil
                }.filter { !$0.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
                let id = message["id"] as? String
                if answerID == nil {
                    guard !texts.isEmpty else { break }
                    answerID = id ?? "?"
                    answer = texts
                } else if id != nil, id == answerID {
                    answer = texts + answer
                } else {
                    answerDone = true
                }
            case "user":
                // The user spoke before the answer found, a tool's result aside: it is the whole answer to that turn.
                if answerID != nil, !answerDone, let entry = entry(), !Self.isToolResult(entry) { answerDone = true }
            default:
                break
            }
            if answerDone, found.title != nil, found.pullRequest != nil, found.linesAdded != nil, found.model != nil { break }
        }
        if !answer.isEmpty {
            found.lastMessage = clean(answer.joined(separator: "\n\n"), limit: longestMessage)
        }
        return found
    }

    /// The kinds of entry the page reads, as each line spells its type.
    private static let kinds = ["custom-title", "pr-link", "cost-state", "assistant", "user"].map { ($0, Array(#""type":"\#($0)""#.utf8)) }

    /// The kind of entry a line may be, found without decoding it: most lines are long and of no interest here. The
    /// line is decoded afterwards and its type checked, since the same words can sit inside another entry.
    static func kind(of line: Data.SubSequence) -> String? {
        kinds.first { line.firstRange(of: $0.1) != nil }?.0
    }

    /// A "user" entry that carries a tool's result back to the agent, not a message of the user.
    private static func isToolResult(_ entry: [String: Any]) -> Bool {
        guard let message = entry["message"] as? [String: Any], let content = message["content"] as? [[String: Any]] else { return false }
        return !content.isEmpty && content.allSatisfy { $0["type"] as? String == "tool_result" }
    }

    private static func object(_ line: Data.SubSequence) -> [String: Any]? {
        (try? JSONSerialization.jsonObject(with: Data(line))) as? [String: Any]
    }

    private static func clean(_ text: String?, limit: Int) -> String? {
        guard let text = text?.trimmingCharacters(in: .whitespacesAndNewlines), !text.isEmpty else { return nil }
        guard text.count > limit else { return text }
        return String(text.prefix(limit)) + "…"
    }
}
