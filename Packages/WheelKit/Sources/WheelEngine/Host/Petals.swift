import AppKit

/// One petal, as the wheel draws it.
public struct Petal: Identifiable, @unchecked Sendable {
    /// Stable, and what Settings turns on and off: "convert.pdf", "tools.crop", "actions.airDrop".
    public let id: String
    public let mode: WheelMode
    public let title: String
    /// Tools and actions have one; a format is its own name.
    public let symbol: String?
    fileprivate let perform: ([URL]) -> Void

    /// A petal of Col's own, beside the engine's: the shelf, a file kept floating.
    public init(id: String, mode: WheelMode, title: String, symbol: String?, perform: @escaping ([URL]) -> Void) {
        self.id = id
        self.mode = mode
        self.title = title
        self.symbol = symbol
        self.perform = perform
    }
}

/// A petal as Settings lists it, whatever files it is for.
public struct PetalChoice: Identifiable, Sendable, Hashable {
    public let id: String
    public let mode: WheelMode
    public let title: String
    public let symbol: String?
    public let group: PetalGroup

    public init(id: String, mode: WheelMode, title: String, symbol: String?, group: PetalGroup) {
        self.id = id
        self.mode = mode
        self.title = title
        self.symbol = symbol
        self.group = group
    }
}

public enum PetalGroup: String, CaseIterable, Sendable {
    case images, documents, media, files
}

/// The engine's front door.
public enum WheelEngine {
    /// Who hears about the jobs. Kept weakly.
    public static func report(to reporter: WheelReporter) { HUD.shared.reporter = reporter }

    /// Finds out once, off the main thread, what this Mac can encode, so the first wheel opens at once.
    public static func prepare() {
        DispatchQueue.global(qos: .utility).async { _ = Capabilities.shared }
    }

    /// The petals these files get on a wheel, in order. `isOn` is what Settings keeps. Main thread.
    public static func petals(_ mode: WheelMode, for files: [URL], isOn: (String) -> Bool) -> [Petal] {
        guard !files.isEmpty else { return [] }
        let first = leaders(mode, files)
        return all(mode, files).filter { isOn($0.id) }.sorted {
            (first.firstIndex(of: $0.id) ?? .max, rank($0.id)) < (first.firstIndex(of: $1.id) ?? .max, rank($1.id))
        }
    }

    /// Runs a petal on the files dropped on it. Main thread, outside a main-queue block (an editor may wait on WebKit).
    public static func perform(_ petal: Petal, on files: [URL]) { MainThread.async { petal.perform(files) } }

    public static func cancel(_ job: WheelJob) { JobRunner.cancel(job.id) }

    public static var isWorking: Bool { JobRunner.runningCount > 0 }

    /// Before the app quits: stops what runs, and leaves it a moment to take back its half-made files. Main thread.
    public static func cancelAll() {
        guard isWorking else { return }
        JobRunner.cancelAll()
        _ = JobRunner.atWork.wait(timeout: .now() + 1.5)
    }

    private static let ranks = Dictionary(uniqueKeysWithValues: catalogue.enumerated().map { ($1.id, $0) })
    private static func rank(_ id: String) -> Int { ranks[id] ?? .max }

    /// The petals that come first for these files, before the catalogue's order: what people do most with that kind.
    private static func leaders(_ mode: WheelMode, _ files: [URL]) -> [String] {
        let kinds = Set(files.map(MoreFormats.kind))
        guard kinds.count == 1, let kind = kinds.first else { return [] }
        switch (mode, kind) {
        case (.convert, .pdf):
            return ["docx", "jpg", "png", "txt", "xlsx", "pptx"].map { "convert.\($0)" }
        case (.convert, .video):
            return ["mp4", "mov", "webm", "gif", "mp3", "m4a", "wav"].map { "convert.\($0)" }
        case (.tools, .pdf):
            return (files.count > 1 ? ["tools.mergePDF"] : []) + ["editpdf", "organize", "compress", "split-pages", "protect", "unlock", "redact"].map { "tools.\($0)" }
        case (.tools, .video):
            return (files.count > 1 ? ["tools.merge"] : []) + ["trim", "compress", "crop", "extractAudio", "mute", "speed", "snapshot"].map { "tools.\($0)" }
        case (.tools, .audio):
            return (files.count > 1 ? ["tools.merge"] : []) + ["trim", "compress", "normalize", "split", "speed"].map { "tools.\($0)" }
        default:
            return []
        }
    }

