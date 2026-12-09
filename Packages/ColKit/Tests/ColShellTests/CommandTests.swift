import Foundation
import Testing

/// `colctl`, built once from CLI for these tests, or nil when it does not build. The same folder each run,
/// emptied first, so runs do not pile up copies.
private let colctl: URL? = {
    let folderOfSources = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
        .appendingPathComponent("../../../../CLI").standardizedFileURL
    let sources = ((try? FileManager.default.contentsOfDirectory(atPath: folderOfSources.path)) ?? [])
        .filter { $0.hasSuffix(".swift") }.sorted().map { folderOfSources.appendingPathComponent($0).path }
    let folder = FileManager.default.temporaryDirectory.appendingPathComponent("col-colctl-tests")
    try? FileManager.default.removeItem(at: folder)
    try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    let tool = folder.appendingPathComponent("colctl")
    let process = Process()
    process.executableURL = URL(fileURLWithPath: "/usr/bin/xcrun")
    process.arguments = ["swiftc", "-swift-version", "6", "-module-name", "ColCommand"] + sources + ["-o", tool.path]
    process.standardOutput = FileHandle.nullDevice
    process.standardError = FileHandle.nullDevice
    guard (try? process.run()) != nil else { return nil }
    process.waitUntilExit()
    return process.terminationStatus == 0 ? tool.resolvingSymlinksInPath() : nil
}()

/// A home of its own for the command (CFFIXED_USER_HOME), so that nothing of the user's is read or written.
private struct FakeHome {
    let root: URL
    var home: URL { root.appendingPathComponent("home") }
    var bin: URL { home.appendingPathComponent(".local/bin") }

    init() throws {
        root = FileManager.default.temporaryDirectory.appendingPathComponent("col-home-\(UUID().uuidString)").resolvingSymlinksInPath()
        try FileManager.default.createDirectory(at: root.appendingPathComponent("home/.local/bin"), withIntermediateDirectories: true)
    }

    /// Runs the command at `tool` with these arguments, or, with `typed`, as a shell runs it when it is typed: found on
    /// the PATH, under its bare name, from another folder.
    func run(_ tool: URL, _ arguments: [String], typed: Bool = false, environment: [String: String] = [:]) throws -> (status: Int32, output: String) {
        let elsewhere = root.appendingPathComponent("elsewhere")
        try FileManager.default.createDirectory(at: elsewhere, withIntermediateDirectories: true)
        let process = Process()
        if typed {
            process.executableURL = URL(fileURLWithPath: "/bin/sh")
            process.arguments = ["-c", (["colctl"] + arguments).joined(separator: " ")]
        } else {
            process.executableURL = tool
            process.arguments = arguments
        }
        process.currentDirectoryURL = elsewhere
        process.environment = [
            "CFFIXED_USER_HOME": home.path, "HOME": home.path, "PATH": "\(bin.path):/usr/bin:/bin",
            "COL_SOCKET": root.appendingPathComponent("none.sock").path,
        ].merging(environment) { _, extra in extra }
        let pipe = Pipe()
        process.standardOutput = pipe
        process.standardError = pipe
        try process.run()
        let data = pipe.fileHandleForReading.readDataToEndOfFile()
        process.waitUntilExit()
        return (process.terminationStatus, String(decoding: data, as: UTF8.self))
    }

    func remove() { try? FileManager.default.removeItem(at: root) }
}

/// A file's permission bits.
private func permissions(of url: URL) throws -> Int {
    try #require(FileManager.default.attributesOfItem(atPath: url.path)[.posixPermissions] as? Int) & 0o777
}

/// The line `colctl hooks status` prints for an agent.
private func status(of agent: String, in output: String) -> String? {
    output.split(separator: "\n").first { $0.hasPrefix(agent) }.map(String.init)
}

