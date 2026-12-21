import AppKit
import ColCore
import SwiftUI

/// A session's own page, opened from its row: everything Col knows of it. Its title and what it does now, whole; its
/// requests with their buttons; the folder, the mode and the model; what it ran and changed; the agent's last message;
/// and its last steps, newest first. The user's own messages are counted, never shown.
struct AgentDetail: View {
    let session: AgentSession
    let agents: AgentCenter
    /// The session's requests, as the Live page draws them.
    let requests: [AgentCenter.PendingRequest]
    let card: (AgentCenter.PendingRequest, Int) -> AnyView
    let back: () -> Void

    private var transcript: AgentTranscript? { agents.transcripts[session.id] }

    var body: some View {
        VStack(alignment: .leading, spacing: 9) {
            header
            StateLine(state: session.state)
            ForEach(Array(requests.enumerated()), id: \.element.id) { position, request in
                card(request, position)
            }
            facts
            if let message = transcript?.lastMessage {
                Section(title: Text("Last message", bundle: .module)) {
                    ScrollView(.vertical) {
                        MarkdownText(markdown: message)
                            .padding(.horizontal, 10)
                            .padding(.vertical, 8)
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    .frame(maxHeight: 150)
                    .fixedSize(horizontal: false, vertical: true)
                    .background(RoundedRectangle(cornerRadius: Theme.innerRadius, style: .continuous).fill(Theme.fill))
                    .clipShape(RoundedRectangle(cornerRadius: Theme.innerRadius, style: .continuous))
                }
            }
            if !session.filesChanged.isEmpty {
                Section(title: Text("Files changed", bundle: .module)) {
                    FlowLayout(spacing: 5) {
                        ForEach(session.filesChanged.suffix(12).reversed(), id: \.self) { path in
                            FileChip(path: path)
                        }
                    }
                }
            }
            if !session.steps.isEmpty {
                Section(title: Text("Steps", bundle: .module)) {
                    VStack(alignment: .leading, spacing: 4) {
                        ForEach(session.steps.suffix(20).reversed()) { step in
                            StepRow(step: step)
                        }
                    }
                }
            }
        }
        .onAppear { agents.readTranscript(of: session.id) }
        .onExitCommand(perform: back)
    }

    private var header: some View {
        HStack(alignment: .top, spacing: 9) {
            Button(action: back) {
                Image(systemName: "chevron.backward")
                    .font(.system(size: 11.5, weight: .bold))
                    .foregroundStyle(.white)
                    .frame(width: 26, height: 26)
                    .background(Circle().fill(Theme.raisedFill))
                    .contentShape(Circle())
            }
            .buttonStyle(PressableStyle())
            .accessibilityLabel(Text("Back", bundle: .module))
            .keyboardShortcut(.cancelAction)
            AppIconView(icon: CodingAgent.icon(for: session.agent), size: 26)
            VStack(alignment: .leading, spacing: 2) {
                Text(verbatim: agents.title(of: session))
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(.white)
                    .lineLimit(2)
                    .fixedSize(horizontal: false, vertical: true)
                    .textSelection(.enabled)
                Text(verbatim: subtitle)
                    .font(.system(size: 11))
                    .foregroundStyle(Theme.secondaryText)
                    .lineLimit(1)
            }
            Spacer(minLength: 4)
            IslandChip(symbol: "arrow.up.forward.app", title: Text("Open", bundle: .module)) { agents.reveal(session) }
                .help(Text("Bring its window to the front", bundle: .module))
        }
    }

    /// Folder, agent, and how long Col has known the session.
    private var subtitle: String {
        var parts = [String]()
        if transcript?.title != nil { parts.append(session.project) }
        if let agent = session.agent { parts.append(agent) }
        let minutes = max(0, Int(Date().timeIntervalSince(session.started) / 60))
        parts.append(Duration.seconds(minutes * 60).formatted(.units(allowed: [.hours, .minutes], width: .abbreviated)))
        return parts.joined(separator: " · ")
    }

    /// The figures and the places, as chips that wrap.
    private var facts: some View {
        FlowLayout(spacing: 5) {
            if let folder = session.folder {
                Chip(symbol: "folder", text: Self.shortPath(folder), monospaced: true) {
                    NSWorkspace.shared.activateFileViewerSelecting([URL(fileURLWithPath: folder)])
                }
                .help(Text(verbatim: folder))
            }
            if let mode = session.mode { Chip(symbol: Self.modeSymbol(mode), text: Self.modeName(mode)) }
            if let model = transcript?.model { Chip(symbol: "cpu", text: Self.modelName(model)) }
            if session.turns > 0 { Chip(symbol: "text.bubble", text: String(localized: "\(session.turns) messages", bundle: .module)) }
            if session.toolsRun > 0 { Chip(symbol: "hammer", text: String(localized: "\(session.toolsRun) tools", bundle: .module)) }
            if session.commandsRun > 0 { Chip(symbol: "apple.terminal", text: String(localized: "\(session.commandsRun) commands", bundle: .module)) }
            if let added = transcript?.linesAdded, let removed = transcript?.linesRemoved, added + removed > 0 {
                Chip(symbol: "plusminus", text: "+\(added) −\(removed)", monospaced: true)
            }
            if let pull = transcript?.pullRequest {
                Chip(symbol: "arrow.triangle.pull", text: Self.pullName(pull)) {
                    if AskSession.opensOnTheWeb(pull) { NSWorkspace.shared.open(pull) }
                }
                .help(Text(verbatim: pull.absoluteString))
            }
        }
    }

    /// `~/Projets/islet`: the home folder shortened as Terminal writes it.
    static func shortPath(_ path: String) -> String {
        let home = NSHomeDirectory()
        return path == home ? "~" : path.hasPrefix(home + "/") ? "~" + path.dropFirst(home.count) : path
    }

    static func modeName(_ mode: String) -> String {
        switch mode {
        case "default": String(localized: "Asks first", bundle: .module)
        case "plan": String(localized: "Plan mode", bundle: .module)
        case "acceptEdits": String(localized: "Accepts edits", bundle: .module)
        case "auto": String(localized: "Auto mode", bundle: .module)
        case "bypassPermissions": String(localized: "Never asks", bundle: .module)
        case "dontAsk": String(localized: "Never asks", bundle: .module)
        default: mode
        }
    }

    static func modeSymbol(_ mode: String) -> String {
        switch mode {
        case "plan": "list.bullet.clipboard"
        case "auto": "wand.and.stars"
        case "bypassPermissions", "dontAsk": "exclamationmark.shield"
        case "acceptEdits": "pencil"
        default: "hand.raised"
        }
    }

    /// `claude-opus-5-5` reads `Opus 5.5`; a name Col does not know stays as it is.
    static func modelName(_ model: String) -> String {
        let parts = model.split(separator: "-").map(String.init)
        guard parts.first == "claude", parts.count >= 2 else { return model }
        let family = parts[1].prefix(1).uppercased() + parts[1].dropFirst()
        let version = parts.dropFirst(2).prefix { $0.allSatisfy(\.isNumber) && $0.count <= 2 }.joined(separator: ".")
        return version.isEmpty ? family : "\(family) \(version)"
    }

    /// `PR 132` for a pull request on GitHub; the host otherwise.
    static func pullName(_ url: URL) -> String {
        let parts = url.pathComponents
        if let index = parts.firstIndex(of: "pull"), index + 1 < parts.count, Int(parts[index + 1]) != nil {
            return "PR \(parts[index + 1])"
        }
        return url.host ?? url.absoluteString
    }
}

/// What the session does now, never cut: the whole command, file or message.
private struct StateLine: View {
    let state: AgentSession.State

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 7) {
            Circle().fill(tint).frame(width: 7, height: 7).alignmentGuide(.firstTextBaseline) { $0[.bottom] - 1 }
            text
                .font(.system(size: 12, weight: .medium))
                .foregroundStyle(.white.opacity(0.9))
                .fixedSize(horizontal: false, vertical: true)
                .textSelection(.enabled)
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 7)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: Theme.innerRadius, style: .continuous).fill(Theme.fill))
    }

    private var tint: Color {
        switch state {
        case .waiting: .orange
        case .working: Theme.accent
        case .done: RGBA.green.color
        case .idle: Theme.tertiaryText
        }
    }

    private var text: Text {
        switch state {
        case .idle: Text("Idle, waiting for a new message", bundle: .module)
        case .working(let detail): detail.map { Text(verbatim: $0) } ?? Text("Working", bundle: .module)
        case .waiting(let detail): detail.map { Text(verbatim: $0) } ?? Text("Waiting for you", bundle: .module)
        case .done: Text("Done", bundle: .module)
        }
    }
}

