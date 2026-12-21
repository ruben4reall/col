// colctl: pushes live activities to Col, and connects coding agents to it.
//
// Talks HTTP over Col's Unix socket, so it only reaches the Col of the user running it.

import Foundation

let usage = """
usage: colctl <command> [options]

  push <id> [--title T] [--subtitle S] [--symbol SF_SYMBOL] [--tint COLOR]
            [--progress 0..1 | N%] [--text T] [--priority ambient|standard|alert] [--ttl SECONDS]
                        show or update a live activity in the notch
  done <id> [--text T]  mark an activity done: a check mark, then it leaves
  remove <id>           take an activity away
  list                  list the activities pushed by programs
  status                check that Col is running

  widget set <id> [--json FILE|-] [--title T] [--value V] [--unit U] [--symbol S] [--tint COLOR]
                  [--progress 0..1 | N%] [--line L]... [--stale-after SECONDS] [--activity]
                        show or update a widget in the island's Widgets place (docs/widgets.md)
  widget remove <id>    take a widget away
  widget list           list the widgets

  extensions list       list the extensions installed
  extensions install <folder | git URL> [--path SUBFOLDER] [--name NAME] [--on]
                        check an extension's manifest and copy it into Col's extensions folder,
                        turned off until you turn it on (--on turns it on). Nothing of it runs here.
  extensions remove <name>
                        move an extension to the Trash

  hooks install [--agent AGENT] [--settings PATH]
                        connect a coding agent to the notch; AGENT is claude (default),
                        codex, gemini, cursor, copilot or all
  hooks uninstall [--agent AGENT] [--settings PATH]
  hooks status          show which agents are connected
  hook [--agent AGENT]  the hook itself: reads the agent's event on stdin
  agent <name> <working|waiting|done|idle|end> [--message M] [--session S]
                        report any other agent or script (Aider, OpenCode...) to the notch

Colours: white, green, orange, red, blue, purple, yellow, pink, teal, gray, or #RRGGBB.
Example: colctl push build --title Build --symbol hammer.fill --tint orange --progress 40%
"""

// MARK: Socket

func socketPath() -> String {
    if let path = ProcessInfo.processInfo.environment["COL_SOCKET"], !path.isEmpty { return path }
    return FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        .appendingPathComponent("Col/col.sock").path
}

enum ClientError: Error {
    case notRunning
    case failed(String)
}

/// Sends one HTTP request over the socket and returns the status and body.
func request(_ method: String, _ path: String, body: Data? = nil, timeout: Int = 5) throws -> (Int, Data) {
    let fd = socket(AF_UNIX, SOCK_STREAM, 0)
    guard fd >= 0 else { throw ClientError.notRunning }
    defer { close(fd) }
    var address = sockaddr_un()
    address.sun_family = sa_family_t(AF_UNIX)
    let bytes = Array(socketPath().utf8CString)
    guard bytes.count <= MemoryLayout.size(ofValue: address.sun_path) else { throw ClientError.notRunning }
    withUnsafeMutableBytes(of: &address.sun_path) { buffer in bytes.withUnsafeBytes { buffer.copyMemory(from: $0) } }
    let connected = withUnsafePointer(to: &address) {
        $0.withMemoryRebound(to: sockaddr.self, capacity: 1) { connect(fd, $0, socklen_t(MemoryLayout<sockaddr_un>.size)) }
    }
    guard connected == 0 else { throw ClientError.notRunning }
    var wait = timeval(tv_sec: timeout, tv_usec: 0)
    setsockopt(fd, SOL_SOCKET, SO_RCVTIMEO, &wait, socklen_t(MemoryLayout<timeval>.size))
    var noSigPipe: Int32 = 1
    setsockopt(fd, SOL_SOCKET, SO_NOSIGPIPE, &noSigPipe, socklen_t(MemoryLayout<Int32>.size))

    let payload = body ?? Data()
    var message = Data("\(method) \(path) HTTP/1.1\r\nHost: col\r\nContent-Type: application/json\r\nContent-Length: \(payload.count)\r\nConnection: close\r\n\r\n".utf8)
    message.append(payload)
    let sent = message.withUnsafeBytes { send(fd, $0.baseAddress, $0.count, 0) }
    guard sent == message.count else { throw ClientError.notRunning }

    var response = Data()
    var chunk = [UInt8](repeating: 0, count: 16_384)
    while true {
        let count = recv(fd, &chunk, chunk.count, 0)
        if count <= 0 { break }
        response.append(chunk, count: count)
    }
    guard let split = response.range(of: Data("\r\n\r\n".utf8)),
          let head = String(data: response[..<split.lowerBound], encoding: .utf8),
          let status = head.split(separator: " ").dropFirst().first.flatMap({ Int($0) })
    else { throw ClientError.failed("no answer from Col") }
    return (status, Data(response[split.upperBound...]))
}

func json(_ object: Any) -> Data {
    (try? JSONSerialization.data(withJSONObject: object)) ?? Data()
}

func fail(_ message: String) -> Never {
    FileHandle.standardError.write(Data("colctl: \(message)\n".utf8))
    exit(1)
}

func run(_ method: String, _ path: String, body: Data? = nil) -> Data {
    do {
        let (status, data) = try request(method, path, body: body)
        guard status == 200 else {
            let reason = (try? JSONSerialization.jsonObject(with: data) as? [String: Any])?["error"] as? String
            fail(reason ?? "Col answered \(status)")
        }
        return data
    } catch ClientError.notRunning {
        fail("Col is not running")
    } catch {
        fail("\(error)")
    }
}