    // MARK: Building them

    private static func all(_ mode: WheelMode, _ files: [URL]) -> [Petal] {
        var petals: [Petal] = []
        var formats: [OutputFormat] = []
        switch mode {
        case .convert:
            formats = OutputFormat.targets(forAll: files)
            petals = formats.map { format in
                Petal(id: "convert.\(format.rawValue)", mode: .convert, title: format.label, symbol: nil) { urls in
                    // Never encode a file again into the format it already has.
                    let todo = urls.filter { OutputFormat.targets(forAll: [$0]).contains(format) }
                    guard !todo.isEmpty else {
                        return HUD.shared.flash(tr("Already \(format.label)."), isError: true)
                    }
                    JobRunner.run(.convert(format), title: format.label, mode: .convert, symbol: nil, on: todo)
                }
            }
        case .tools:
            petals = FileTool.tools(for: files).map { tool in
                let title = tool.title
                return Petal(id: PetalNames.id(of: tool), mode: .tools, title: title, symbol: tool.symbol) { urls in
                    let operation: Operation
                    switch tool {
                    case .protect:
                        guard let password = PasswordPrompt.ask(title: title, message: tr("Opening the protected copy will need this password."),
                                                                confirm: true, button: tr("Protect")) else { return }
                        operation = .protect(password: password)
                    case .unlock:
                        guard let password = PasswordPrompt.ask(title: title, message: tr("Enter the PDF’s password to save a copy without one."),
                                                                confirm: false, button: tr("Unlock")) else { return }
                        operation = .unlock(password: password)
                    default:
                        operation = .tool(tool)
                    }
                    JobRunner.run(operation, title: title, mode: .tools, symbol: tool.symbol, on: urls)
                }
            }
        case .actions:
            petals = FileAction.allCases.map { action in
                Petal(id: "actions.\(action)", mode: .actions, title: action.title, symbol: action.symbol) { action.perform(on: $0) }
            }
        }

        // What the modules add. A format several of them write (PDF) is one petal.
        var taken = Set(petals.map(\.id))
        let commands = mode == .convert ? Registry.convertCommands(for: files, besides: formats) : Registry.commands(for: mode, files: files)
        for command in commands where taken.insert(PetalNames.id(of: command, for: files)).inserted {
            let title = PetalNames.title(of: command)
            petals.append(Petal(id: PetalNames.id(of: command, for: files), mode: mode, title: title, symbol: command.symbol) { urls in
                let go = {
                    if let present = command.present { return present(urls) }
                    var options: ToolOptions = [:]
                    if let ask = command.ask {
                        guard let answer = ask(urls) else { return }
                        options = answer
                    }
                    JobRunner.run(command, options, on: urls)
                }
                guard SoundAndVideoTools.mustWaitBefore(command, files: urls) else { return go() }
                SoundAndVideoTools.shared.whenAvailable(go) { HUD.shared.flash($0, isError: true, seconds: 6) }
            })
        }
        return petals
    }
}

#if DEBUG
extension WheelEngine {
    /// A window's contents drawn off the screen, to look at an editor without opening it.
    public static func picture(of id: String, files: [URL], options: [String: String], to file: URL) throws -> Bool {
        for module in Registry.modules {
            if let view = module.snapshot(id, files: files, options: options) {
                try Snapshot.writePNG(view, to: file)
                return true
            }
        }
        return false
    }

    /// A tool with its options given, without its window or its question.
    public static func runTool(_ id: String, files: [URL], options: [String: String]) throws -> [URL] {
        guard let work = Registry.command(.tools, named: id, files: files)?.run else { throw ConversionError.unsupported("No tool \(id) for these files.") }
        return try work(files, options) { _ in }
    }
}
#endif