private struct Section<Content: View>: View {
    let title: Text
    @ViewBuilder let content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: 5) {
            title
                .font(Theme.Font.caption)
                .foregroundStyle(Theme.secondaryText)
                .accessibilityAddTraits(.isHeader)
            content
        }
    }
}

private struct Chip: View {
    let symbol: String
    let text: String
    var monospaced = false
    var action: (() -> Void)?

    var body: some View {
        let label = HStack(spacing: 4) {
            Image(systemName: symbol).font(.system(size: 9.5, weight: .semibold))
            Text(verbatim: text)
                .font(monospaced ? .system(size: 10.5, weight: .medium, design: .monospaced) : .system(size: 11, weight: .medium))
                .lineLimit(1)
                .truncationMode(.middle)
        }
        .foregroundStyle(action == nil ? Theme.secondaryText : .white.opacity(0.85))
        .padding(.horizontal, 8)
        .frame(height: 22)
        .background(Capsule().fill(Theme.fill))
        if let action {
            Button(action: action) { label.contentShape(Capsule()) }.buttonStyle(PressableStyle())
        } else {
            label
        }
    }
}

/// A file the session changed: its name, the whole path on hover; a click shows it in the Finder.
private struct FileChip: View {
    let path: String

    var body: some View {
        Button {
            NSWorkspace.shared.activateFileViewerSelecting([URL(fileURLWithPath: path)])
        } label: {
            Text(verbatim: URL(fileURLWithPath: path).lastPathComponent)
                .font(.system(size: 10.5, weight: .medium, design: .monospaced))
                .foregroundStyle(.white.opacity(0.8))
                .lineLimit(1)
                .padding(.horizontal, 7)
                .frame(height: 20)
                .background(RoundedRectangle(cornerRadius: 6, style: .continuous).fill(Theme.fill))
        }
        .buttonStyle(PressableStyle())
        .help(Text(verbatim: AgentDetail.shortPath(path)))
    }
}