// MARK: Options

func options(_ arguments: ArraySlice<String>) -> [String: String] {
    var result: [String: String] = [:]
    var iterator = arguments.makeIterator()
    while let argument = iterator.next() {
        guard argument.hasPrefix("--") else { fail("unexpected argument \(argument)") }
        guard let value = iterator.next() else { fail("\(argument) needs a value") }
        result[String(argument.dropFirst(2))] = value
    }
    return result
}

func percentOrFraction(_ value: String) -> Double? {
    // Infinity and NaN are numbers JSON cannot carry: refused here rather than crash the encoder.
    if value.hasSuffix("%") { return Double(value.dropLast()).flatMap { $0.isFinite ? $0 / 100 : nil } }
    guard let number = Double(value), number.isFinite else { return nil }
    return number > 1 ? number / 100 : number
}

/// A number of seconds, finite and not negative.
func seconds(_ value: String) -> Double? {
    Double(value).flatMap { $0.isFinite && $0 >= 0 ? $0 : nil }
}

// MARK: Hooks

/// The coding agents Col connects to, where each keeps its hooks, and the events Col follows.
struct Agent {
    enum Format { case claude, gemini, cursor, vscode }

    let id: String
    let name: String
    let settings: String
    let format: Format
    /// Event, whether it takes a tool matcher, timeout in seconds.
    let events: [(name: String, matcher: Bool, timeout: Int)]
    /// Hooks that wait for the user's answer in the island.
    var answersPermissions: Bool { id == "claude" || id == "codex" }

    static let all: [Agent] = [
        Agent(id: "claude", name: "Claude Code", settings: "~/.claude/settings.json", format: .claude, events: [
            ("SessionStart", false, 5), ("UserPromptSubmit", false, 5), ("PreToolUse", true, 5), ("PostToolUse", true, 5),
            ("PermissionRequest", true, 120), ("Notification", false, 5), ("Stop", false, 5), ("SessionEnd", false, 2),
        ]),
        Agent(id: "codex", name: "Codex", settings: "~/.codex/hooks.json", format: .claude, events: [
            ("SessionStart", false, 5), ("UserPromptSubmit", false, 5), ("PreToolUse", false, 5), ("PostToolUse", false, 5),
            ("PermissionRequest", false, 120), ("Stop", false, 5), ("SessionEnd", false, 2),
        ]),
        Agent(id: "gemini", name: "Gemini CLI", settings: "~/.gemini/settings.json", format: .gemini, events: [
            ("SessionStart", false, 5), ("BeforeAgent", false, 5), ("BeforeTool", true, 5), ("AfterTool", true, 5),
            ("AfterAgent", false, 5), ("Notification", false, 5), ("SessionEnd", false, 2),
        ]),
        Agent(id: "cursor", name: "Cursor", settings: "~/.cursor/hooks.json", format: .cursor, events: [
            ("sessionStart", false, 5), ("beforeSubmitPrompt", false, 5), ("postToolUse", false, 5),
            ("afterShellExecution", false, 5), ("afterFileEdit", false, 5), ("stop", false, 5), ("sessionEnd", false, 2),
        ]),
        Agent(id: "copilot", name: "GitHub Copilot (VS Code)", settings: "~/.copilot/hooks/col.json", format: .vscode, events: [
            ("SessionStart", false, 5), ("UserPromptSubmit", false, 5), ("PreToolUse", false, 5),
            ("PostToolUse", false, 5), ("Stop", false, 5),
        ]),
    ]

    static func named(_ id: String) -> Agent? { all.first { $0.id == id } }

    var command: String { id == "claude" ? "\"$HOME/.local/bin/colctl\" hook" : "\"$HOME/.local/bin/colctl\" hook --agent \(id)" }
}

/// Forwards one hook event. Never gets in the agent's way: when Col is not running, or anything goes wrong, it
/// answers what "carry on as usual" means for that agent and exits 0.
func hook(_ agent: Agent) -> Never {
    let input = FileHandle.standardInput.readDataToEndOfFile()
    let event = (try? JSONSerialization.jsonObject(with: input) as? [String: Any]) ?? [:]
    let name = event["hook_event_name"] as? String ?? ""
    // Gemini CLI and Cursor read a JSON answer from every hook; Cursor's prompt hook must let the prompt through.
    let neutral: String? = switch agent.format {
    case .claude: nil
    case .gemini: "{}"
    case .cursor: name == "beforeSubmitPrompt" ? #"{"continue":true}"# : "{}"
    case .vscode: name == "PreToolUse" ? "{}" : nil
    }
    func carryOn() -> Never {
        if let neutral { FileHandle.standardOutput.write(Data(neutral.utf8)) }
        exit(0)
    }
    guard !event.isEmpty else { carryOn() }
    let waits = agent.answersPermissions && name == "PermissionRequest"
    if waits { leaveWithParent() }
    guard let (status, data) = try? request("POST", "/v1/agents/events?agent=\(agent.id)\(originQuery())", body: input, timeout: waits ? 110 : 3),
          status == 200, waits,
          let answer = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
          let decision = answer["decision"] as? String, decision == "allow" || decision == "deny"
    else { carryOn() }
    // Claude Code and Codex read the same answer. A question answered, or a plan approved, hands its input back.
    var verdict: [String: Any] = ["behavior": decision]
    if decision == "deny" { verdict["message"] = answer["message"] as? String ?? "Denied from Col." }
    if decision == "allow", let input = answer["updatedInput"] as? [String: Any] { verdict["updatedInput"] = input }
    let output = ["hookSpecificOutput": ["hookEventName": "PermissionRequest", "decision": verdict]]
    FileHandle.standardOutput.write(json(output))
    exit(0)
}

