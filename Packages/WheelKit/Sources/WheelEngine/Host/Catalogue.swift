import Foundation

/// Every petal there is, in the order the wheel shows them: the most useful nearest the top. Settings lists them and
/// turns each on or off; a wheel only ever has those that are on and that suit the files.
extension WheelEngine {
    public static let catalogue: [PetalChoice] = formats + tools + actions

    /// The petals off until someone wants them: formats few people ask for, and tools another one covers.
    public static let offAtFirst: Set<String> = [
        "convert.bmp", "convert.photos-pptx", "convert.tsv", "convert.ods", "convert.wma", "convert.avi", "convert.wmv",
        "convert.opus", "convert.tar", "convert.gz", "convert.svg",
        "tools.halfSize", "tools.frame", "tools.qr", "tools.pdfa", "tools.channels", "tools.visualize", "tools.bleep",
        "actions.reveal",
    ]

    private static func format(_ id: String, _ title: String, _ group: PetalGroup) -> PetalChoice {
        PetalChoice(id: "convert.\(id)", mode: .convert, title: title, symbol: nil, group: group)
    }

    private static let formats: [PetalChoice] = [
        format("jpg", "JPG", .images), format("png", "PNG", .images), format("pdf", "PDF", .images),
        format("webp", "WEBP", .images), format("heic", "HEIC", .images), format("avif", "AVIF", .images),
        format("tiff", "TIFF", .images), format("gif", "GIF", .images), format("svg", "SVG", .images),
        format("bmp", "BMP", .images), format("photos-pptx", tr("PPTX from pictures"), .images),
        format("docx", "DOCX", .documents), format("xlsx", "XLSX", .documents), format("pptx", "PPTX", .documents),
        format("txt", "TXT", .documents), format("md", "Markdown", .documents), format("html", "HTML", .documents),
        format("rtf", "RTF", .documents), format("odt", "ODT", .documents), format("epub", "EPUB", .documents),
        format("csv", "CSV", .documents), format("ods", "ODS", .documents), format("tsv", "TSV", .documents),
        format("srt", "SRT", .documents), format("vtt", "VTT", .documents),
        format("mp4", "MP4", .media), format("mov", "MOV", .media), format("webm", "WEBM", .media),
        format("mkv", "MKV", .media), format("mp3", "MP3", .media), format("m4a", "M4A", .media),
        format("wav", "WAV", .media), format("flac", "FLAC", .media), format("ogg", "OGG", .media),
        format("aiff", "AIFF", .media), format("opus", "OPUS", .media), format("wma", "WMA", .media),
        format("avi", "AVI", .media), format("wmv", "WMV", .media),
        format("zip", "ZIP", .files), format("tar", "TAR", .files), format("gz", "GZIP", .files),
    ]

    /// A tool by the module's command it runs, so its name and its picture are the petal's own.
    private static func tool(_ id: String, _ group: PetalGroup) -> PetalChoice {
        let full = "tools.\(id)"
        if let tool = FileTool.allCases.first(where: { PetalNames.id(of: $0) == full }) {
            return PetalChoice(id: full, mode: .tools, title: tool.title, symbol: tool.symbol, group: group)
        }
        let command = Registry.commands.first { $0.wheel == .tools && PetalNames.id(of: $0) == full }
        return PetalChoice(id: full, mode: .tools, title: command.map(PetalNames.title) ?? id, symbol: command?.symbol, group: group)
    }

    private static let tools: [PetalChoice] = [
        tool("compress", .images), tool("crop", .images), tool("annotate", .images), tool("redact", .images),
        tool("adjust", .images), tool("background", .images), tool("resize", .images), tool("collage", .images),
        tool("makePDF", .images), tool("rotate", .images), tool("stripMetadata", .images), tool("extractText", .images),
        tool("compress-to", .images), tool("frame", .images), tool("halfSize", .images), tool("qr", .images),
        tool("mergePDF", .documents), tool("editpdf", .documents), tool("organize", .documents), tool("split-pages", .documents),
        tool("protect", .documents), tool("unlock", .documents), tool("pdfa", .documents), tool("slide-text", .documents),
        tool("merge", .media), tool("trim", .media), tool("extractAudio", .media), tool("mute", .media),
        tool("snapshot", .media), tool("speed", .media), tool("split", .media), tool("normalize", .media),
        tool("bleep", .media), tool("channels", .media), tool("visualize", .media),
        tool("extract", .files),
    ]

    private static let actions: [PetalChoice] = [FileAction.airDrop, .copy, .moveTo].map(action) + [
        PetalChoice(id: "actions.zip", mode: .actions, title: tr("Zip"), symbol: "doc.zipper", group: .files),
    ] + [FileAction.copyPath, .terminal, .reveal].map(action)

    private static func action(_ action: FileAction) -> PetalChoice {
        PetalChoice(id: "actions.\(action)", mode: .actions, title: action.title, symbol: action.symbol, group: .files)
    }
}
