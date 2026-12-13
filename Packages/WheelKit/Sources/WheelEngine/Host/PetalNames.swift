import Foundation

/// What petals are called, and the ids Settings keeps.
enum PetalNames {
    /// Two commands that do the same thing to different files share a switch.
    private static let shared = ["crop-video": "crop", "redact-video": "redact"]

    /// Slides made from pictures have a switch of their own: handy for a PDF, they would be one petal too many on every
    /// photo's wheel.
    static func id(of command: WheelCommand, for files: [URL] = []) -> String {
        if command.id == "pptx", !files.isEmpty, files.allSatisfy({ FileKind.of($0) == .image }) { return "convert.photos-pptx" }
        return "\(command.wheel.rawValue).\(shared[command.id] ?? command.id)"
    }
    static func id(of tool: FileTool) -> String { tool == .split ? "tools.split-pages" : "tools.\(tool)" }

    /// A module's petal, by its English title, without the "…" of those that open a window. Formats are names.
    static func title(of command: WheelCommand) -> String {
        Bundle.module.localizedString(forKey: command.plainTitle, value: command.plainTitle, table: nil)
    }
}

extension FileTool {
    var title: String {
        switch self {
        case .compress: tr("Compress")
        case .stripMetadata: tr("Strip Metadata")
        case .halfSize: tr("Half Size")
        case .rotate: tr("Rotate")
        case .mute: tr("Mute")
        case .extractAudio: tr("Extract Audio")
        case .normalize: tr("Even Volume")
        case .mergePDF: tr("Merge PDF")
        case .makePDF: tr("Make PDF")
        case .split: tr("Split Pages")
        case .extractText: tr("Extract Text")
        case .protect: tr("Add Password")
        case .unlock: tr("Remove Password")
        }
    }

    var symbol: String {
        switch self {
        case .compress: "arrow.down.right.and.arrow.up.left"
        case .stripMetadata: "tag.slash"
        case .halfSize: "rectangle.compress.vertical"
        case .rotate: "rotate.right"
        case .mute: "speaker.slash"
        case .extractAudio: "waveform"
        case .normalize: "slider.horizontal.3"
        case .mergePDF: "rectangle.stack"
        case .makePDF: "doc.badge.plus"
        case .split: "square.split.2x1"
        case .extractText: "text.viewfinder"
        case .protect: "lock"
        case .unlock: "lock.open"
        }
    }
}

extension FileAction {
    var title: String {
        switch self {
        case .copy: tr("Copy")
        case .copyPath: tr("Copy Path")
        case .reveal: tr("Show in Finder")
        case .terminal: tr("Terminal")
        case .airDrop: tr("AirDrop")
        case .moveTo: tr("Move")
        }
    }

    var symbol: String {
        switch self {
        case .copy: "doc.on.doc"
        case .copyPath: "link"
        case .reveal: "folder"
        case .terminal: "terminal"
        case .airDrop: "dot.radiowaves.left.and.right"
        case .moveTo: "arrow.right.doc.on.clipboard"
        }
    }
}