/// While a hook waits for the island, the agent may take the answer in its own window and stop the shell that runs
/// the hook: this one then leaves too, which closes its request and tells Col to take the card away.
func leaveWithParent() {
    let parent = getppid()
    Thread.detachNewThread {
        while true {
            usleep(250_000)
            if getppid() != parent { exit(0) }
        }
    }
}

// MARK: Where a session runs

/// A process's parent and controlling terminal, or nil once it has gone.
func processInfo(_ pid: pid_t) -> (parent: pid_t, terminal: dev_t)? {
    var info = kinfo_proc()
    var size = MemoryLayout<kinfo_proc>.stride
    var mib: [Int32] = [CTL_KERN, KERN_PROC, KERN_PROC_PID, pid]
    guard sysctl(&mib, u_int(mib.count), &info, &size, nil, 0) == 0, size > 0 else { return nil }
    return (info.kp_eproc.e_ppid, info.kp_eproc.e_tdev)
}

/// The processes above this hook, nearest first, and the terminal the agent runs on, as a query: Col finds the app
/// that holds the session among them, and the tab by its terminal, when the user clicks the session in the island.
func originQuery() -> String {
    var processes: [pid_t] = []
    var terminal: String?
    var pid = getppid()
    while pid > 1, processes.count < 24 {
        processes.append(pid)
        guard let info = processInfo(pid) else { break }
        if terminal == nil, info.terminal != -1, let name = devname(info.terminal, S_IFCHR) {
            let text = String(cString: name)
            if text.hasPrefix("tty") { terminal = text }
        }
        pid = info.parent
    }
    var query = processes.isEmpty ? "" : "&pids=" + processes.map(String.init).joined(separator: ",")
    if let terminal { query += "&tty=" + terminal }
    return query
}

func linkPath() -> String { NSHomeDirectory() + "/.local/bin/colctl" }

/// The command's name before Islet became Col: hooks installed then call it, and its link now leads here too.
func legacyLinkPath() -> String { NSHomeDirectory() + "/.local/bin/islet" }

/// This command's own file, links resolved. Not argv[0]: a shell that finds the command on the PATH passes only the
/// name it was typed with, which would be read as a file of the current folder.
func ownExecutable() -> URL? {
    var size = UInt32(MAXPATHLEN)
    var buffer = [CChar](repeating: 0, count: Int(size))
    if _NSGetExecutablePath(&buffer, &size) != 0 {
        buffer = [CChar](repeating: 0, count: Int(size))
        guard _NSGetExecutablePath(&buffer, &size) == 0 else { return nil }
    }
    return buffer.withUnsafeBufferPointer { URL(fileURLWithFileSystemRepresentation: $0.baseAddress!, isDirectory: false, relativeTo: nil) }
        .resolvingSymlinksInPath()
}

/// What a link of the command in ~/.local/bin leads to: this command, or, when Homebrew installed Col, Homebrew's link
/// to it, the one of that name, else the other (Col's cask links `colctl` and `islet`, Islet's linked `islet`).
/// `brew upgrade` quits Col and replaces the app without opening it again: Homebrew's link follows the new app, so the
/// hooks keep working meanwhile. The app follows the same rule (Homebrew.command), which this command cannot import.
func linkTarget(_ name: String, tool: URL) -> URL {
    let files = FileManager.default
    for prefix in ["/opt/homebrew", "/usr/local"] where ["islet", "col"].contains(where: { files.fileExists(atPath: "\(prefix)/Caskroom/\($0)") }) {
        for command in [name] + ["islet", "colctl"].filter({ $0 != name }) {
            let link = URL(fileURLWithPath: "\(prefix)/bin/\(command)")
            if (try? files.destinationOfSymbolicLink(atPath: link.path)) != nil, link.resolvingSymlinksInPath().path == tool.path,
               files.isExecutableFile(atPath: link.path) {
                return link
            }
        }
    }
    return tool
}

/// Points ~/.local/bin/colctl, and Islet's ~/.local/bin/islet when it is there, at this command, through Homebrew's link
/// when Homebrew installed Col. A link that already leads here is left as it is, unless it goes straight into an
/// Islet.app that Homebrew replaces with Col.app; one that leads elsewhere, or nowhere, leads here again. Nothing is
/// made or removed when this command's file cannot be found or run: a link to it would only break every hook.
func linkCommand() {
    let files = FileManager.default
    guard let tool = ownExecutable(), files.isExecutableFile(atPath: tool.path) else { return }
    // Islet's link, which older hooks call, leads to this command too; it is never made when it is not there.
    for (name, link, makes) in [("islet", legacyLinkPath(), false), ("colctl", linkPath(), true)] {
        let target = linkTarget(name, tool: tool)
        guard files.isExecutableFile(atPath: target.path) else { continue }
        if let destination = try? files.destinationOfSymbolicLink(atPath: link) {
            let current = URL(fileURLWithPath: destination, relativeTo: URL(fileURLWithPath: link).deletingLastPathComponent()).standardizedFileURL
            let intoHomebrewsIslet = target.path != tool.path && current.path != target.path && current.pathComponents.contains("Islet.app")
            guard current.resolvingSymlinksInPath().path != tool.path || intoHomebrewsIslet else { continue }
            try? files.removeItem(atPath: link)
        } else if !makes || files.fileExists(atPath: link) {
            continue
        }
        try? files.createDirectory(atPath: (link as NSString).deletingLastPathComponent, withIntermediateDirectories: true)
        try? files.createSymbolicLink(atPath: link, withDestinationPath: target.path)
    }
}

