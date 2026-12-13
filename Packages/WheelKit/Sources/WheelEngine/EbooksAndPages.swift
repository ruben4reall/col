import AppKit
import PDFKit

/// EPUB (read, write, → PDF) and Apple Pages documents (read-only).
///
/// Convert wheel:
/// - EPUB → PDF, DOCX, TXT, MD, HTML
/// - Pages → PDF, DOCX, TXT, MD, RTF, HTML, EPUB
/// - Text documents and PDFs → EPUB
///
/// Everything goes through one document model (EbooksAndPagesModel.swift), except EPUB → PDF and
/// EPUB → HTML, which keep the book's own markup and styles.
///
/// Options (`--opt key=value`; every one has a default):
/// - pdf: `paper` a4 | letter | a5 (default from the region), `margin` in points (54),
///   `preview` auto | no (Pages: use a PDF the document carries), `floating` auto | yes | no (Pages: text
///   boxes placed on pages; auto adds them when the body is empty)
/// - md: `images` false | true (true writes the pictures to a folder beside the file)
/// - epub: `title`, `author`, `language` (default from the source), `chapters` auto | page and
///   `ocr` true | false (PDF sources)
/// Self-tests: `snappy`, `pages-synthetic`, `epub-roundtrip`, `epub-pdf-background`, `ebooks-hardening`
/// (hostile inputs, EbooksAndPagesHardening.swift), `ebooks` (all).
enum EbooksAndPages: FeatureModule {
    static var commands: [WheelCommand] {
        [
            convert("pdf", "PDF", sources: readable, run: toPDF),
            convert("docx", "DOCX", sources: readable) { url, options, progress in
                try rich(url, options, progress, ext: "docx")
            },
            convert("txt", "TXT", sources: readable) { url, options, progress in
                let doc = try load(url, options, progress)
                guard doc.hasText else { throw ConversionError.unsupported(tr("There’s no text in \(url.lastPathComponent).")) }
                let out = outputURL(for: url, ext: "txt")
                try plainText(doc).write(to: out, atomically: true, encoding: .utf8)
                return [out]
            },
            convert("md", "Markdown", sources: readable, run: toMarkdown),
            convert("html", "HTML", sources: readable, run: toHTML),
            convert("rtf", "RTF", sources: Ext.pages) { url, options, progress in
                try rich(url, options, progress, ext: "rtf")
            },
            convert("epub", "EPUB", sources: Ext.textDocuments.union(Ext.pages).union(["pdf"]), run: toEPUB),
        ]
    }

    /// Formats this module reads into its document model.
    static let readable = Ext.ebooks.union(Ext.pages)

    private static func convert(_ id: String, _ title: String, sources: Set<String>,
                                run: @escaping (URL, ToolOptions, @escaping (Double) -> Void) throws -> [URL]) -> WheelCommand {
        WheelCommand(wheel: .convert, id: id, title: title, applies: { Ext.all($0, in: sources) }, run: { files, options, progress in
            var outputs: [URL] = []
            for (i, file) in files.enumerated() {
                outputs += try run(file, options) { progress((Double(i) + $0) / Double(files.count)) }
            }
            return outputs
        })
    }

    // MARK: Loading

    /// Any readable source as a document: EPUB, Pages, a text document or a PDF.
    static func load(_ url: URL, _ options: ToolOptions, _ progress: @escaping (Double) -> Void) throws -> Doc {
        let ext = Ext.of(url)
        var doc: Doc
        if Ext.ebooks.contains(ext) { doc = try EPUBBook(url: url).document(progress: progress) }
        else if Ext.pages.contains(ext) { doc = try PagesDocument.read(url, floating: options.string("floating", "auto")) }
        else if ext == "pdf" { doc = try pdfDocument(url, options: options, progress: progress) }
        else if Ext.textDocuments.contains(ext) { doc = try readTextDocument(url) }
        else { throw ConversionError.unsupported(tr("\(url.lastPathComponent) isn’t a book or a document Col can read.")) }
        if (doc.language ?? "").isEmpty { doc.language = EPUBWriter.detectLanguage(doc) }
        return doc
    }

    static func page(_ options: ToolOptions) -> EbooksAndPagesRenderer.Page {
        var page = EbooksAndPagesRenderer.Page()
        switch options.string("paper", "").lowercased() {
        case "a4": page.size = CGSize(width: 595.28, height: 841.89)
        case "letter": page.size = CGSize(width: 612, height: 792)
        case "a5": page.size = CGSize(width: 419.53, height: 595.28)
        default: break
        }
        page.margin = CGFloat(max(0, min(144, options.double("margin", 54))))
        return page
    }

    // MARK: Conversions