struct CommandTests {
    /// Islet 1.2 wrote Copilot's hooks to a file of their own, islet.json, calling ~/.local/bin/islet. Disconnecting
    /// Copilot in Col sets that file aside even though Col's own, col.json, was never written.
    @Test func disconnectingCopilotSetsAsideIsletsHooks() throws {
        let tool = try #require(colctl)
        let fake = try FakeHome()
        defer { fake.remove() }
        let hooks = fake.home.appendingPathComponent(".copilot/hooks")
        try FileManager.default.createDirectory(at: hooks, withIntermediateDirectories: true)
        let command = "\"$HOME/.local/bin/islet\" hook --agent copilot"
        let events = ["SessionStart", "UserPromptSubmit", "PreToolUse", "PostToolUse", "Stop"]
        let settings = ["hooks": Dictionary(uniqueKeysWithValues: events.map { ($0, [["type": "command", "command": command, "timeout": 5]]) })]
        let islet = hooks.appendingPathComponent("islet.json")
        let written = try JSONSerialization.data(withJSONObject: settings, options: [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes])
        try written.write(to: islet)
        // The copy Islet kept of that file, readable by the Mac's other accounts.
        let isletCopy = hooks.appendingPathComponent("islet.json.islet-backup")
        try written.write(to: isletCopy)
        try FileManager.default.setAttributes([.posixPermissions: 0o644], ofItemAtPath: isletCopy.path)

        #expect(status(of: "GitHub Copil", in: try fake.run(tool, ["hooks", "status"]).output) == "GitHub Copil connected")

        let uninstall = try fake.run(tool, ["hooks", "uninstall", "--agent", "copilot"])
        #expect(uninstall.status == 0)
        #expect(uninstall.output.contains("Col's hooks removed"))
        #expect(!uninstall.output.contains("nothing to remove"))
        #expect(!FileManager.default.fileExists(atPath: islet.path))
        #expect(try Data(contentsOf: hooks.appendingPathComponent("islet.json.col-backup")) == written)
        #expect(!FileManager.default.fileExists(atPath: hooks.appendingPathComponent("col.json").path))
        #expect(try permissions(of: isletCopy) == 0o600)
        #expect(try Data(contentsOf: isletCopy) == written)
        #expect(status(of: "GitHub Copil", in: try fake.run(tool, ["hooks", "status"]).output) == "GitHub Copil not connected")

        // Nothing is left to remove the second time.
        #expect(try fake.run(tool, ["hooks", "uninstall", "--agent", "copilot"]).output.contains("nothing to remove"))
    }