/// Whether a hook's command is this one, under its name or Islet's.
func callsCol(_ command: Any?) -> Bool {
    guard let command = command as? String else { return false }
    return ["colctl", "islet"].contains { name in
        command.contains("\(name)\" hook") || command.hasSuffix("\(name) hook") || command.contains("\(name) hook --agent")
    }
}

/// Whether a settings file, read as text, calls this command, under its name or Islet's.
func mentionsCol(_ text: String) -> Bool {
    ["colctl", "islet"].contains { text.contains("\($0)\\\" hook") || text.contains("\($0)\" hook") || text.contains("\($0) hook") }
}

/// The file Islet wrote Copilot's hooks to, which still calls Col through ~/.local/bin/islet.
func legacyCopilotHooksPath() -> String { ("~/.copilot/hooks/islet.json" as NSString).expandingTildeInPath }

/// Sets aside the file Islet wrote Copilot's hooks to, as `islet.json.col-backup`. VS Code reads every file of the
/// folder: once Col writes its own, each event would come twice, and once Copilot is disconnected, Islet's hooks would
/// still call Col. Returns where the file went, or nil when there was none calling Col.
func setAsideLegacyCopilotHooks() throws -> String? {
    let legacy = legacyCopilotHooksPath()
    // Islet's copy of that file, readable by others like its other copies (`backUp`).
    closeToOthers(legacy + ".islet-backup")
    guard let text = try? String(contentsOfFile: legacy, encoding: .utf8), mentionsCol(text) else { return nil }
    let aside = legacy + ".col-backup"
    do {
        if (try? FileManager.default.attributesOfItem(atPath: aside)) != nil { try FileManager.default.removeItem(atPath: aside) }
        try FileManager.default.moveItem(atPath: legacy, toPath: aside)
    } catch {
        throw ClientError.failed("could not set aside \(legacy): \(error.localizedDescription)")
    }
    return aside
}

/// True for an entry Col wrote: a matcher group holding Col's command, or Cursor's plain command entry.
func isColHook(_ entry: Any) -> Bool {
    guard let entry = entry as? [String: Any] else { return false }
    if callsCol(entry["command"]) { return true }
    guard let hooks = entry["hooks"] as? [[String: Any]] else { return false }
    return hooks.contains { callsCol($0["command"]) }
}

func entry(for agent: Agent, _ event: (name: String, matcher: Bool, timeout: Int)) -> [String: Any] {
    switch agent.format {
    case .claude:
        var group: [String: Any] = ["hooks": [["type": "command", "command": agent.command, "timeout": event.timeout]]]
        if event.matcher { group["matcher"] = "*" }
        return group
    case .gemini:
        // Gemini CLI counts timeouts in milliseconds and expects a matcher on every group.
        return ["matcher": "*", "hooks": [["name": "col", "type": "command", "command": agent.command, "timeout": event.timeout * 1000]]]
    case .cursor:
        return ["command": agent.command]
    case .vscode:
        return ["type": "command", "command": agent.command, "timeout": event.timeout]
    }
}

/// Keeps a copy of an agent's settings beside them, readable by its owner only, whatever the umask: the settings can
/// hold keys and tokens, and the folder they sit in is often open to the Mac's other accounts. The copy is written
/// whole under another name, then put in place, so it is never readable by others for a moment either.
func backUp(_ data: Data, of url: URL) {
    // Islet left its own copy beside the settings, readable by others: it is closed to them too.
    closeToOthers(url.appendingPathExtension("islet-backup").path)
    let backup = url.appendingPathExtension("col-backup").path
    let partial = backup + ".\(getpid())"
    unlink(partial)
    let file = open(partial, O_WRONLY | O_CREAT | O_EXCL | O_NOFOLLOW | O_CLOEXEC, 0o600)
    guard file >= 0 else { return }
    let written = data.withUnsafeBytes { buffer -> Bool in
        var offset = 0
        while offset < buffer.count {
            let count = write(file, buffer.baseAddress! + offset, buffer.count - offset)
            if count < 0, errno == EINTR { continue }
            guard count > 0 else { return false }
            offset += count
        }
        return true
    }
    close(file)
    if !written || rename(partial, backup) != 0 { unlink(partial) }
}

/// Keeps a file to its owner when others may read or write it. A link, or anything but a file, stays as it is.
func closeToOthers(_ path: String) {
    var status = stat()
    guard lstat(path, &status) == 0, status.st_mode & S_IFMT == S_IFREG, status.st_mode & 0o077 != 0 else { return }
    fchmodat(AT_FDCWD, path, status.st_mode & 0o700, AT_SYMLINK_NOFOLLOW)
}

