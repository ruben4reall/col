import AppKit
import PDFKit
import Testing
@testable import WheelEngine

/// The petals on real files: what comes out opens, is what was asked, and the original has not moved a byte.
@Suite(.serialized) struct ToolsTests {
    let folder: URL
    let photo: URL
    let document: URL

    init() throws {
        folder = FileManager.default.temporaryDirectory.appendingPathComponent("col-wheel-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        photo = folder.appendingPathComponent("photo.png")
        try Self.picture(width: 600, height: 400).write(to: photo)
        document = folder.appendingPathComponent("pages.pdf")
        try Self.pdf(["First page", "Second page", "Third page"]).write(to: document)
    }

    // MARK: Pictures

    @Test(arguments: ["jpg", "pdf", "tiff", "gif"]) func aPictureChangesFormat(_ id: String) throws {
        let before = try Data(contentsOf: photo)
        let format = try #require(OutputFormat(rawValue: id))
        let out = try #require(try Converter.perform(.convert(format), on: photo) { _ in }.first)
        #expect(out.pathExtension == id && out.deletingLastPathComponent().path == folder.path)
        if id != "pdf" { #expect(size(out) == CGSize(width: 600, height: 400)) } else { #expect(PDFDocument(url: out)?.pageCount == 1) }
        #expect(try Data(contentsOf: photo) == before)
        clean()
    }

    @Test func aSecondResultNeverTakesTheFirstOnesPlace() throws {
        let first = try #require(try Converter.perform(.convert(.jpg), on: photo) { _ in }.first)
        let second = try #require(try Converter.perform(.convert(.jpg), on: photo) { _ in }.first)
        #expect(first != second && FileManager.default.fileExists(atPath: first.path))
        clean()
    }

    @Test func aPictureIsCroppedTurnedAndResized() throws {
        #expect(size(try run("crop", [photo], ["x": "10", "y": "20", "w": "200", "h": "100"])) == CGSize(width: 200, height: 100))
        #expect(size(try run("crop", [photo], ["aspect": "1:1", "rotate": "90"])).width == 400)
        #expect(size(try run("resize", [photo], ["mode": "percent", "value": "50"])) == CGSize(width: 300, height: 200))
        #expect(size(try run("frame", [photo], ["width": "10", "unit": "px"])) == CGSize(width: 620, height: 420))
        #expect(size(try run("background", [photo], ["padding": "10"])).width > 600)
        clean()
    }

    @Test func whatIsRedactedIsGone() throws {
        let out = try run("redact", [photo], ["boxes": "0,0,300,400,black"])
        let data = try Data(contentsOf: out)
        let picture = try #require(NSBitmapImageRep(data: data))
        let hidden = try #require(picture.colorAt(x: 100, y: 100)?.usingColorSpace(.sRGB))
        let kept = try #require(picture.colorAt(x: 500, y: 100)?.usingColorSpace(.sRGB))
        #expect(hidden.redComponent + hidden.greenComponent + hidden.blueComponent < 0.05)
        #expect(kept.redComponent > 0.5)
        clean()
    }

    @Test func aPictureIsAdjustedAnnotatedAndGathered() throws {
        #expect(size(try run("adjust", [photo], ["exposure": "0.5"])) == CGSize(width: 600, height: 400))
        let marks = #"[{"type":"arrow","from":[10,10],"to":[200,200]},{"type":"text","at":[50,50],"text":"Col"}]"#
        #expect(try Data(contentsOf: run("annotate", [photo], ["annotations": marks])) != Data(contentsOf: photo))
        #expect(size(try run("collage", [photo, photo], ["width": "1000"])).width == 1000)
        clean()
    }

    // MARK: PDFs

    @Test func pagesAreMergedSplitAndLocked() throws {
        let merged = try #require(try Converter.performCombined(.tool(.mergePDF), on: [document, photo]) { _ in }.first)
        #expect(PDFDocument(url: merged)?.pageCount == 4)
        #expect(try Converter.perform(.tool(.split), on: document) { _ in }.isEmpty == false)
        let locked = try #require(try Converter.perform(.protect(password: "test-only"), on: document) { _ in }.first)
        #expect(PDFDocument(url: locked)?.isLocked == true)
        #expect(throws: (any Error).self) { try Converter.perform(.unlock(password: "wrong"), on: locked) { _ in } }
        let open = try #require(try Converter.perform(.unlock(password: "test-only"), on: locked) { _ in }.first)
        #expect(PDFDocument(url: open)?.isLocked == false && PDFDocument(url: open)?.pageCount == 3)
        clean()
    }

    @Test func textInAPDFIsReplaced() throws {
        let out = try run("editpdf", [document], ["find": "Second", "replace": "Other", "clean": "true"])
        let text = try #require(PDFDocument(url: out)?.string)
        #expect(text.contains("Other page") && !text.contains("Second"))
        #expect(PDFDocument(url: document)?.string?.contains("Second page") == true)
        clean()
    }

    @Test func pagesAreOrganized() throws {
        let out = try run("organize", [document], ["order": "3,1"])
        #expect(PDFDocument(url: out)?.pageCount == 2)
        #expect(PDFDocument(url: out)?.page(at: 0)?.string?.contains("Third") == true)
        clean()
    }

    // MARK: Archives

    @Test func anArchiveComesBackAsItWas() throws {
        let command = try #require(Registry.command(.actions, named: "zip", files: [photo, document]))
        let zip = try #require(try command.run?([photo, document], [:]) { _ in }.first)
        let back = try run("extract", [zip], [:])
        let names = FileManager.default.subpaths(atPath: back.path) ?? []
        #expect(names.contains { $0.hasSuffix("photo.png") } && names.contains { $0.hasSuffix("pages.pdf") })
        clean()
    }

    // MARK: Helpers

    private func run(_ id: String, _ files: [URL], _ options: ToolOptions) throws -> URL {
        let command = try #require(Registry.command(.tools, named: id, files: files), "\(id)")
        let work = try #require(command.run, "\(id)")
        return try #require(try work(files, options) { _ in }.first, "\(id)")
    }

    private func size(_ url: URL) -> CGSize {
        guard let source = CGImageSourceCreateWithURL(url as CFURL, nil), let image = CGImageSourceCreateImageAtIndex(source, 0, nil) else { return .zero }
        return CGSize(width: image.width, height: image.height)
    }

    private func clean() { try? FileManager.default.removeItem(at: folder) }

    private static func picture(width: Int, height: Int) throws -> Data {
        let image = try #require(NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: width, pixelsHigh: height, bitsPerSample: 8, samplesPerPixel: 4,
                                                  hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0))
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: image)
        NSColor(srgbRed: 0.9, green: 0.6, blue: 0.2, alpha: 1).setFill()
        CGRect(x: 0, y: 0, width: width, height: height).fill()
        NSGraphicsContext.restoreGraphicsState()
        return try #require(image.representation(using: .png, properties: [:]))
    }

    private static func pdf(_ pages: [String]) throws -> Data {
        let data = NSMutableData()
        var box = CGRect(x: 0, y: 0, width: 400, height: 500)
        let consumer = try #require(CGDataConsumer(data: data))
        let context = try #require(CGContext(consumer: consumer, mediaBox: &box, nil))
        for text in pages {
            context.beginPDFPage(nil)
            let line = CTLineCreateWithAttributedString(NSAttributedString(string: text, attributes: [.font: NSFont(name: "Helvetica", size: 24)!]))
            context.textPosition = CGPoint(x: 60, y: 400)
            CTLineDraw(line, context)
            context.endPDFPage()
        }
        context.closePDF()
        return data as Data
    }
}