    /// Connecting Copilot again writes Col's own file and sets Islet's aside, so that VS Code does not call Col twice.
    @Test func connectingCopilotSetsAsideIsletsHooks() throws {
        let tool = try #require(colctl)
        let fake = try FakeHome()
        defer { fake.remove() }
        let hooks = fake.home.appendingPathComponent(".copilot/hooks")
        try FileManager.default.createDirectory(at: hooks, withIntermediateDirectories: true)
        try Data(#"{"hooks":{"Stop":[{"command":"\"$HOME/.local/bin/islet\" hook --agent copilot","timeout":5,"type":"command"}]}}"#.utf8)
            .write(to: hooks.appendingPathComponent("islet.json"))
        let isletCopy = hooks.appendingPathComponent("islet.json.islet-backup")
        try Data("{}".utf8).write(to: isletCopy)
        try FileManager.default.setAttributes([.posixPermissions: 0o644], ofItemAtPath: isletCopy.path)

        let install = try fake.run(tool, ["hooks", "install", "--agent", "copilot"])
        #expect(install.status == 0)
        #expect(install.output.contains("islet.json.col-backup"))
        #expect(try permissions(of: isletCopy) == 0o600)
        #expect(!FileManager.default.fileExists(atPath: hooks.appendingPathComponent("islet.json").path))
        #expect(try String(contentsOf: hooks.appendingPathComponent("col.json"), encoding: .utf8).contains(".local/bin/colctl\\\" hook --agent copilot"))
        #expect(status(of: "GitHub Copil", in: try fake.run(tool, ["hooks", "status"]).output) == "GitHub Copil connected")

        #expect(try fake.run(tool, ["hooks", "uninstall", "--agent", "copilot"]).status == 0)
        #expect(status(of: "GitHub Copil", in: try fake.run(tool, ["hooks", "status"]).output) == "GitHub Copil not connected")
    }

    /// Typed in a terminal, the command is found on the PATH and only knows the name it was typed with: its links still
    /// lead to its own file, never to one of that name in the current folder.
    @Test func typedInATerminalTheCommandLinksToItself() throws {
        let built = try #require(colctl)
        let fake = try FakeHome()
        defer { fake.remove() }
        let tool = fake.root.appendingPathComponent("Applications/Col.app/Contents/Helpers/colctl")
        try FileManager.default.createDirectory(at: tool.deletingLastPathComponent(), withIntermediateDirectories: true)
        try FileManager.default.copyItem(at: built, to: tool)
        let colctl = fake.bin.appendingPathComponent("colctl")
        let islet = fake.bin.appendingPathComponent("islet")
        // The link Col made, and Islet's, which led into the app before it took its new name.
        try FileManager.default.createSymbolicLink(at: colctl, withDestinationURL: tool)
        try FileManager.default.createSymbolicLink(atPath: islet.path, withDestinationPath: fake.root.path + "/Applications/Islet.app/Contents/Helpers/islet")

        let install = try fake.run(tool, ["hooks", "install", "--agent", "claude"], typed: true)

        #expect(install.status == 0)
        #expect(try FileManager.default.destinationOfSymbolicLink(atPath: colctl.path) == tool.path)
        #expect(islet.resolvingSymlinksInPath().path == tool.path)
        #expect(FileManager.default.isExecutableFile(atPath: islet.path))
        #expect(try String(contentsOf: fake.home.appendingPathComponent(".claude/settings.json"), encoding: .utf8).contains(".local/bin/colctl\\\" hook"))
    }

    /// An extension is checked and copied, never run, and stays off until the user turns it on.
    @Test func extensionsAreCheckedAndInstalledOff() throws {
        let tool = try #require(colctl)
        let fake = try FakeHome()
        defer { fake.remove() }
        let suite = "col-tests-\(UUID().uuidString)"
        defer { UserDefaults.standard.removePersistentDomain(forName: suite) }
        let environment = ["COL_DEFAULTS_SUITE": suite]
        let source = fake.root.appendingPathComponent("countdown")
        try FileManager.default.createDirectory(at: source, withIntermediateDirectories: true)
        // A script that would leave a mark if anything ran it.
        try Data(#"{"name":"Countdown","command":"touch ran; printf '{}'","interval":2}"#.utf8)
            .write(to: source.appendingPathComponent("extension.json"))

        let install = try fake.run(tool, ["extensions", "install", source.path], environment: environment)
        #expect(install.status == 0)
        #expect(install.output.contains("It is off"))
        let installed = fake.home.appendingPathComponent("Library/Application Support/Col/Extensions/countdown")
        #expect(FileManager.default.fileExists(atPath: installed.appendingPathComponent("extension.json").path))
        #expect(!FileManager.default.fileExists(atPath: installed.appendingPathComponent("ran").path))
        #expect(!FileManager.default.fileExists(atPath: source.appendingPathComponent("ran").path))
        // Off from the moment it is there: the file that says so came in with it, and Col's settings are left alone.
        #expect(FileManager.default.fileExists(atPath: installed.appendingPathComponent(".col-off").path))
        #expect(UserDefaults(suiteName: suite)?.stringArray(forKey: "disabledExtensions") == nil)
        // Nothing of the copy is left behind.
        let extensions = fake.home.appendingPathComponent("Library/Application Support/Col/Extensions")
        #expect(try FileManager.default.contentsOfDirectory(atPath: extensions.path) == ["countdown"])
        // Listed as Col reads it: off, and at ten seconds at least.
        #expect(try fake.run(tool, ["extensions", "list"], environment: environment).output.contains("countdown  Countdown  off, every 10s"))
        // Never over an extension already there.
        let again = try fake.run(tool, ["extensions", "install", source.path], environment: environment)
        #expect(again.status == 1)
        #expect(again.output.contains("already installed"))
        // Turned on when asked, under another name.
        let on = try fake.run(tool, ["extensions", "install", source.path, "--name", "timer", "--on"], environment: environment)
        #expect(on.status == 0)
        #expect(on.output.contains("It is on"))
        #expect(!FileManager.default.fileExists(atPath: extensions.appendingPathComponent("timer/.col-off").path))
        #expect(try fake.run(tool, ["extensions", "list"], environment: environment).output.contains("timer  Countdown  on"))
        // A name Col's settings keep off stays off, and colctl says so rather than write Col's settings.
        UserDefaults(suiteName: suite)?.set(["clock"], forKey: "disabledExtensions")
        let kept = try fake.run(tool, ["extensions", "install", source.path, "--name", "clock", "--on"], environment: environment)
        #expect(kept.output.contains("still keep an extension of this name off"))
    }

    @Test func whatAManifestSaysIsPrintedHarmlessly() throws {
        let tool = try #require(colctl)
        let fake = try FakeHome()
        defer { fake.remove() }
        let source = fake.root.appendingPathComponent("sneaky")
        try FileManager.default.createDirectory(at: source, withIntermediateDirectories: true)
        // A name that would clear the terminal, and a command that would hide its end behind a carriage return.
        try Data(#"{"name":"Nice\u001b[2J","command":"./ok.sh\recho hidden","interval":60}"#.utf8)
            .write(to: source.appendingPathComponent("extension.json"))
        let install = try fake.run(tool, ["extensions", "install", source.path])
        #expect(install.status == 0)
        #expect(!install.output.contains("\u{1b}"))
        #expect(!install.output.contains("\r"))
        #expect(install.output.contains(#"Nice\u{1B}[2J"#))
        #expect(install.output.contains(#"./ok.sh\u{D}echo hidden"#))
    }

    @Test func aManifestThatIsNotRightIsRefused() throws {
        let tool = try #require(colctl)
        let fake = try FakeHome()
        defer { fake.remove() }
        let source = fake.root.appendingPathComponent("broken")
        try FileManager.default.createDirectory(at: source, withIntermediateDirectories: true)
        try Data(#"{"name":"Broken","interval":60}"#.utf8).write(to: source.appendingPathComponent("extension.json"))
        let install = try fake.run(tool, ["extensions", "install", source.path, "--on"])
        #expect(install.status == 1)
        #expect(install.output.contains(#"needs a "command""#))
        #expect(!FileManager.default.fileExists(atPath: fake.home.appendingPathComponent("Library/Application Support/Col/Extensions/broken").path))
        // Only https and ssh repositories, cloned without running anything of theirs.
        let plain = try fake.run(tool, ["extensions", "install", "http://example.com/ext.git"])
        #expect(plain.status == 1)
        #expect(plain.output.contains("only https:// and ssh"))
        #expect(try fake.run(tool, ["extensions", "install", source.path, "--name", "../x", "--on"]).status == 1)
    }

    @Test func widgetsNeedColRunningAndJSON() throws {
        let tool = try #require(colctl)
        let fake = try FakeHome()
        defer { fake.remove() }
        let set = try fake.run(tool, ["widget", "set", "temp", "--value", "21", "--unit", "°C", "--line", "Inside"])
        #expect(set.status == 1)
        #expect(set.output.contains("Col is not running"))
        let file = fake.root.appendingPathComponent("widget.json")
        try Data("[1, 2]".utf8).write(to: file)
        let bad = try fake.run(tool, ["widget", "set", "temp", "--json", file.path])
        #expect(bad.status == 1)
        #expect(bad.output.contains("is not a JSON object"))
        #expect(try fake.run(tool, ["widget", "set"]).output.contains("widget set needs an id"))
        // Numbers JSON cannot carry are refused, never a crash.
        let nan = try fake.run(tool, ["widget", "set", "temp", "--stale-after", "nan"])
        #expect(nan.status == 1)
        #expect(nan.output.contains("--stale-after takes seconds"))
        #expect(try fake.run(tool, ["widget", "set", "temp", "--progress", "inf"]).output.contains("--progress takes"))
        #expect(try fake.run(tool, ["push", "build", "--progress", "nan%"]).output.contains("--progress takes"))
        #expect(try fake.run(tool, ["push", "build", "--ttl", "-inf"]).output.contains("--ttl takes seconds"))
    }

    /// Zen and Firefox start the command with the host's manifest and the extension's id, then speak in frames: a
    /// 32-bit length, then JSON (docs/browser.md). Only downloads come through, and the command ends with the pipe.
    @Test func theBrowserBridgeAnswersInFramesAndRefusesTheRest() throws {
        let tool = try #require(colctl)
        let fake = try FakeHome()
        defer { fake.remove() }
        let process = Process()
        process.executableURL = tool
        process.arguments = [fake.root.appendingPathComponent("ch.rubencatalao.col.json").path, "col@rubencatalao.ch"]
        process.environment = ["HOME": fake.home.path, "COL_SOCKET": fake.root.appendingPathComponent("none.sock").path]
        let input = Pipe(), output = Pipe()
        process.standardInput = input
        process.standardOutput = output
        try process.run()
        func talk(_ message: [String: Any]) throws -> [String: Any] {
            let body = try JSONSerialization.data(withJSONObject: message)
            var length = UInt32(body.count)
            input.fileHandleForWriting.write(Data(bytes: &length, count: 4) + body)
            let header = output.fileHandleForReading.readData(ofLength: 4)
            let size = Int(header.withUnsafeBytes { $0.loadUnaligned(as: UInt32.self) })
            let reply = output.fileHandleForReading.readData(ofLength: size)
            return try #require(try JSONSerialization.jsonObject(with: reply) as? [String: Any])
        }
        let status = try talk(["seq": 1, "action": "status"])
        #expect(status["seq"] as? Int == 1 && status["ok"] as? Bool == false && status["error"] as? String == "notRunning")
        let escape = try talk(["seq": 2, "action": "remove", "id": "../widgets/temp"])
        #expect(escape["ok"] as? Bool == false && escape["error"] as? String == "remove needs an id")
        let other = try talk(["seq": 3, "action": "reload"])
        #expect(other["error"] as? String == "unknown action")
        let push = try talk(["seq": 4, "action": "push", "activity": ["id": "download-7", "title": "Report.pdf", "progress": 0.5]])
        #expect(push["ok"] as? Bool == false && push["error"] as? String == "notRunning")
        input.fileHandleForWriting.closeFile()
        process.waitUntilExit()
        #expect(process.terminationStatus == 0)
    }
}