/// Adds or removes Col's hooks in an agent's settings, keeping everything else and a backup of the file.
func editSettings(_ agent: Agent, path: String?, install: Bool) throws -> String {
    let url = URL(fileURLWithPath: ((path ?? agent.settings) as NSString).expandingTildeInPath)
    var settings: [String: Any] = [:]
    if let data = try? Data(contentsOf: url), !data.isEmpty {
        guard let parsed = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            throw ClientError.failed("\(url.path) is not valid JSON; left untouched")
        }
        settings = parsed
        backUp(data, of: url)
    } else if !install {
        // Copilot connected under Islet has no file of Col's yet: its hooks are all in Islet's.
        if agent.id == "copilot", let aside = try setAsideLegacyCopilotHooks() {
            return "\(agent.name): Col's hooks removed. Islet's \(legacyCopilotHooksPath()) is kept as \(aside)."
        }
        return "\(agent.name): nothing to remove."
    }
    var hooks = settings["hooks"] as? [String: Any] ?? [:]
    for event in agent.events {
        var groups = (hooks[event.name] as? [Any] ?? []).filter { !isColHook($0) }
        if install { groups.append(entry(for: agent, event)) }
        hooks[event.name] = groups.isEmpty ? nil : groups
    }
    settings["hooks"] = hooks.isEmpty ? nil : hooks
    if agent.format == .cursor, install { settings["version"] = settings["version"] ?? 1 }

    // The hooks call the command through ~/.local/bin, so moving the app never breaks them.
    if install { linkCommand() }
    do {
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        let data = try JSONSerialization.data(withJSONObject: settings, options: [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes])
        try data.write(to: url, options: .atomic)
    } catch {
        throw ClientError.failed("could not write \(url.path): \(error.localizedDescription)")
    }
    // Once Col's own file is written, so that Copilot keeps calling Col if that fails.
    let legacyAside = agent.id == "copilot" ? try setAsideLegacyCopilotHooks() : nil
    var message = install
        ? "\(agent.name): hooks installed in \(url.path). New sessions report to Col."
        : "\(agent.name): Col's hooks removed from \(url.path)."
    if let legacyAside { message += " Islet's \(legacyCopilotHooksPath()) is kept as \(legacyAside)." }
    if agent.id == "codex", install { message += " Codex asks you to review new hooks once: run /hooks in Codex and trust Col's." }
    return message
}

/// Whether an agent's settings call Col.
func isConnected(_ agent: Agent) -> Bool {
    let url = URL(fileURLWithPath: (agent.settings as NSString).expandingTildeInPath)
    var paths = [url.path]
    if agent.id == "copilot" { paths.append(legacyCopilotHooksPath()) }
    return paths.contains { path in
        guard let text = try? String(contentsOfFile: path, encoding: .utf8) else { return false }
        return mentionsCol(text)
    }
}

// MARK: Commands

let arguments = CommandLine.arguments.dropFirst()
// Zen or Firefox starting this command for Col's extension (docs/browser.md).
if BrowserHost.isStartedByBrowser(arguments) { BrowserHost.run() }
guard let command = arguments.first else {
    print(usage)
    exit(0)
}

switch command {
case "push":
    guard let id = arguments.dropFirst().first, !id.hasPrefix("--") else { fail("push needs an id") }
    let values = options(arguments.dropFirst(2))
    var body: [String: Any] = ["id": id]
    for key in ["title", "subtitle", "symbol", "tint", "text", "priority"] { body[key] = values[key] }
    if let progress = values["progress"] {
        guard let fraction = percentOrFraction(progress) else { fail("--progress takes 0 to 1, or a percentage") }
        body["progress"] = fraction
    }
    if let ttl = values["ttl"] {
        guard let ttl = seconds(ttl) else { fail("--ttl takes seconds") }
        body["ttl"] = ttl
    }
    _ = run("POST", "/v1/activities", body: json(body))

case "done":
    guard let id = arguments.dropFirst().first else { fail("done needs an id") }
    let text = options(arguments.dropFirst(2))["text"]
    let query = text.flatMap { $0.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) }.map { "?text=\($0)" } ?? ""
    _ = run("POST", "/v1/activities/\(id)/done\(query)")

case "remove":
    guard let id = arguments.dropFirst().first else { fail("remove needs an id") }
    _ = run("DELETE", "/v1/activities/\(id)")

case "list":
    let data = run("GET", "/v1/activities")
    let list = (try? JSONSerialization.jsonObject(with: data) as? [String: Any])?["activities"] as? [[String: Any]] ?? []
    if list.isEmpty { print("No activities.") }
    for item in list {
        let id = item["id"] as? String ?? ""
        let title = item["title"] as? String ?? ""
        let detail = (item["progress"] as? Double).map { "\(Int($0 * 100))%" } ?? (item["text"] as? String ?? "")
        print([id, title, detail].filter { !$0.isEmpty }.joined(separator: "  "))
    }

case "status":
    let data = run("GET", "/v1/status")
    let info = (try? JSONSerialization.jsonObject(with: data) as? [String: Any]) ?? [:]
    print("Col \(info["version"] ?? "") is running: \(info["activities"] ?? 0) activities, \(info["agents"] ?? 0) agent sessions.")

case "agent":
    let rest = Array(arguments.dropFirst())
    guard rest.count >= 2 else { fail("agent needs a name and a state") }
    let states = ["working": "Working", "waiting": "Waiting", "done": "Done", "idle": "Idle", "end": "End"]
    guard let state = states[rest[1].lowercased()] else { fail("state is working, waiting, done, idle or end") }
    // Anything after the options (Codex passes its event as a last argument) is ignored.
    var values: [String: String] = [:]
    var index = 2
    while index + 1 < rest.count, rest[index].hasPrefix("--") {
        values[String(rest[index].dropFirst(2))] = rest[index + 1]
        index += 2
    }
    var event: [String: Any] = ["hook_event_name": state, "agent_name": rest[0], "session_id": values["session"] ?? rest[0].lowercased()]
    if let message = values["message"] { event["message"] = message }
    event["cwd"] = FileManager.default.currentDirectoryPath
    // Agents call this from their own hooks: never fail loudly when Col is closed.
    _ = try? request("POST", "/v1/agents/events?agent=claude\(originQuery())", body: json(event), timeout: 3)

