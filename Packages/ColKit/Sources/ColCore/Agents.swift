import Foundation

/// A coding agent's hook event, in the shape Claude Code and Codex write on a hook's stdin. Other agents' events are
/// translated into it by `CodingAgent.event(from:)`.
public struct HookEvent: Decodable, Sendable, Equatable {
    public var sessionID: String
    public var event: String
    public var cwd: String?
    public var toolName: String?
    public var toolInput: [String: JSONValue]?
    public var notificationType: String?
    public var message: String?
    /// Set by agents without hooks, through `colctl agent`: their name stands for the project.
    public var agentName: String?
    /// The agent whose hooks sent the event. Not part of the payload: the hook says it in the request.
    public var agent: CodingAgent? = nil
    /// Set when a subagent of the session sent the event; nil for the session's own agent.
    public var agentID: String? = nil
    /// The tool call the event is about, the same for its PreToolUse, PermissionRequest and PostToolUse.
    public var toolUseID: String? = nil
    /// The file the agent keeps the session's transcript in.
    public var transcriptPath: String? = nil
    /// How the session asks for permissions: default, plan, acceptEdits, auto, bypassPermissions.
    public var permissionMode: String? = nil
    /// The kind of subagent a SubagentStart starts.
    public var agentType: String? = nil

    enum CodingKeys: String, CodingKey {
        case sessionID = "session_id"
        case event = "hook_event_name"
        case cwd
        case toolName = "tool_name"
        case toolInput = "tool_input"
        case notificationType = "notification_type"
        case message
        case agentName = "agent_name"
        case agentID = "agent_id"
        case toolUseID = "tool_use_id"
        case transcriptPath = "transcript_path"
        case permissionMode = "permission_mode"
        case agentType = "agent_type"
    }

    public init(sessionID: String, event: String, cwd: String? = nil, toolName: String? = nil, toolInput: [String: JSONValue]? = nil, notificationType: String? = nil, message: String? = nil, agentName: String? = nil, agent: CodingAgent? = nil, agentID: String? = nil, toolUseID: String? = nil, transcriptPath: String? = nil, permissionMode: String? = nil, agentType: String? = nil) {
        self.agentName = agentName
        self.agent = agent
        self.agentID = agentID
        self.toolUseID = toolUseID
        self.transcriptPath = transcriptPath
        self.permissionMode = permissionMode
        self.agentType = agentType
        self.sessionID = sessionID
        self.event = event
        self.cwd = cwd
        self.toolName = toolName
        self.toolInput = toolInput
        self.notificationType = notificationType
        self.message = message
    }

    /// The project, named after the folder the session runs in.
    public var project: String {
        if let agentName, !agentName.isEmpty { return agentName }
        guard let cwd, !cwd.isEmpty else { return agent?.name ?? "Agent" }
        return URL(fileURLWithPath: cwd).lastPathComponent
    }

    /// Tool names across agents, shown the way people read them.
    static let toolLabels = [
        "run_shell_command": "Shell", "shell": "Shell", "write_file": "Write", "replace": "Edit", "read_file": "Read",
        "read_many_files": "Read", "web_fetch": "Fetch", "google_web_search": "Search", "search_file_content": "Grep",
        "list_directory": "List", "apply_patch": "Patch", "AskUserQuestion": "Question", "ExitPlanMode": "Plan",
    ]

    /// The tools that run a shell command.
    static let shellTools: Set<String> = ["Bash", "Shell", "run_shell_command", "shell"]

    /// The tools that write a file, by the argument that names it.
    static let fileTools: [String: [String]] = [
        "Edit": ["file_path"], "MultiEdit": ["file_path"], "Write": ["file_path"], "NotebookEdit": ["notebook_path"],
        "write_file": ["file_path", "absolute_path"], "replace": ["file_path", "absolute_path"],
    ]

    /// The file a tool that ran changed, whole, when it is one that writes a file.
    public var changedFile: String? {
        guard let toolName, let keys = Self.fileTools[toolName] else { return nil }
        for key in keys {
            if let path = toolInput?[key]?.string, !path.isEmpty { return path }
        }
        return nil
    }