private struct StepRow: View {
    let step: AgentStep

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 7) {
            Image(systemName: symbol)
                .font(.system(size: 10, weight: .semibold))
                .foregroundStyle(tint)
                .frame(width: 14)
            text
                .font(.system(size: 11.5))
                .foregroundStyle(step.kind == .prompt || step.kind == .done ? Theme.secondaryText : .white.opacity(0.82))
                .lineLimit(2)
                .truncationMode(.middle)
                .textSelection(.enabled)
            Spacer(minLength: 6)
            Text(verbatim: step.time.formatted(date: .omitted, time: .shortened))
                .font(Theme.Font.figure)
                .foregroundStyle(Theme.tertiaryText)
        }
    }

    private var symbol: String {
        switch step.kind {
        case .prompt: "person.fill"
        case .tool: step.byHelper ? "person.2.fill" : "hammer.fill"
        case .asked: "hand.raised.fill"
        case .failed: "xmark.octagon.fill"
        case .helper: "person.2.fill"
        case .notice: "bell.fill"
        case .done: "checkmark.circle.fill"
        }
    }

    private var tint: Color {
        switch step.kind {
        case .asked: .orange
        case .failed: RGBA.red.color
        case .done: RGBA.green.color
        case .notice: .orange.opacity(0.85)
        default: Theme.secondaryText
        }
    }

    private var text: Text {
        switch step.kind {
        case .prompt: Text("You sent a message", bundle: .module)
        case .done: Text("Answer finished", bundle: .module)
        case .helper: step.text.map { Text("Helper started: \($0)", bundle: .module) } ?? Text("Helper started", bundle: .module)
        default: Text(verbatim: step.text ?? "")
        }
    }
}