case "hook":
    let id = options(arguments.dropFirst())["agent"] ?? "claude"
    // An unknown agent still must not break the agent calling it.
    guard let agent = Agent.named(id) else { exit(0) }
    hook(agent)

case "hooks":
    let action = arguments.dropFirst().first ?? ""
    let values = options(arguments.dropFirst(2))
    let id = values["agent"] ?? "claude"
    guard id == "all" || Agent.named(id) != nil else { fail("unknown agent \(id): claude, codex, gemini, cursor, copilot or all") }
    let agents = id == "all" ? Agent.all : Agent.all.filter { $0.id == id }
    switch action {
    case "install", "uninstall":
        var failed = false
        for agent in agents {
            // With --agent all, only agents present on this Mac are connected.
            if id == "all", action == "install", !isInstalled(agent) {
                continue
            }
            do {
                print(try editSettings(agent, path: agents.count == 1 ? values["settings"] : nil, install: action == "install"))
            } catch ClientError.failed(let reason) {
                FileHandle.standardError.write(Data("colctl: \(reason)\n".utf8))
                failed = true
            }
        }
        exit(failed ? 1 : 0)
    case "status":
        for agent in Agent.all {
            print("\(agent.name.padding(toLength: 12, withPad: " ", startingAt: 0)) \(isConnected(agent) ? "connected" : "not connected")")
        }
    default:
        fail("hooks takes install, uninstall or status")
    }

case "widget":
    widgetCommand(Array(arguments.dropFirst()))

case "extensions":
    extensionsCommand(Array(arguments.dropFirst()))

case "help", "--help", "-h":
    print(usage)

default:
    fail("unknown command \(command). Run `colctl help`.")
}

func isInstalled(_ agent: Agent) -> Bool {
    let directory = ((agent.settings as NSString).deletingLastPathComponent as NSString).expandingTildeInPath
    if FileManager.default.fileExists(atPath: directory) { return true }
    guard agent.id == "copilot" else { return false }
    return [
        "/Applications/Visual Studio Code.app", NSHomeDirectory() + "/Applications/Visual Studio Code.app",
        "/Applications/Visual Studio Code - Insiders.app", NSHomeDirectory() + "/Applications/Visual Studio Code - Insiders.app",
        NSHomeDirectory() + "/.vscode/extensions",
    ]
        .contains { FileManager.default.fileExists(atPath: $0) }
}

// MARK: Widgets

/// A widget id as it goes in an address.
func widgetPath(_ id: String) -> String {
    id.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed.subtracting(CharacterSet(charactersIn: "/?#"))) ?? id
}

/// `colctl widget set|remove|list`: the widgets of the island's Widgets place, in the format of docs/widgets.md.
func widgetCommand(_ rest: [String]) {
    let action = rest.first ?? ""
    switch action {
    case "set":
        guard rest.count >= 2, !rest[1].hasPrefix("--") else { fail("widget set needs an id") }
        let id = rest[1]
        var widget: [String: Any] = [:]
        var lines: [String] = []
        var index = 2
        func value(_ flag: String) -> String {
            guard index + 1 < rest.count else { fail("\(flag) needs a value") }
            index += 1
            return rest[index]
        }
        while index < rest.count {
            let flag = rest[index]
            switch flag {
            case "--json":
                let source = value(flag)
                let data: Data
                if source == "-" {
                    data = FileHandle.standardInput.readDataToEndOfFile()
                } else {
                    guard let read = FileManager.default.contents(atPath: (source as NSString).expandingTildeInPath) else {
                        fail("cannot read \(source)")
                    }
                    data = read
                }
                guard let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
                    fail("\(source == "-" ? "stdin" : source) is not a JSON object")
                }
                widget.merge(object) { _, new in new }
            case "--title", "--value", "--unit", "--symbol", "--tint":
                widget[String(flag.dropFirst(2))] = value(flag)
            case "--progress":
                let text = value(flag)
                guard let fraction = percentOrFraction(text) else { fail("--progress takes 0 to 1, or a percentage") }
                widget["progress"] = fraction
            case "--line":
                lines.append(value(flag))
            case "--stale-after":
                guard let stale = seconds(value(flag)) else { fail("--stale-after takes seconds") }
                widget["staleAfter"] = stale
            case "--activity":
                widget["activity"] = true
            default:
                fail("unexpected argument \(flag)")
            }
            index += 1
        }
        if !lines.isEmpty { widget["lines"] = lines }
        widget["id"] = id
        _ = run("PUT", "/v1/widgets/\(widgetPath(id))", body: json(widget))
    case "remove":
        guard rest.count >= 2 else { fail("widget remove needs an id") }
        _ = run("DELETE", "/v1/widgets/\(widgetPath(rest[1]))")
    case "list":
        let data = run("GET", "/v1/widgets")
        let list = (try? JSONSerialization.jsonObject(with: data) as? [String: Any])?["widgets"] as? [[String: Any]] ?? []
        if list.isEmpty { print("No widgets.") }
        for item in list {
            let fields = [item["id"] as? String, item["title"] as? String, item["value"] as? String,
                          (item["fromURL"] as? Bool) == true ? "(from a URL)" : nil]
            print(fields.compactMap { $0 }.joined(separator: "  "))
        }
    default:
        fail("widget takes set, remove or list")
    }
}

// MARK: Extensions