    /// The tool's name, the way people read it.
    public var toolLabel: String? {
        toolName.map { Self.toolLabels[$0] ?? $0 }
    }

    /// A short line saying what the tool is about to do: the command for a shell, the file for edits.
    public var toolSummary: String? {
        guard let toolName else { return nil }
        let input = toolInput ?? [:]
        func file(_ key: String) -> String? {
            input[key]?.string.map { URL(fileURLWithPath: $0).lastPathComponent }
        }
        func firstLine(_ key: String) -> String? {
            input[key]?.string.map { $0.split(separator: "\n").first.map(String.init) ?? $0 }
        }
        let detail: String? = switch toolName {
        case _ where Self.shellTools.contains(toolName):
            input["description"]?.string ?? firstLine("command")
        case "Edit", "Write", "Read", "NotebookEdit", "MultiEdit":
            file("file_path") ?? file("notebook_path")
        case "Grep", "Glob":
            input["pattern"]?.string
        case "WebFetch", "web_fetch":
            input["url"]?.string.flatMap { URL(string: $0)?.host } ?? input["prompt"]?.string
        case "WebSearch", "google_web_search":
            input["query"]?.string
        case "Agent", "Task":
            input["description"]?.string
        case "AskUserQuestion":
            AgentQuestion.questions(from: input)?.first?.question
        case "ExitPlanMode":
            plan.flatMap(MarkdownDocument.title)
        default:
            // Other agents' tools: the first argument that reads like a target.
            firstLine("command") ?? file("file_path") ?? file("absolute_path") ?? file("path") ?? input["pattern"]?.string
                ?? input["query"]?.string
        }
        let label = Self.toolLabels[toolName] ?? toolName
        guard let detail, !detail.isEmpty else { return label }
        return "\(label) · \(String(detail.prefix(70)))"
    }

    /// What a permission request is for, in a line, never in the agent's own words. The description an agent gives a
    /// shell command is its own claim about it and can say anything, so a request names the command itself.
    public var requestSummary: String? {
        guard let toolName, Self.shellTools.contains(toolName) else { return toolSummary }
        let label = toolLabel ?? toolName
        guard let command = toolInput?["command"]?.string,
              let line = command.split(separator: "\n").first(where: { !$0.allSatisfy(\.isWhitespace) })
        else { return label }
        return "\(label) · \(String(line.trimmingCharacters(in: .whitespaces).prefix(70)))"
    }

    /// The plan Claude Code asks to carry out as it leaves plan mode (ExitPlanMode), in Markdown. Claude Code reads it
    /// from the plan's file and puts it in the tool's input before calling its hooks.
    public var plan: String? {
        guard toolName == "ExitPlanMode", let plan = toolInput?["plan"]?.string,
              !plan.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        else { return nil }
        return plan
    }

    /// The questions Claude Code asks with its AskUserQuestion tool.
    public var questions: [AgentQuestion]? {
        guard toolName == "AskUserQuestion" else { return nil }
        return AgentQuestion.questions(from: toolInput)
    }

    /// What a permission request approves, whole: the command for a shell, the file for the tools that read or change
    /// one, the address for a fetch. Any other tool (one from an MCP server, say), or a known one whose input has
    /// another shape, gives every argument it was given, so nothing a request carries stays off the card.
    public var toolDetail: String? {
        guard let input = toolInput, !input.isEmpty else { return nil }
        for key in targetKeys {
            if let value = input[key]?.string { return value }
        }
        return Self.arguments(input)
    }

    /// The argument that names what a known tool acts on. Its others only say how: a timeout, a range of lines.
    private var targetKeys: [String] {
        guard let toolName else { return [] }
        if Self.shellTools.contains(toolName) { return ["command"] }
        return switch toolName {
        case "Edit", "MultiEdit", "Write", "Read", "write_file", "replace", "read_file": ["file_path", "absolute_path"]
        case "NotebookEdit": ["notebook_path"]
        case "WebFetch", "web_fetch": ["url"]
        default: []
        }
    }