    private static func toPDF(_ url: URL, _ options: ToolOptions, _ progress: @escaping (Double) -> Void) throws -> [URL] {
        let out = outputURL(for: url, ext: "pdf")
        let pdf: PDFDocument
        if Ext.ebooks.contains(Ext.of(url)) {
            pdf = try EPUBBook(url: url).renderPDF(page: page(options), progress: progress)
        } else {
            // Pages: a PDF the document carries (Pages '09 "include preview") is the real layout; use it.
            let stored = PagesDocument.storedPreview(url)
            if options.string("preview", "auto") != "no", let stored, stored.isPDF, let doc = PDFDocument(data: stored.data),
               doc.pageCount > 0 {
                try stored.data.write(to: out, options: .atomic)
                return [out]
            }
            do {
                pdf = try renderPDF(try PagesDocument.read(url, floating: options.string("floating", "auto")),
                                    page: page(options), progress: progress)
            } catch let error as ConversionError {
                // No text to lay out: fall back to the first-page preview image if there is one.
                guard let stored, !stored.isPDF, let image = NSImage(data: stored.data),
                      let p = PDFPage(image: image) else { throw error }
                let single = PDFDocument()
                single.insert(p, at: 0)
                pdf = single
            }
        }
        guard pdf.pageCount > 0, pdf.write(to: out) else {
            try? FileManager.default.removeItem(at: out)
            throw ConversionError.toolFailed(tr("Couldn’t save \(out.lastPathComponent)."))
        }
        return [out]
    }

    /// DOCX and RTF through DocumentIO, from the document model's rich text.
    private static func rich(_ url: URL, _ options: ToolOptions, _ progress: @escaping (Double) -> Void, ext: String) throws -> [URL] {
        let doc = try load(url, options, progress)
        let out = outputURL(for: url, ext: ext)
        try DocumentIO.write(attributedString(doc), to: out, ext: ext)
        return [out]
    }

    private static func toMarkdown(_ url: URL, _ options: ToolOptions, _ progress: @escaping (Double) -> Void) throws -> [URL] {
        let doc = try load(url, options, progress)
        guard doc.hasText || options.bool("images", false) else {
            throw ConversionError.unsupported(tr("There’s no text in \(url.lastPathComponent)."))
        }
        let out = outputURL(for: url, ext: "md")
        var outputs = [out]
        var links: [String: String] = [:]
        if options.bool("images", false), !doc.pictures.isEmpty {
            // Pictures go in a new folder beside the Markdown file, linked relatively. An existing folder
            // is never written into: "<name> images 2", "<name> images 3", ... are tried instead.
            let folder = try newImagesFolder(beside: out)
            let folderName = folder.lastPathComponent
            for (id, pic) in doc.pictures.sorted(by: { $0.key < $1.key }) {
                try pic.data.write(to: folder.appendingPathComponent("\(id).\(pic.ext)"), options: .withoutOverwriting)
                links[id] = "\(folderName)/\(id).\(pic.ext)"
            }
            outputs.append(folder)
        }
        try markdown(doc, imagePath: { links[$0] }).write(to: out, atomically: true, encoding: .utf8)
        return outputs
    }

    /// Creates "<name> images" next to `markdown` (or "<name> images 2", ... when that exists). Creating it
    /// without intermediate folders fails if something appeared there meanwhile, so it is always new.
    static func newImagesFolder(beside markdown: URL) throws -> URL {
        let dir = markdown.deletingLastPathComponent()
        let base = markdown.deletingPathExtension().lastPathComponent + " images"
        let fm = FileManager.default
        for n in 1...10_000 {
            let candidate = dir.appendingPathComponent(n == 1 ? base : "\(base) \(n)", isDirectory: true)
            if fm.fileExists(atPath: candidate.path) { continue }
            do {
                try fm.createDirectory(at: candidate, withIntermediateDirectories: false)
                return candidate
            } catch where fm.fileExists(atPath: candidate.path) {
                continue   // created by someone else just now
            }
        }
        throw ConversionError.toolFailed(tr("Couldn’t find a free folder name for the pictures of \(markdown.lastPathComponent)."))
    }

    private static func toHTML(_ url: URL, _ options: ToolOptions, _ progress: @escaping (Double) -> Void) throws -> [URL] {
        let html: String
        if Ext.ebooks.contains(Ext.of(url)) {
            html = try EPUBBook(url: url).singleHTML(progress: progress)
        } else {
            html = standaloneHTML(try load(url, options, progress))
        }
        let out = outputURL(for: url, ext: "html")
        try html.write(to: out, atomically: true, encoding: .utf8)
        return [out]
    }

    private static func toEPUB(_ url: URL, _ options: ToolOptions, _ progress: @escaping (Double) -> Void) throws -> [URL] {
        var doc = try load(url, options, progress)
        guard doc.hasText || !doc.pictures.isEmpty else {
            throw ConversionError.unsupported(tr("There’s no text in \(url.lastPathComponent) to put in a book."))
        }
        if let t = options["title"], !t.isEmpty { doc.title = t }
        if let a = options["author"], !a.isEmpty { doc.author = a }
        if let l = options["language"], !l.isEmpty { doc.language = l }
        let out = outputURL(for: url, ext: "epub")
        try EPUBWriter.write(doc, to: out, fallbackTitle: url.deletingPathExtension().lastPathComponent)
        return [out]
    }
}