/// Col's extensions folder.
func extensionsFolder() -> URL {
    URL(fileURLWithPath: NSHomeDirectory()).appendingPathComponent("Library/Application Support/Col/Extensions", isDirectory: true)
}

/// The file that keeps an extension off, inside its own folder: Col leaves the extension alone while it is there, and
/// removes it when the user turns the extension on. The same name as Col's (ExtensionRunner.offMarker). A function, not
/// a constant: the commands run before this part of the file would set one.
func offMarker() -> String { ".col-off" }

/// Col's settings, read only: the extensions turned off in its window. `COL_DEFAULTS_SUITE` points elsewhere, for
/// tests. colctl never writes them; only Col does.
func turnedOffInCol() -> Set<String> {
    let suite = ProcessInfo.processInfo.environment["COL_DEFAULTS_SUITE"] ?? "ch.rubencatalao.islet"
    return Set(UserDefaults(suiteName: suite)?.stringArray(forKey: "disabledExtensions") ?? [])
}

/// Text from a file, safe to print in a terminal: control characters, which could move the cursor or change what
/// the terminal shows, are written as escapes.
func printable(_ text: String) -> String {
    text.unicodeScalars.map { scalar -> String in
        let value = scalar.value
        let control = value < 0x20 || (0x7F...0x9F).contains(value) || (0x200B...0x200F).contains(value)
            || (0x202A...0x202E).contains(value) || (0x2066...0x2069).contains(value)
        return control ? String(format: "\\u{%X}", value) : String(scalar)
    }.joined()
}

/// What an extension's manifest says, once checked as Col checks it: a name, a command, an interval of 10 seconds to
/// a day. Nothing of the extension runs to check it.
struct Manifest {
    var name: String
    var command: String
    var interval: Double
    var description: String?