    /// Every argument, a line each, in the order of their names: text as it is, anything else as JSON.
    static func arguments(_ input: [String: JSONValue]) -> String {
        input.sorted { $0.key < $1.key }.map { "\($0.key): \($0.value.shown)" }.joined(separator: "\n")
    }
}

/// Any JSON value, to carry tool inputs without knowing their shape.
public enum JSONValue: Codable, Sendable, Equatable {
    case string(String)
    case number(Double)
    case bool(Bool)
    case array([JSONValue])
    case object([String: JSONValue])
    case null

    public init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()
        if container.decodeNil() { self = .null }
        else if let value = try? container.decode(Bool.self) { self = .bool(value) }
        else if let value = try? container.decode(Double.self) { self = .number(value) }
        else if let value = try? container.decode(String.self) { self = .string(value) }
        else if let value = try? container.decode([JSONValue].self) { self = .array(value) }
        else { self = .object(try container.decode([String: JSONValue].self)) }
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.singleValueContainer()
        switch self {
        case .string(let value): try container.encode(value)
        case .number(let value): try container.encode(value)
        case .bool(let value): try container.encode(value)
        case .array(let value): try container.encode(value)
        case .object(let value): try container.encode(value)
        case .null: try container.encodeNil()
        }
    }

    public var string: String? {
        if case .string(let value) = self { return value }
        return nil
    }

    public var object: [String: JSONValue]? {
        if case .object(let value) = self { return value }
        return nil
    }

    public var array: [JSONValue]? {
        if case .array(let value) = self { return value }
        return nil
    }

    /// The value written out in full: text as it is, anything else as compact JSON with its keys in order.
    var shown: String {
        if case .string(let value) = self { return value }
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys, .withoutEscapingSlashes]
        return (try? encoder.encode(self)).flatMap { String(data: $0, encoding: .utf8) } ?? "?"
    }
}

/// One coding agent session, followed through its hooks.
public struct AgentSession: Equatable, Sendable, Identifiable {
    public enum State: Equatable, Sendable {
        case idle
        case working(String?)
        /// Waiting for the user: a permission, or an answer.
        case waiting(String?)
        case done
    }

    public var id: String
    public var project: String
    /// The agent's name when it came through its hooks, shown beside the project.
    public var agent: String?
    public var state: State
    public var since: Date
    public var updated: Date
    /// When Col first heard of the session.
    public var started: Date
    /// The folder the session runs in, whole.
    public var folder: String?
    /// Where the agent keeps the session's transcript, to read its title and its last message.
    public var transcript: String?
    /// How the session asks for permissions, as the agent names it.
    public var mode: String?
    /// What the session did, the newest last, at most `AgentBoard.keptSteps`.
    public var steps: [AgentStep] = []
    /// Tools that ran, shell commands among them, and the files it changed, newest last.
    public var toolsRun = 0
    public var commandsRun = 0
    public var filesChanged: [String] = []
    /// Messages the user sent it. Counted, never kept: the island can be on a shared screen.
    public var turns = 0
    /// The agent's last word to the user: "Claude needs your permission to use Bash", "Claude is waiting for your input".
    public var lastNotice: String?

    public init(id: String, project: String, agent: String? = nil, state: State, since: Date, updated: Date) {
        self.id = id
        self.project = project
        self.agent = agent
        self.state = state
        self.since = since
        self.updated = updated
        started = since
    }
}

/// One thing a session did, for its page in the island.
public struct AgentStep: Equatable, Sendable, Identifiable {
    public enum Kind: Equatable, Sendable {
        /// The user sent a message; what it said is never kept.
        case prompt
        /// A tool about to run, or that ran.
        case tool
        /// A tool that asked for permission first.
        case asked
        /// A tool that failed.
        case failed
        /// A subagent started.
        case helper
        /// The agent said something to the user.
        case notice
        /// The agent finished its answer.
        case done
    }

    public var id: Int
    public var kind: Kind
    public var text: String?
    public var time: Date
    /// The tool call it follows, to update it when the tool asks, runs or fails.
    public var toolUseID: String?
    /// Done by a subagent rather than the session's own agent.
    public var byHelper = false
}