    static func read(_ folder: URL) throws -> Manifest {
        let file = folder.appendingPathComponent("extension.json")
        guard let data = FileManager.default.contents(atPath: file.path) else {
            throw ClientError.failed("\(printable(folder.path)) has no extension.json")
        }
        guard let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            throw ClientError.failed("\(printable(file.path)) is not a JSON object")
        }
        let name = (object["name"] as? String ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        let command = (object["command"] as? String ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        guard !name.isEmpty else { throw ClientError.failed("\(printable(file.path)) needs a \"name\"") }
        guard !command.isEmpty else { throw ClientError.failed("\(printable(file.path)) needs a \"command\"") }
        guard let interval = object["interval"] as? Double, interval.isFinite else {
            throw ClientError.failed("\(printable(file.path)) needs an \"interval\" in seconds")
        }
        return Manifest(name: name, command: command, interval: min(max(interval, 10), 86_400), description: object["description"] as? String)
    }
}

/// A folder name an extension can live under: no path, nothing hidden.
func isFolderName(_ name: String) -> Bool {
    !name.isEmpty && name.count <= 64 && !name.hasPrefix(".") && !name.contains("/") && !name.contains(":")
        && name.unicodeScalars.allSatisfy { $0.value >= 0x20 && $0.value != 0x7F }
}

/// Asks a running Col to read its extensions folder again; nothing when Col is closed.
func reloadExtensions() {
    _ = try? request("POST", "/v1/extensions/reload", timeout: 3)
}

/// Clones a repository into `folder`: shallow, without submodules, without running any of its hooks.
func cloneRepository(_ address: String, into folder: URL) throws -> URL {
    let ssh = address.hasPrefix("ssh://") || (address.hasPrefix("git@") && address.contains(":"))
    guard address.hasPrefix("https://") || ssh else {
        throw ClientError.failed("only https:// and ssh git addresses can be installed")
    }
    let target = folder.appendingPathComponent("repository")
    let process = Process()
    process.executableURL = URL(fileURLWithPath: "/usr/bin/git")
    process.arguments = ["-c", "core.hooksPath=/dev/null", "-c", "protocol.file.allow=never", "clone", "--depth", "1",
                         "--no-recurse-submodules", "--quiet", "--", address, target.path]
    process.environment = ["PATH": "/usr/bin:/bin", "HOME": NSHomeDirectory(), "GIT_TERMINAL_PROMPT": "0"]
    process.standardInput = FileHandle.nullDevice
    try process.run()
    process.waitUntilExit()
    guard process.terminationStatus == 0 else { throw ClientError.failed("git could not clone \(printable(address))") }
    return target
}

/// Checks an extension and puts it in Col's folder: copied into a hidden folder Col never reads, marked off unless
/// `on`, then renamed into place in one step, never over an extension already there. Nothing of it runs. Whatever
/// happens, the temporary folders go. Returns what to print.
func installExtension(_ source: String, path: String?, name chosen: String?, on: Bool) throws -> [String] {
    let files = FileManager.default
    let folder = extensionsFolder()
    var temporary: [URL] = []
    defer { temporary.forEach { try? files.removeItem(at: $0) } }

    let isRemote = ["https://", "http://", "ssh://", "git@"].contains { source.hasPrefix($0) }
    var root: URL
    if isRemote {
        let scratch = files.temporaryDirectory.appendingPathComponent("colctl-\(UUID().uuidString)")
        try files.createDirectory(at: scratch, withIntermediateDirectories: true)
        temporary.append(scratch)
        root = try cloneRepository(source, into: scratch)
    } else {
        root = URL(fileURLWithPath: (source as NSString).expandingTildeInPath).standardizedFileURL
        var isFolder: ObjCBool = false
        guard files.fileExists(atPath: root.path, isDirectory: &isFolder), isFolder.boolValue else {
            throw ClientError.failed("\(printable(source)) is not a folder")
        }
    }
    if let path {
        guard !path.split(separator: "/").contains("..") else { throw ClientError.failed("--path stays inside the extension's folder") }
        root = root.appendingPathComponent(path).standardizedFileURL
    }
    let manifest = try Manifest.read(root)
    var name = chosen ?? root.lastPathComponent
    if isRemote, path == nil, chosen == nil {
        // The repository's own name, without `.git`.
        name = source.split(whereSeparator: { $0 == "/" || $0 == ":" }).last.map(String.init) ?? "extension"
        if name.hasSuffix(".git") { name = String(name.dropLast(4)) }
    }
    guard isFolderName(name) else { throw ClientError.failed("\(printable(name)) cannot name an extension's folder: use --name") }
    let destination = folder.appendingPathComponent(name, isDirectory: true)
    guard !files.fileExists(atPath: destination.path) else {
        throw ClientError.failed("\(printable(name)) is already installed: colctl extensions remove \(printable(name)) first")
    }

    // Hidden, so Col never reads it while it is being copied.
    try files.createDirectory(at: folder, withIntermediateDirectories: true)
    let staging = folder.appendingPathComponent(".installing-\(UUID().uuidString)", isDirectory: true)
    temporary.append(staging)
    do {
        try files.copyItem(at: root, to: staging)
    } catch {
        throw ClientError.failed("could not copy \(printable(root.path)): \(error.localizedDescription)")
    }
    try? files.removeItem(at: staging.appendingPathComponent(".git"))
    try? files.removeItem(at: staging.appendingPathComponent(offMarker()))
    if !on {
        guard files.createFile(atPath: staging.appendingPathComponent(offMarker()).path, contents: Data()) else {
            throw ClientError.failed("could not mark \(printable(name)) off; nothing was installed")
        }
    }
    // In place in one step, and never over a folder that appeared meanwhile.
    guard renamex_np(staging.path, destination.path, UInt32(RENAME_EXCL)) == 0 else {
        throw ClientError.failed("could not put \(printable(name)) in place: \(String(cString: strerror(errno)))")
    }
    temporary.removeAll { $0 == staging }
    reloadExtensions()
    var lines = [
        "\(printable(manifest.name)) installed in \(printable(destination.path)).",
        "Every \(Int(manifest.interval)) seconds, Col runs: \(printable(manifest.command))",
    ]
    if !on {
        lines.append("It is off: read it, then turn it on in Col's settings, Developers.")
    } else if turnedOffInCol().contains(name) {
        lines.append("Col's settings still keep an extension of this name off: turn it on there, in Developers.")
    } else {
        lines.append("It is on.")
    }
    return lines
}

/// `colctl extensions list|install|remove`.
func extensionsCommand(_ rest: [String]) {
    let files = FileManager.default
    let folder = extensionsFolder()
    switch rest.first ?? "" {
    case "list":
        let names = ((try? files.contentsOfDirectory(atPath: folder.path)) ?? []).filter { !$0.hasPrefix(".") }.sorted()
        if names.isEmpty { print("No extensions in \(printable(folder.path)).") }
        let disabled = turnedOffInCol()
        for name in names {
            do {
                let manifest = try Manifest.read(folder.appendingPathComponent(name))
                let off = disabled.contains(name) || files.fileExists(atPath: folder.appendingPathComponent(name).appendingPathComponent(offMarker()).path)
                print("\(printable(name))  \(printable(manifest.name))  \(off ? "off" : "on"), every \(Int(manifest.interval))s: \(printable(manifest.command))")
            } catch ClientError.failed(let reason) {
                print("\(printable(name))  not an extension: \(reason)")
            } catch {
                print("\(printable(name))  not an extension")
            }
        }

    case "install":
        guard rest.count >= 2 else { fail("extensions install needs a folder or a git address") }
        var values: [String: String] = [:]
        var on = false
        var index = 2
        while index < rest.count {
            switch rest[index] {
            case "--on": on = true
            case "--path", "--name":
                guard index + 1 < rest.count else { fail("\(rest[index]) needs a value") }
                values[String(rest[index].dropFirst(2))] = rest[index + 1]
                index += 1
            default: fail("unexpected argument \(printable(rest[index]))")
            }
            index += 1
        }
        let lines: [String]
        do {
            lines = try installExtension(rest[1], path: values["path"], name: values["name"], on: on)
        } catch ClientError.failed(let reason) {
            fail(reason)
        } catch {
            fail("\(error)")
        }
        lines.forEach { print($0) }

    case "remove":
        guard rest.count >= 2 else { fail("extensions remove needs a name") }
        let wanted = rest[1]
        let names = ((try? files.contentsOfDirectory(atPath: folder.path)) ?? []).filter { !$0.hasPrefix(".") }
        let match = names.first { $0 == wanted }
            ?? names.first { (try? Manifest.read(folder.appendingPathComponent($0)))?.name.caseInsensitiveCompare(wanted) == .orderedSame }
        guard let match, isFolderName(match) else { fail("no extension named \(printable(wanted)). Run `colctl extensions list`.") }
        do {
            try files.trashItem(at: folder.appendingPathComponent(match), resultingItemURL: nil)
        } catch {
            fail("could not move \(printable(match)) to the Trash: \(error.localizedDescription)")
        }
        reloadExtensions()
        print("\(printable(match)) moved to the Trash.")

    default:
        fail("extensions takes list, install or remove")
    }
}