/// Every agent session and what each is doing.
public struct AgentBoard: Sendable, Equatable {
    public private(set) var sessions: [String: AgentSession] = [:]

    public init() {}

    public mutating func apply(_ event: HookEvent, at now: Date) {
        prune(now: now)
        var session = sessions[event.sessionID]
            ?? AgentSession(id: event.sessionID, project: event.project, state: .idle, since: now, updated: now)
        session.project = event.project
        if let agent = event.agent { session.agent = agent.name }
        if let cwd = event.cwd, !cwd.isEmpty { session.folder = cwd }
        if let path = event.transcriptPath, !path.isEmpty { session.transcript = path }
        if let mode = event.permissionMode, !mode.isEmpty { session.mode = mode }
        record(event, in: &session, at: now)
        let previous = session.state
        switch event.event {
        case "SessionStart":
            session.state = .idle
        case "UserPromptSubmit":
            // Never the prompt itself: the island can be on a shared screen.
            session.state = .working(nil)
        case "PreToolUse", "PostToolUse", "PostToolUseFailure", "SubagentStart":
            session.state = .working(event.toolSummary ?? current(previous))
        case "PermissionRequest":
            session.state = .waiting(event.requestSummary)
        case "Notification":
            if ["permission_prompt", "agent_needs_input", "elicitation_dialog"].contains(event.notificationType ?? "") {
                // A permission prompt already shown with its details keeps them.
                if case .waiting = previous, event.notificationType == "permission_prompt" { break }
                session.state = .waiting(event.message)
            } else if event.notificationType == "idle_prompt", case .working = previous {
                // Claude Code says this a minute after an answer: the session waits for a new message, which is no
                // request. It never raises the island's alert; a session thought at work is idle.
                session.state = .idle
            }
        case "Stop":
            session.state = .done
        case "SessionEnd", "End":
            sessions[event.sessionID] = nil
            return
        // Generic states, from `colctl agent` for agents without hooks.
        case "Working":
            session.state = .working(event.message)
        case "Waiting":
            session.state = .waiting(event.message)
        case "Done":
            session.state = .done
        case "Idle":
            session.state = .idle
        default:
            break
        }
        if !Self.sameKind(previous, session.state) { session.since = now }
        session.updated = now
        sessions[event.sessionID] = session
    }

    /// How many steps a session keeps, and how long an idle session stays in the island after its last event.
    public static let keptSteps = 60
    public static let idleKept: TimeInterval = 30 * 60

    private var nextStep = 0

    /// Writes down what the event says the session did: one step per tool call, updated as it asks, runs or fails.
    private mutating func record(_ event: HookEvent, in session: inout AgentSession, at now: Date) {
        let byHelper = event.agentID != nil
        func index(of id: String?) -> Int? {
            guard let id else { return nil }
            return session.steps.lastIndex { $0.toolUseID == id }
        }
        func add(_ kind: AgentStep.Kind, _ text: String?, tool: String? = nil) {
            nextStep += 1
            session.steps.append(AgentStep(id: nextStep, kind: kind, text: text, time: now, toolUseID: tool, byHelper: byHelper))
            if session.steps.count > Self.keptSteps { session.steps.removeFirst(session.steps.count - Self.keptSteps) }
        }
        switch event.event {
        case "UserPromptSubmit":
            session.turns += 1
            add(.prompt, nil)
        case "PreToolUse":
            if index(of: event.toolUseID) == nil { add(.tool, event.toolSummary, tool: event.toolUseID) }
        case "PermissionRequest":
            if let found = index(of: event.toolUseID) {
                session.steps[found].kind = .asked
            } else {
                add(.asked, event.requestSummary, tool: event.toolUseID)
            }
        case "PostToolUse", "PostToolUseFailure":
            let failed = event.event == "PostToolUseFailure"
            if let found = index(of: event.toolUseID) {
                if failed { session.steps[found].kind = .failed }
            } else {
                add(failed ? .failed : .tool, event.toolSummary, tool: event.toolUseID)
            }
            session.toolsRun += 1
            if let tool = event.toolName, HookEvent.shellTools.contains(tool) { session.commandsRun += 1 }
            if let file = event.changedFile {
                session.filesChanged.removeAll { $0 == file }
                session.filesChanged.append(file)
                if session.filesChanged.count > 200 { session.filesChanged.removeFirst() }
            }
        case "SubagentStart":
            add(.helper, event.agentType)
        case "Notification":
            guard let message = event.message?.trimmingCharacters(in: .whitespacesAndNewlines), !message.isEmpty else { break }
            session.lastNotice = message
            if session.steps.last?.kind != .notice || session.steps.last?.text != message { add(.notice, message) }
        case "Stop", "Done":
            if session.steps.last?.kind != .done { add(.done, nil) }
        case "Working", "Waiting":
            if let message = event.message, !message.isEmpty, session.steps.last?.text != message { add(event.event == "Waiting" ? .notice : .tool, message) }
        default:
            break
        }
    }

    /// Idle sessions leave once nothing was heard of them for `idleKept`: an app that keeps its sessions open for days
    /// never ends them, and the island would fill with sessions long over.
    public mutating func prune(now: Date) {
        for (id, session) in sessions where session.state == .idle && now.timeIntervalSince(session.updated) >= Self.idleKept {
            sessions[id] = nil
        }
    }

    private func current(_ state: AgentSession.State) -> String? {
        if case .working(let detail) = state { return detail }
        return nil
    }

    private static func sameKind(_ a: AgentSession.State, _ b: AgentSession.State) -> Bool {
        switch (a, b) {
        case (.idle, .idle), (.working, .working), (.waiting, .waiting), (.done, .done): true
        default: false
        }
    }

    /// Sessions that have finished long enough ago go quiet.
    public mutating func settle(now: Date, after interval: TimeInterval = 6) {
        for (id, session) in sessions where session.state == .done && now.timeIntervalSince(session.updated) >= interval {
            if CodingAgent.named(session.agent)?.endsSessions == false {
                // No end will ever come for this session: it leaves with its Done.
                sessions[id] = nil
            } else {
                sessions[id]?.state = .idle
            }
        }
    }

    public mutating func forget(_ id: String) {
        sessions[id] = nil
    }

    /// Sessions, the ones that need the user first, then the busy ones, then by recency.
    public var ordered: [AgentSession] {
        sessions.values.sorted {
            (Self.rank($0.state), $0.updated, $0.id) > (Self.rank($1.state), $1.updated, $1.id)
        }
    }

    private static func rank(_ state: AgentSession.State) -> Int {
        switch state {
        case .waiting: 3
        case .working: 2
        case .done: 1
        case .idle: 0
        }
    }

    /// What the notch shows for all agents together, or nil when none is doing anything worth showing: the icon of the
    /// agent at the top, which hops as it starts to wait for the user, and beside it what it does.
    public func activity(now: Date, tint: RGBA) -> Activity? {
        let active = ordered.filter { $0.state != .idle }
        guard let top = active.first else { return nil }
        let count = active.count
        var attention: Date?
        if case .waiting = top.state { attention = top.since }
        let leading: CompactItem = .appIcon(CodingAgent.icon(for: top.agent), attention: attention)
        switch top.state {
        case .waiting:
            return Activity(
                id: "agents",
                priority: .alert,
                compact: CompactPresentation(leading: leading, trailing: .symbol("hand.raised.fill", tint: .orange)),
                updated: top.updated
            )
        case .working:
            return Activity(
                id: "agents",
                priority: .standard,
                compact: CompactPresentation(leading: leading, trailing: count > 1 ? .text("\(count)", tint: tint) : .spinner(tint: tint)),
                updated: top.since
            )
        case .done:
            return Activity(
                id: "agents",
                priority: .transient,
                compact: CompactPresentation(leading: leading, trailing: .symbol("checkmark.circle.fill", tint: .green)),
                expires: top.updated.addingTimeInterval(4),
                updated: top.updated
            )
        case .idle:
            return nil
        }
    }
}
