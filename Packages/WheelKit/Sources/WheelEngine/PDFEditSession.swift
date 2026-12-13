import AppKit
import PDFKit

// The Edit PDF document session: the edit list (which is also the undo model), the candidate file (the
// original plus one pending incremental update, rebuilt from the original on every change, so the preview is
// the same bytes Save writes), line states for the UI, banners, and Save through the verification gate.

/// A line of the original document.
struct PDFLineID: Hashable, Codable, CustomStringConvertible {
    let page: Int
    let line: Int
    var description: String { "page \(page + 1) line \(line + 1)" }
}

/// How the rest of a line behaves when an edit changes its length.
enum PDFSpacing: String, CaseIterable, Codable {
    /// The rest of the line moves along, as when typing, and the line stays set as it was (its right edge or its
    /// middle stays where it was set to the right or centred). Text across a wide gap stays, unless it would be run into.
    case flow
    /// A kerning number after the new text keeps everything after it where it was.
    case keep
    /// Horizontal scaling (70–130 %) makes the line as wide as it was.
    case fit

    var title: String {
        switch self {
        case .flow: return tr("Flow")
        case .keep: return tr("Keep Position")
        case .fit: return tr("Fit Width")
        }
    }
}

/// For text inside a form drawn on several pages.
enum PDFEditScope: String, Codable { case allPages, thisPage }

/// Style of added text.
struct PDFTextStyle: Equatable, Codable {
    /// A PostScript font name installed on this Mac.
    var fontName: String = "Helvetica"
    var size: Double = 12
    /// sRGB, 0…1.
    var red: Double = 0, green: Double = 0, blue: Double = 0
    /// Bold or italic drawn by the PDF (a thickened outline, a slant) for a family without that face.
    var syntheticBold = false
    var syntheticItalic = false

    var color: CGColor { CGColor(srgbRed: red, green: green, blue: blue, alpha: 1) }

    init(fontName: String = "Helvetica", size: Double = 12, red: Double = 0, green: Double = 0, blue: Double = 0) {
        self.fontName = fontName; self.size = size; self.red = red; self.green = green; self.blue = blue
    }

    init(fontName: String, size: Double, color: CGColor) {
        self.fontName = fontName
        self.size = size
        let c = color.converted(to: CGColorSpace(name: CGColorSpace.sRGB)!, intent: .defaultIntent, options: nil)?.components ?? [0, 0, 0, 1]
        red = Double(c.count >= 3 ? c[0] : c[0]); green = Double(c.count >= 3 ? c[1] : c[0]); blue = Double(c.count >= 3 ? c[2] : c[0])
    }
}

/// A highlight or a picture (an image, a stamp, a signature) placed on a page, drawn over its content.
enum PDFMarkKind: Equatable {
    /// Page-space rectangles, painted with Multiply so the text under them stays readable. sRGB 0…1.
    case highlight(rects: [CGRect], red: Double, green: Double, blue: Double)
    /// PNG data shown upright (for the page's rotation) in `rect`, page space.
    case image(png: Data, rect: CGRect)

    var bounds: CGRect {
        switch self {
        case .highlight(let rects, _, _, _): return rects.reduce(CGRect.null) { $0.union($1) }
        case .image(_, let r): return r
        }
    }
}

struct PDFMark: Equatable {
    let id: UUID
    let page: Int
    let kind: PDFMarkKind
}

/// One entry of the edit list.
enum PDFEdit: Equatable {
    case text(line: PDFLineID, text: String, spacing: PDFSpacing, scope: PDFEditScope)
    case delete(line: PDFLineID, scope: PDFEditScope)
    case add(id: UUID, page: Int, origin: CGPoint, text: String, style: PDFTextStyle)
    /// A line redrawn in another font, size or colour (bold, italic): its text is removed and `text` drawn in `style`.
    case styled(line: PDFLineID, text: String, style: PDFTextStyle, scope: PDFEditScope)
    /// A line moved from where it would be, in page points. Beside whatever else is done to the line.
    case move(line: PDFLineID, offset: CGVector, scope: PDFEditScope)
    case mark(id: UUID, page: Int, kind: PDFMarkKind)

    var line: PDFLineID? {
        switch self {
        case .text(let l, _, _, _), .delete(let l, _), .styled(let l, _, _, _), .move(let l, _, _): return l
        case .add, .mark: return nil
        }
    }
    /// The line this changes the text (or look) of; nil for a move.
    var textLine: PDFLineID? { if case .move = self { return nil }; return line }
    var movedLine: PDFLineID? { if case .move(let l, _, _) = self { return l }; return nil }
    var addID: UUID? { if case .add(let id, _, _, _, _) = self { return id }; return nil }
    var markID: UUID? { if case .mark(let id, _, _) = self { return id }; return nil }
    var page: Int {
        switch self {
        case .text(let l, _, _, _), .delete(let l, _), .styled(let l, _, _, _), .move(let l, _, _): return l.page
        case .add(_, let p, _, _, _), .mark(_, let p, _): return p
        }
    }
}

enum PDFLineAvailability: Equatable {
    case editable
    case readOnly(String)

    var isEditable: Bool { self == .editable }
    var reason: String? { if case .readOnly(let r) = self { return r }; return nil }
}

/// Something about an editable line the inspector should say.
enum PDFLineNote: Equatable {
    /// Invisible text (render mode 3), usually OCR over a scan.
    case hiddenText
    /// OCR text over a scan whose picture can be read: edits are painted over the picture.
    case scannedText(font: String)
    /// Text used as a clipping path: only characters its font already has can be typed.
    case clippingText
    /// A Type 3 font: new characters come from a font on this Mac at an approximate size.
    case drawnGlyphs
    /// Not a multiple of 90°: edit it in a popover.
    case rotated(Double)

    var message: String {
        switch self {
        case .hiddenText: return tr("Hidden OCR text. Edits change only the searchable text.")
        case .scannedText(let font): return tr("Scanned text. Changes cover the old words in the picture and use \(font), the closest font on this Mac.")
        case .clippingText: return tr("This text shapes a clipping path, so only characters its font already has can be typed.")
        case .drawnGlyphs: return tr("This font is drawn by the PDF itself. New characters come from a font on this Mac and are approximate.")
        case .rotated(let a): return tr("This text is rotated \(Int(a.rounded()))°.")
        }
    }
}

/// Characters an edit takes from a font on this Mac.
struct PDFFontSubstitution: Equatable {
    var characters: Int
    var fontName: String
    /// The PDF's own font is installed; otherwise it's the closest match.
    var exact: Bool
    var approximate: Bool

    var description: String {
        let count = characters == 1 ? tr("1 character") : tr("\(characters) characters")
        if approximate { return tr("\(count) from \(fontName) (this Mac), approximate size") }
        return exact ? tr("\(count) from \(fontName) (this Mac)") : tr("\(count) from \(fontName) (closest match on this Mac)")
    }
}

/// A line as the UI draws it now.
struct PDFLineInfo {
    let id: PDFLineID
    let originalText: String
    let text: String
    /// Its text, look or position changed.
    let isEdited: Bool
    let isDeleted: Bool
    /// Its text or look changed (it isn't only moved).
    let hasTextChange: Bool
    /// How far it was moved, page points.
    let offset: CGVector
    /// The current outline in page space (bottom-left, bottom-right, top-right, top-left).
    let quad: [CGPoint]
    let originalQuad: [CGPoint]
    /// Baseline start in page space (where the line starts now), the baseline direction, and its angle in degrees
    /// (counter-clockwise).
    let origin: CGPoint
    let direction: CGVector
    let angle: Double
    /// Font size in page points.
    let pointSize: Double
    let color: CGColor
    let availability: PDFLineAvailability
    let notes: [PDFLineNote]
    /// "Embedded subset of Monaco".
    let fontDescription: String
    /// "2 characters from Helvetica (this Mac)".
    let substitutions: [PDFFontSubstitution]
    let spacing: PDFSpacing
    let scope: PDFEditScope
    /// Pages that show this text (more than 1 for text inside a shared form).
    let sharedPages: Int
    /// Points the new text runs past the room it has (0 when it fits).
    let overflow: Double
    /// Horizontal scale Fit Width used (1 = none).
    let fitScale: Double

    var isMoved: Bool { offset != .zero }

    var overflowMessage: String? {
        guard overflow >= 0.05 else { return nil }
        return tr("\(PDFNumber.format((overflow * 10).rounded() / 10)) pt too wide")
    }
}

/// Text added with Add Text, as it is now.
struct PDFAddedText {
    let id: UUID
    let page: Int
    let origin: CGPoint
    let text: String
    let style: PDFTextStyle
    let quad: [CGPoint]
    let substitutions: [PDFFontSubstitution]
}

/// Messages shown at the top of the canvas.
enum PDFEditBanner: Equatable {
    case signed
    case certified
    case scanned
    case ocrOnly
    /// Text inside a form drawn on several pages.
    case sharedText(pages: Int)
    case unreadable(String)

    var message: String {
        switch self {
        case .signed: return tr("This PDF is signed. Saving keeps the signed version, but viewers will show it was changed after signing.")
        case .certified: return tr("This PDF is certified against changes, so its text can’t be edited.")
        case .scanned: return tr("This page is a scanned image. Its text can’t be edited, but you can add text.")
        case .ocrOnly: return tr("This page is a scanned image with recognized text. Edited text covers the old words in the picture.")
        case .sharedText(let n): return tr("This text appears on \(n) pages.")
        case .unreadable(let why): return why
        }
    }
}

/// What changed, so the window can scroll to it and outline it after undo and redo.
struct PDFEditChange {
    let lines: [PDFLineID]
    let added: [UUID]
    let actionName: String
}

// MARK: - Session

final class PDFEditSession {
    let url: URL
    let originalData: Data
    let file: PDFObjectFile
    let originalDocument: PDFDocument
    let fonts: PDFEditFontCache
    let pages: [PDFObjectFile.Page]
    let signatures: PDFObjectFile.Signatures

    /// The edit list. Change it through the methods below, which register undo.
    private(set) var edits: [PDFEdit] = []
    /// Registers undo for every change (the window's undo manager).
    var undoManager: UndoManager?
    var onChange: ((PDFEditChange) -> Void)?
    /// "Remove replaced text from the file" (a full rewrite on save). Off by default; never for signed files.
    var removeReplacedText = false

    private var contents: [Int: PDFPageContent] = [:]
    private var build: PDFEditBuild?
    private var analysis: PDFEditAnalysis?
    private var candidateDoc: PDFDocument?
    private var blankedPreviews: [PDFLineID: PDFDocument] = [:]
    private var hiddenAddPreviews: [UUID: PDFDocument] = [:]
    private var evidenceComplete = false
    /// Per OCR line over a scan: how it looks in the picture (nil when it isn't one, or can't be read).
    private var scanLooks: [PDFLineID: PDFScanLook?] = [:]
    private var formPagesCache: [Int: Set<Int>]?

    var pageCount: Int { pages.count }
    var isReadOnly: Bool { signatures.noChangesAllowed }
    var hasChanges: Bool { !edits.isEmpty }
    /// Pages with at least one edit or added text (the sidebar's "edited" dot).
    var pagesWithChanges: Set<Int> { Set(edits.map(\.page)) }
    var canRemoveReplacedText: Bool { !signatures.signed }
    var removeReplacedTextUnavailableReason: String? {
        signatures.signed ? tr("Not available for signed PDFs: rewriting the file would remove the signed version.") : nil
    }

    convenience init(url: URL) throws {
        try self.init(data: try Data(contentsOf: url), url: url)
    }

    init(data: Data, url: URL) throws {
        self.url = url
        originalData = data
        let name = url.lastPathComponent
        guard let doc = PDFDocument(data: data) else { throw ConversionError.unreadable(name) }
        if doc.isEncrypted || doc.isLocked {
            throw ConversionError.unsupported(tr("\(name) is encrypted, so its text can’t be edited. Use Remove Password first."))
        }
        originalDocument = doc
        do { file = try PDFObjectFile(data) } catch {
            throw ConversionError.unsupported(tr("\(name) is damaged in a way Edit PDF can’t read: \(error.localizedDescription)"))
        }
        if file.isEncrypted {
            throw ConversionError.unsupported(tr("\(name) is encrypted, so its text can’t be edited. Use Remove Password first."))
        }
        pages = file.pages()
        guard pages.count == doc.pageCount, !pages.isEmpty else {
            throw ConversionError.unsupported(tr("\(name)’s pages can’t be read reliably, so it can’t be edited."))
        }
        fonts = PDFEditFontCache(file)
        signatures = file.signatures
    }

    // MARK: Reading

    /// The original page as Edit PDF reads it (lines in reading order).
    func content(page i: Int) -> PDFPageContent {
        if let c = contents[i] { return c }
        let doc = originalDocument
        let c = PDFPageContent(file: file, page: pages[i], fonts: fonts) { rect in
            let r = rect.insetBy(dx: min(0.5, rect.width * 0.05), dy: min(2, rect.height * 0.2))
            return doc.page(at: i)?.selection(for: r)?.string
        }
        contents[i] = c
        return c
    }

    func lines(page i: Int) -> [PDFTextLine] { content(page: i).lines }

    func line(_ id: PDFLineID) -> PDFTextLine? {
        guard id.page >= 0, id.page < pages.count else { return nil }
        let l = lines(page: id.page)
        return id.line >= 0 && id.line < l.count ? l[id.line] : nil
    }

    /// Line ids whose text contains `text`, in page and reading order.
    func find(_ text: String, page: Int? = nil) -> [PDFLineID] {
        let needle = text.precomposedStringWithCanonicalMapping
        guard !needle.isEmpty else { return [] }
        var out: [PDFLineID] = []
        for p in page.map({ [$0] }) ?? Array(0..<pages.count) where p >= 0 && p < pages.count {
            for l in lines(page: p) where l.text.precomposedStringWithCanonicalMapping.contains(needle) {
                out.append(PDFLineID(page: p, line: l.index))
            }
        }
        return out
    }

    func availability(_ id: PDFLineID) -> PDFLineAvailability {
        if signatures.noChangesAllowed { return .readOnly(tr("The signature on this PDF doesn’t allow changes.")) }
        guard let l = line(id) else { return .readOnly(tr("This line no longer exists.")) }
        let c = content(page: id.page)
        if let p = c.problems.first { return .readOnly(p) }
        if !cgStreamCountMatches(id.page) { return .readOnly(tr("This page’s content can’t be read reliably, so it can’t be edited.")) }
        let rs = l.runs.map { c.runs[$0] }
        for r in rs {
            guard let f = c.font(of: r) else { return .readOnly(tr("This text’s font is missing from the PDF.")) }
            if f.vertical { return .readOnly(tr("Vertical text can’t be edited yet.")) }
        }
        if rs.allSatisfy({ $0.fontFromGState }) { return .readOnly(tr("This text’s font is set in an unusual way, so it can’t be edited.")) }
        if l.units.allSatisfy({ $0.text.isEmpty || $0.run == nil }) {
            return .readOnly(tr("This text has no character information, so it can’t be edited."))
        }
        return .editable
    }

    private var cgCounts: [Int: Bool] = [:]
    /// The page's content streams as Core Graphics counts them, cross-checked against the page tree.
    private func cgStreamCountMatches(_ i: Int) -> Bool {
        if let v = cgCounts[i] { return v }
        var ok = true
        if let ref = originalDocument.page(at: i)?.pageRef {
            let cs = CGPDFContentStreamCreateWithPage(ref)
            let n = (CGPDFContentStreamGetStreams(cs) as? [Any])?.count ?? pages[i].contents.count
            ok = n == pages[i].contents.filter { file.object($0)?.stream != nil }.count
        }
        cgCounts[i] = ok
        return ok
    }

    func notes(_ id: PDFLineID) -> [PDFLineNote] {
        guard let l = line(id) else { return [] }
        let c = content(page: id.page)
        var n: [PDFLineNote] = []
        let rs = l.runs.map { c.runs[$0] }
        if l.hidden { n.append(scanLook(id).map { .scannedText(font: $0.fontDisplayName) } ?? .hiddenText) }
        if rs.contains(where: { $0.renderMode >= 4 }) { n.append(.clippingText) }
        if rs.contains(where: { c.font(of: $0)?.kind == .type3 }) { n.append(.drawnGlyphs) }
        let a = l.angle.truncatingRemainder(dividingBy: 90)
        if abs(a) > 0.5 && abs(abs(a) - 90) > 0.5 { n.append(.rotated(l.angle)) }
        return n
    }

    /// Pages that draw the form a line lives in (1 for ordinary page text).
    func sharedPages(_ id: PDFLineID) -> Int {
        guard let l = line(id) else { return 1 }
        let c = content(page: id.page)
        guard c.streams[l.stream].isForm else { return 1 }
        let n = c.streams[l.stream].objectNumber
        let uses = formPages()[n] ?? [id.page]
        return max(1, uses.count)
    }

    /// Form object number → pages that draw it.
    func formPages() -> [Int: Set<Int>] {
        if let formPagesCache { return formPagesCache }
        var map: [Int: Set<Int>] = [:]
        for i in 0..<min(pages.count, 2000) {
            for (n, _) in content(page: i).formUses { map[n, default: []].insert(i) }
        }
        formPagesCache = map
        return map
    }

    func banners(page i: Int) -> [PDFEditBanner] {
        var out: [PDFEditBanner] = []
        if signatures.noChangesAllowed { out.append(.certified) } else if signatures.signed { out.append(.signed) }
        let c = content(page: i)
        if let p = c.problems.first { out.append(.unreadable(p)) }
        let crop = pages[i].cropBox
        let covered = c.images.contains { img in
            let r = img.bounds.intersection(crop)
            return !r.isNull && r.width * r.height >= 0.5 * crop.width * crop.height
        }
        if covered {
            let visible = c.lines.filter { !$0.hidden }
            if c.lines.isEmpty { out.append(.scanned) }
            else if visible.isEmpty { out.append(.ocrOnly) }
        }
        return out
    }

    /// The banner for the selected line (shared text), if any.
    func banner(for id: PDFLineID) -> PDFEditBanner? {
        let n = sharedPages(id)
        return n > 1 ? .sharedText(pages: n) : nil
    }

    // MARK: Changing (each registers one undo step)

    /// Replaces a line's text (the edit is relative to the original line).
    func setText(_ newText: String, for id: PDFLineID, spacing: PDFSpacing? = nil, scope: PDFEditScope? = nil) throws {
        guard let l = line(id) else { throw ConversionError.unsupported(tr("That line doesn’t exist.")) }
        // One line at a time: line breaks and tabs typed into the editor become spaces.
        let text = newText.replacingOccurrences(of: "\r\n", with: " ").map { $0.isNewline || $0 == "\t" ? " " : String($0) }.joined()
        if case .readOnly(let why) = availability(id) { throw ConversionError.unsupported(why) }
        let old = edit(for: id)
        if case .styled(_, let t, let style, let sc)? = old {
            // A restyled line keeps its style while its text changes.
            if t == text { return }
            if text.trimmingCharacters(in: .whitespaces).isEmpty { try deleteLine(id, scope: scope ?? sc); return }
            try replaceEdits(edits.map { $0.textLine == id ? .styled(line: id, text: text, style: style, scope: scope ?? sc) : $0 },
                             actionName: tr("Edit Text"), lines: [id])
            return
        }
        if text.precomposedStringWithCanonicalMapping == l.text.precomposedStringWithCanonicalMapping {
            if old != nil { try replaceEdits(edits.filter { $0.textLine != id }, actionName: tr("Edit Text"), lines: [id]) }
            return
        }
        let sp = spacing ?? old?.spacingValue ?? .flow
        let sc = scope ?? old?.scopeValue ?? moveScope(id) ?? .thisPage
        let entry = PDFEdit.text(line: id, text: text, spacing: sp, scope: sc)
        if entry == old { return }
        var new = edits
        if let i = new.firstIndex(where: { $0.textLine == id }) { new[i] = entry } else { new.append(entry) }
        try replaceEdits(new, actionName: tr("Edit Text"), lines: [id])
    }

    /// Removes a line's text with a spacer, so nothing else moves.
    func deleteLine(_ id: PDFLineID, scope: PDFEditScope? = nil) throws {
        if case .readOnly(let why) = availability(id) { throw ConversionError.unsupported(why) }
        let sc = scope ?? edit(for: id)?.scopeValue ?? moveScope(id) ?? .thisPage
        var new = edits
        let entry = PDFEdit.delete(line: id, scope: sc)
        if let i = new.firstIndex(where: { $0.textLine == id }) { new[i] = entry } else { new.append(entry) }
        try replaceEdits(new, actionName: tr("Delete Text"), lines: [id])
    }

    /// Back to the original text, where it was.
    func revert(_ id: PDFLineID) {
        guard edits.contains(where: { $0.line == id }) else { return }
        try? replaceEdits(edits.filter { $0.line != id }, actionName: tr("Revert Text"), lines: [id])
    }

    func setSpacing(_ spacing: PDFSpacing, for id: PDFLineID) throws {
        guard let e = edit(for: id), case .text(_, let t, let sp, let sc) = e, sp != spacing else { return }
        try replaceEdits(edits.map { $0.textLine == id ? .text(line: id, text: t, spacing: spacing, scope: sc) : $0 },
                         actionName: tr("Change Spacing"), lines: [id])
    }

    func setScope(_ scope: PDFEditScope, for id: PDFLineID) throws {
        guard edits.contains(where: { $0.line == id }) else { return }
        func changed(_ e: PDFEdit) -> PDFEdit {
            switch e {
            case .text(let l, let t, let sp, _): return .text(line: l, text: t, spacing: sp, scope: scope)
            case .delete(let l, _): return .delete(line: l, scope: scope)
            case .styled(let l, let t, let st, _): return .styled(line: l, text: t, style: st, scope: scope)
            case .move(let l, let o, _): return .move(line: l, offset: o, scope: scope)
            case .add, .mark: return e
            }
        }
        try replaceEdits(edits.map { $0.line == id ? changed($0) : $0 }, actionName: scope == .allPages ? tr("Edit All Pages") : tr("Edit This Page"), lines: [id])
    }

    /// New text at a baseline origin in page space (upright for the page's rotation).
    @discardableResult
    func addText(_ text: String, page: Int, at origin: CGPoint, style: PDFTextStyle) throws -> UUID {
        guard page >= 0, page < pages.count else { throw ConversionError.unsupported(tr("Page \(page + 1) doesn’t exist.")) }
        if signatures.noChangesAllowed { throw ConversionError.unsupported(tr("The signature on this PDF doesn’t allow changes.")) }
        guard !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { throw ConversionError.unsupported(tr("Type some text to add.")) }
        let id = UUID()
        try replaceEdits(edits + [.add(id: id, page: page, origin: origin, text: text, style: style)], actionName: tr("Add Text"), added: [id])
        return id
    }

    func updateAddedText(_ id: UUID, text: String? = nil, origin: CGPoint? = nil, style: PDFTextStyle? = nil) throws {
        guard let i = edits.firstIndex(where: { $0.addID == id }), case .add(_, let p, let o, let t, let s) = edits[i] else { return }
        var new = edits
        new[i] = .add(id: id, page: p, origin: origin ?? o, text: text ?? t, style: style ?? s)
        if new == edits { return }
        try replaceEdits(new, actionName: origin != nil && text == nil ? tr("Move Text") : tr("Edit Text"), added: [id])
    }

    func removeAddedText(_ id: UUID) {
        guard edits.contains(where: { $0.addID == id }) else { return }
        try? replaceEdits(edits.filter { $0.addID != id }, actionName: tr("Delete Text"), added: [id])
    }

    // MARK: Moving a line

    /// How far a line was moved, page points.
    func offset(of id: PDFLineID) -> CGVector {
        for e in edits { if case .move(id, let o, _) = e { return o } }
        return .zero
    }

    /// Moves a line to `offset` from where its text would be, kept on the page. Zero puts it back.
    func setOffset(_ offset: CGVector, for id: PDFLineID, scope: PDFEditScope? = nil) throws {
        guard line(id) != nil else { throw ConversionError.unsupported(tr("That line doesn’t exist.")) }
        if case .readOnly(let why) = availability(id) { throw ConversionError.unsupported(why) }
        if case .delete? = edit(for: id) { throw ConversionError.unsupported(tr("The line is deleted. Revert it first.")) }
        let old = self.offset(of: id)
        let o = clampedOffset(offset, for: id)
        if o == old { return }
        let sc = scope ?? edit(for: id)?.scopeValue ?? moveScope(id) ?? .thisPage
        var new = edits.filter { $0.movedLine != id }
        if o != .zero { new.append(.move(line: id, offset: o, scope: sc)) }
        try replaceEdits(new, actionName: tr("Move Text"), lines: [id])
    }

    /// An offset that keeps the line's text on the page (text past the edge would never show), to a hundredth of a
    /// point. Text that was partly off the page to begin with may stay as far off as it was.
    func clampedOffset(_ offset: CGVector, for id: PDFLineID) -> CGVector {
        guard offset.dx.isFinite, offset.dy.isFinite, let l = line(id) else { return self.offset(of: id) }
        let old = self.offset(of: id)
        let quad = info(id)?.quad ?? l.quad
        let home = PDFEditGeometry.bounds(quad.isEmpty ? l.quad : quad).offsetBy(dx: -old.dx, dy: -old.dy)
        let crop = pages[id.page].cropBox
        func clamp(_ v: CGFloat, _ lo: CGFloat, _ hi: CGFloat) -> CGFloat {
            let a = min(0, lo), b = max(0, hi)
            return (min(max(v, a), b) * 100).rounded() / 100
        }
        var out = CGVector(dx: clamp(offset.dx, crop.minX - home.minX, crop.maxX - home.maxX),
                           dy: clamp(offset.dy, crop.minY - home.minY, crop.maxY - home.maxY))
        // Text that can't be drawn outside the box it's clipped to stays in it.
        let c = content(page: id.page)
        let runs = l.runs.map { c.runs[$0] }
        if let clip = runs.compactMap(\.clip).reduce(nil, { (a: CGRect?, b) in a.map { PDFPageContent.intersect($0, b) } ?? b }), scanLook(id) == nil, !c.canRedraw(l) {
            let ink = runs.reduce(CGRect.null) { box, r in
                guard let a = r.glyphs.first, let b = r.glyphs.last(where: { !$0.isSpace }) else { return box }
                return box.union(PDFEditAnalysis.inkBox(r, a.x0, b.x0 + b.width, rise: r.rise))
            }
            if !ink.isNull {
                out = CGVector(dx: clamp(out.dx, clip.minX - ink.minX, clip.maxX - ink.maxX), dy: clamp(out.dy, clip.minY - ink.minY, clip.maxY - ink.maxY))
            }
        }
        return out
    }

    // MARK: Style of a line

    /// True when the line is redrawn in a style of its own (it is then drawn whole: spacing doesn't apply).
    func isRestyled(_ id: PDFLineID) -> Bool { if case .styled? = edit(for: id) { return true }; return false }

    /// The style a line is drawn in now: its restyle, else its own font (or the scan's closest match), size and colour.
    func style(of id: PDFLineID) -> PDFTextStyle? {
        if case .styled(_, _, let st, _)? = edit(for: id) { return st }
        guard let l = line(id) else { return nil }
        if let scan = scanLook(id) { return scan.style }
        let font = editorFont(id).font
        let c = content(page: id.page)
        let fill = l.runs.first.map { c.runs[$0].fill } ?? [0]
        return PDFTextStyle(fontName: font.fontName, size: (l.pointSize * 100).rounded() / 100, color: PDFEditSession.color(fill))
    }

    /// Redraws a line in `style` (another font, bold, italic, size or colour), keeping its current text.
    func setStyle(_ style: PDFTextStyle, for id: PDFLineID) throws {
        guard let l = line(id) else { throw ConversionError.unsupported(tr("That line doesn’t exist.")) }
        if case .readOnly(let why) = availability(id) { throw ConversionError.unsupported(why) }
        guard NSFont(name: style.fontName, size: 12) != nil else { throw ConversionError.unsupported(tr("The font \(style.fontName) isn’t on this Mac.")) }
        let old = edit(for: id)
        var text = l.text
        switch old {
        case .text(_, let t, _, _)?: text = t
        case .styled(_, let t, _, _)?: text = t
        case .delete?: throw ConversionError.unsupported(tr("The line is deleted. Revert it first."))
        default: break
        }
        let entry = PDFEdit.styled(line: id, text: text, style: style, scope: old?.scopeValue ?? .thisPage)
        if entry == old { return }
        var new = edits
        if let i = new.firstIndex(where: { $0.textLine == id }) { new[i] = entry } else { new.append(entry) }
        try replaceEdits(new, actionName: tr("Change Style"), lines: [id])
    }

    // MARK: Highlights and pictures

    var marks: [PDFMark] {
        edits.compactMap { if case .mark(let id, let p, let k) = $0 { return PDFMark(id: id, page: p, kind: k) }; return nil }
    }

    @discardableResult
    func addMark(_ kind: PDFMarkKind, page: Int) throws -> UUID {
        guard page >= 0, page < pages.count else { throw ConversionError.unsupported(tr("Page \(page + 1) doesn’t exist.")) }
        if signatures.noChangesAllowed { throw ConversionError.unsupported(tr("The signature on this PDF doesn’t allow changes.")) }
        let id = UUID()
        let name: String
        switch kind { case .highlight: name = tr("Highlight"); case .image: name = tr("Add Picture") }
        try replaceEdits(edits + [.mark(id: id, page: page, kind: kind)], actionName: name, added: [id])
        return id
    }

    func updateMark(_ id: UUID, _ kind: PDFMarkKind, actionName: String) throws {
        guard let i = edits.firstIndex(where: { $0.markID == id }), case .mark(_, let p, let old) = edits[i], old != kind else { return }
        var new = edits
        new[i] = .mark(id: id, page: p, kind: kind)
        try replaceEdits(new, actionName: actionName, added: [id])
    }

    func removeMark(_ id: UUID) {
        guard let m = marks.first(where: { $0.id == id }) else { return }
        let name: String
        switch m.kind { case .highlight: name = tr("Remove Highlight"); case .image: name = tr("Remove Picture") }
        try? replaceEdits(edits.filter { $0.markID != id }, actionName: name, added: [id])
    }

    /// Sets the whole edit list (the undo model), rebuilding the candidate first; a refusal leaves everything as it was.
    func replaceEdits(_ new: [PDFEdit], actionName: String, lines: [PDFLineID] = [], added: [UUID] = []) throws {
        let old = edits
        let b = try makeBuild(new)
        edits = new
        build = b
        analysis = nil
        candidateDoc = nil
        blankedPreviews = [:]
        hiddenAddPreviews = [:]
        if let um = undoManager {
            um.registerUndo(withTarget: self) { s in try? s.replaceEdits(old, actionName: actionName, lines: lines, added: added) }
            um.setActionName(actionName)
        }
        onChange?(PDFEditChange(lines: lines, added: added, actionName: actionName))
    }

    private func edit(for id: PDFLineID) -> PDFEdit? { edits.first { $0.textLine == id } }

    private func moveScope(_ id: PDFLineID) -> PDFEditScope? { edits.first { $0.movedLine == id }?.scopeValue }

    /// Where the line is set, and where its text starts for a given width (page points): the engine's own answer, for
    /// the inline editor. Left for text drawn over a scan, whose edges are the picture's.
    func placement(_ id: PDFLineID) -> PDFLinePlacement? {
        guard let l = line(id), scanLook(id) == nil else { return nil }
        let c = content(page: id.page)
        // A line with parts set apart is laid out part by part.
        return c.hasWideGaps(l) ? nil : c.placement(of: l)
    }

    var addedTexts: [PDFAddedText] {
        let a = currentAnalysis()
        return edits.compactMap { e in
            guard case .add(let id, let p, let o, let t, let s) = e else { return nil }
            return PDFAddedText(id: id, page: p, origin: o, text: t, style: s, quad: a?.addedQuads[id] ?? [],
                                substitutions: build?.addSubstitutions[id] ?? [])
        }
    }

    // MARK: Candidate

    private func currentBuild() throws -> PDFEditBuild {
        if let build { return build }
        let b = try makeBuild(edits)
        build = b
        return b
    }

    /// Original + pending update: exactly what Save writes (before the gate).
    var candidateData: Data { (try? currentBuild())?.data ?? originalData }

    /// The candidate as a PDFDocument. Keep a strong reference while drawing its pages.
    var candidateDocument: PDFDocument {
        if let candidateDoc { return candidateDoc }
        let d = PDFDocument(data: candidateData) ?? originalDocument
        candidateDoc = d
        return d
    }

    /// The candidate with one more line removed (spacer delete), to draw behind the inline editor.
    func previewDocument(blanking id: PDFLineID) -> PDFDocument? {
        if let d = blankedPreviews[id] { return d }
        var list = edits.filter { $0.line != id }
        list.append(.delete(line: id, scope: edit(for: id)?.scopeValue ?? .thisPage))
        guard let b = try? makeBuild(list), let d = PDFDocument(data: b.data) else { return nil }
        blankedPreviews[id] = d
        return d
    }

    /// The candidate without one added text, to draw behind the inline editor while that text is edited.
    func previewDocument(hidingAdded id: UUID) -> PDFDocument? {
        if let d = hiddenAddPreviews[id] { return d }
        let list = edits.filter { $0.addID != id }
        let d: PDFDocument?
        if list.isEmpty { d = originalDocument }
        else { d = (try? makeBuild(list)).flatMap { PDFDocument(data: $0.data) } }
        hiddenAddPreviews[id] = d
        return d
    }

    private func currentAnalysis() -> PDFEditAnalysis? {
        if let analysis { return analysis }
        guard let b = try? currentBuild() else { return nil }
        let a = PDFEditAnalysis(session: self, build: b)
        analysis = a
        return a
    }

    func info(_ id: PDFLineID) -> PDFLineInfo? {
        guard let l = line(id) else { return nil }
        let c = content(page: id.page)
        let e = edit(for: id)
        let moved = offset(of: id)
        let changed = e != nil || moved != .zero
        let a = changed ? currentAnalysis() : nil
        let st = a?.lines[id]
        let firstRun = l.runs.first.map { c.runs[$0] }
        let font = firstRun.flatMap { c.font(of: $0) }
        var text = l.text
        var deleted = false
        var styled: PDFTextStyle?
        switch e {
        case .text(_, let t, _, _)?: text = t
        case .styled(_, let t, let st, _)?: text = t; styled = st
        case .delete?: text = ""; deleted = true
        default: break
        }
        // The picture is read when the line is edited or opened for typing (editorFont), not for every line listed.
        let scan = changed ? scanLook(id) : cachedScanLook(id)
        let quad = st?.quad ?? l.quad
        let styledName = styled.map { NSFont(name: $0.fontName, size: 12)?.displayName ?? $0.fontName }
        let home = scan?.origin ?? l.origin
        return PDFLineInfo(id: id, originalText: l.text, text: text, isEdited: changed, isDeleted: deleted, hasTextChange: e != nil, offset: moved,
                           quad: quad, originalQuad: l.quad,
                           origin: (scan == nil ? st?.origin : nil) ?? CGPoint(x: home.x + moved.dx, y: home.y + moved.dy),
                           direction: l.direction, angle: l.angle,
                           pointSize: styled?.size ?? scan?.style.size ?? l.pointSize,
                           color: styled?.color ?? scan?.style.color ?? PDFEditSession.color(firstRun?.fill ?? [0]), availability: availability(id),
                           notes: notes(id),
                           fontDescription: styledName.map { tr("\($0) (this Mac)") }
                               ?? scan.map { tr("Scanned text, drawn in \($0.fontDisplayName) (closest match on this Mac)") }
                               ?? font?.sourceDescription ?? tr("Unknown font"),
                           substitutions: build?.lineSubstitutions[id] ?? [], spacing: e?.spacingValue ?? .flow,
                           scope: e?.scopeValue ?? moveScope(id) ?? .thisPage, sharedPages: sharedPages(id), overflow: st?.overflow ?? 0,
                           fitScale: build?.fitScales[id] ?? 1)
    }

    /// The font the inline editor types in, sized in page points (multiply by the zoom).
    func editorFont(_ id: PDFLineID) -> (font: NSFont, source: PDFEditorFontSource) {
        if case .styled(_, _, let st, _)? = edit(for: id), let f = NSFont(name: st.fontName, size: CGFloat(st.size)) { return (f, .installed) }
        if let scan = scanLook(id), let f = NSFont(name: scan.style.fontName, size: CGFloat(scan.style.size)) { return (f, .similar) }
        guard let l = line(id), let r = l.runs.first else { return (NSFont.systemFont(ofSize: 12), .system) }
        let c = content(page: id.page)
        return PDFFontMatch.editorFont(for: c.font(of: c.runs[r]), size: CGFloat(max(1, l.pointSize)))
    }

    static func color(_ fill: [Double]) -> CGColor {
        func c(_ v: Double) -> CGFloat { CGFloat(min(1, max(0, v))) }
        switch fill.count {
        case 3: return CGColor(srgbRed: c(fill[0]), green: c(fill[1]), blue: c(fill[2]), alpha: 1)
        case 4:
            let k = fill[3]
            return CGColor(srgbRed: c((1 - fill[0]) * (1 - k)), green: c((1 - fill[1]) * (1 - k)), blue: c((1 - fill[2]) * (1 - k)), alpha: 1)
        default: return CGColor(srgbRed: c(fill.first ?? 0), green: c(fill.first ?? 0), blue: c(fill.first ?? 0), alpha: 1)
        }
    }

    /// "3 changes on 2 pages · 1 font substituted · Replaced text stays in the file’s history".
    var statusText: String {
        guard !edits.isEmpty else { return tr("No changes") }
        // A line that is edited and moved is one change.
        let n = edits.filter { $0.line == nil }.count + Set(edits.compactMap(\.line)).count
        let p = Set(edits.map(\.page)).count
        var parts = [n == 1 ? tr("1 change") : tr("\(n) changes"), p == 1 ? tr("1 page") : tr("\(p) pages")]
        let subs = build?.substitutedFonts.count ?? 0
        if subs > 0 { parts.append(subs == 1 ? tr("1 font substituted") : tr("\(subs) fonts substituted")) }
        if !removeReplacedText && edits.contains(where: { $0.textLine != nil }) { parts.append(tr("Replaced text stays in the file’s history")) }
        return parts.joined(separator: " · ")
    }

    // MARK: Saving

    /// Builds the output, runs the verification gate in memory and writes "<name> edited.pdf" next to the original
    /// (or `destination`). Nothing is written when the gate fails.
    @discardableResult
    func save(to destination: URL? = nil) throws -> URL {
        guard !edits.isEmpty else { throw ConversionError.unsupported(tr("There are no changes to save.")) }
        let b = try currentBuild()
        var out = b.data
        let compact = (removeReplacedText && canRemoveReplacedText) || file.rebuilt
        if compact {
            guard let m = try? PDFObjectFile(out) else { throw ConversionError.toolFailed(tr("The edited PDF couldn’t be read back, so nothing was saved.")) }
            out = PDFCompactWriter.rewrite(m)
        }
        let a = currentAnalysis() ?? PDFEditAnalysis(session: self, build: b)
        try PDFEditVerify.check(session: self, build: b, analysis: a, output: out, incremental: !compact)
        let target = destination ?? outputURL(for: url, ext: "pdf", suffix: " edited")
        do { try out.write(to: target, options: .atomic) } catch {
            throw ConversionError.toolFailed(tr("Couldn’t save \(target.lastPathComponent): \(error.localizedDescription)"))
        }
        return target
    }

    /// The current build and its analysis (self-tests and the gate).
    func currentBuildAndAnalysis() throws -> (build: PDFEditBuild, analysis: PDFEditAnalysis) {
        let b = try currentBuild()
        return (b, currentAnalysis() ?? PDFEditAnalysis(session: self, build: b))
    }

    /// The look if it has been worked out already (nil otherwise, without reading the picture).
    func cachedScanLook(_ id: PDFLineID) -> PDFScanLook? { scanLooks[id] ?? nil }

    /// How an OCR line over a scan looks in the picture; nil for every other line.
    func scanLook(_ id: PDFLineID) -> PDFScanLook? {
        if let cached = scanLooks[id] { return cached }
        let used = Set(scanLooks.values.compactMap { $0?.style.fontName })
        let look = PDFScanText.look(self, id, preferred: used)
        scanLooks[id] = .some(look)
        return look
    }

    // MARK: Building

    /// Every page has been read once, so codes used anywhere count as evidence.
    func ensureEvidence() {
        guard !evidenceComplete else { return }
        evidenceComplete = true
        for i in 0..<min(pages.count, 400) { _ = content(page: i) }
    }

    private func makeBuild(_ list: [PDFEdit]) throws -> PDFEditBuild {
        try PDFEditBuilder(session: self, edits: list).run()
    }
}

private extension PDFEdit {
    var spacingValue: PDFSpacing? { if case .text(_, _, let s, _) = self { return s }; return nil }
    var scopeValue: PDFEditScope? {
        switch self {
        case .text(_, _, _, let s), .delete(_, let s), .styled(_, _, _, let s), .move(_, _, let s): return s
        case .add, .mark: return nil
        }
    }
}

// MARK: - The build

/// The candidate update and what the UI and the gate need to know about it.
struct PDFEditBuild {
    let data: Data
    let written: Set<Int>
    /// Pages whose drawing may change.
    let editedPages: Set<Int>
    /// Per target object (or page copy), the splices into its decoded data: original range → new byte count.
    let splices: [PDFEditBuilder.Target: [(range: Range<Int>, length: Int)]]
    /// Original object → the object that holds its new data, per page (copy-on-write content and forms).
    let renames: [Int: [Int: Int]]
    let lineSubstitutions: [PDFLineID: [PDFFontSubstitution]]
    let addSubstitutions: [UUID: [PDFFontSubstitution]]
    let substitutedFonts: Set<String>
    let fitScales: [PDFLineID: Double]
    /// The new text of each edited line, for the read-back check.
    let expectedText: [PDFLineID: String]
    /// Pages with an Add Text stream: the object number of the appended stream.
    let addedStreams: [Int: Int]
    let addIDsByPage: [Int: [UUID]]
    /// Per page, scanned (OCR) lines whose new text the appended stream draws, in drawing order, before any added text.
    var scanLinesByPage: [Int: [PDFLineID]] = [:]
    /// Per page, the paper-coloured covers painted over old scanned words.
    var scanCovers: [Int: [CGRect]] = [:]
}

/// Turns the edit list into one incremental update.
final class PDFEditBuilder {
    enum Target: Hashable {
        case object(Int)
        case pageCopy(object: Int, page: Int)
        var object: Int {
            switch self { case .object(let n), .pageCopy(let n, _): return n }
        }
    }

    private struct Splice {
        let target: Target
        let range: Range<Int>
        let bytes: [UInt8]
        let order: Int
        /// The line it belongs to: a form's line is laid out once, so a later plan for it replaces all of an earlier one.
        var plan = 0
    }

    /// A piece of new text: in the run's own font, or a transplant.
    private struct Piece {
        var text: String
        var own: [UInt8]?
        var transplant: Int?
        /// Advance in text space for size 1, without Tc/Tw/Th.
        var width: Double
        var codes: [UInt32]
        /// Codes of a transplanted piece, in its scratch font.
        var foreignBytes: [UInt8] = []
    }

    private let session: PDFEditSession
    private let edits: [PDFEdit]
    private let file: PDFObjectFile
    private let update: PDFIncrementalUpdate
    private var splices: [Splice] = []
    private var order = 0
    private var currentPlan = 0
    /// The plan that owns each operator of a target.
    private var owners: [Target: [Int: Int]] = [:]
    private var requests: [PDFTransplant.Request] = []
    private var transplant: PDFTransplant.Result?
    private var copiedFonts: [Int: Int] = [:]
    private var copyMemo: [Int: Int] = [:]
    private var pendingDicts: [Int: PDFDict] = [:]
    private var pendingPages: [Int: PDFDict] = [:]
    private var pendingFormDicts: [Target: PDFDict] = [:]
    private var fontNames: [String: String] = [:]
    private var lineSubs: [PDFLineID: [PDFFontSubstitution]] = [:]
    private var addSubs: [UUID: [PDFFontSubstitution]] = [:]
    private var substitutedFonts = Set<String>()
    private var fitScales: [PDFLineID: Double] = [:]
    private var expected: [PDFLineID: String] = [:]
    private var contentRefCount: [Int: Int] = [:]
    private var editedPages = Set<Int>()
    /// Lines whose new text leaves the box they are clipped to: drawn at the end of the page instead, unclipped.
    private var lifted: [(id: PDFLineID, drawing: [UInt8])] = []

    init(session: PDFEditSession, edits: [PDFEdit]) {
        self.session = session
        self.edits = edits
        file = session.file
        update = PDFIncrementalUpdate(session.file)
        for p in session.pages { for n in p.contents { contentRefCount[n, default: 0] += 1 } }
    }

    // MARK: Plans

    /// Glyphs [g0, g1) of a run go; the host run also gets the new pieces there.
    private struct Cut {
        let run: Int
        var g0: Int
        var g1: Int
        /// The kerning gap just before, or just after, goes too (it was shown as a space, which the edit removed).
        var dropBefore = false
        var dropAfter = false
        /// An insertion right after glyph g0 − 1, before any kerning that follows it.
        var afterPrevious = false
    }

    private struct LinePlan {
        let id: PDFLineID
        let content: PDFPageContent
        let line: PDFTextLine
        let spacing: PDFSpacing
        let scope: PDFEditScope
        let delete: Bool
        var cuts: [Cut]
        var host: Int?
        var middle: String
        var pieces: [Piece] = []
        var newText: String
        /// Runs placed after a gap that was shown as a space, which the edit removed.
        var closedGaps: Set<Int> = []
        /// Nothing of the line comes before the new text, and something visible comes after it.
        var changesStart = false
        /// How far the line is moved, page space.
        var offset = CGVector.zero

        var cutsByRun: [Int: Cut] { Dictionary(cuts.map { ($0.run, $0) }, uniquingKeysWith: { a, _ in a }) }
    }

    /// What an edit does to one run's widths, in text space.
    private struct RunChange {
        var oldAdvance = 0.0
        var newAdvance = 0.0
        /// The end of the last visible character, from the run's start.
        var visibleEnd: Double?
        var delta: Double { newAdvance - oldAdvance }
    }

    /// How a run's drawing is placed: its start moved along the baseline and across it (text space), and squeezed.
    private struct Placing {
        var x = 0.0
        var rise = 0.0
        var scale = 1.0
        /// Parts of the run set apart by wide kerning: the part that starts at a glyph moves this much more than what's
        /// before it (and follows it, where that grew).
        var inner: [(glyph: Int, x: Double)] = []
        /// What the inner moves add up to.
        var innerSum: Double { inner.reduce(0) { $0 + $1.x } }
    }

    /// An OCR line over a scan: its invisible text is deleted, the old ink covered and the new text drawn visibly.
    private struct ScanPlan {
        let id: PDFLineID
        var look: PDFScanLook
        /// Nil for a delete (cover only).
        let text: String?
        let spacing: PDFSpacing
        let request: Int?
        /// Baseline direction, page space (restyled lines keep theirs).
        var direction = CGVector(dx: 1, dy: 0)
        /// The line a restyle redraws: it stays set to the left, centred or to the right, as it was.
        var line: PDFTextLine? = nil
        /// Unchanged words before the edit: left as they are in the picture and written as invisible text, so the
        /// line still reads whole.
        var keptText: String? = nil
        var keptRequest: Int? = nil
        var keptOrigin: CGPoint = .zero
    }

    /// Narrows a scanned line's edit to its first changed word: the cover starts there and only the words from
    /// there on are drawn. Nil when the whole line is redrawn.
    private func narrowed(_ look: PDFScanLook, old: String, new: String) -> (look: PDFScanLook, kept: String, drawn: String)? {
        guard let starts = look.wordStarts else { return nil }
        let o = old.split(separator: " ").map(String.init), n = new.split(separator: " ").map(String.init)
        guard starts.count == o.count else { return nil }
        var p = 0
        while p < o.count, p < n.count, o[p] == n[p] { p += 1 }
        guard p > 0, p < o.count, p < n.count else { return nil }
        let drawn = n[p...].joined(separator: " ")
        let font = CTFontCreateWithName(look.style.fontName as CFString, CGFloat(look.style.size), nil)
        let lead = PDFScanText.inkBounds(drawn, font).minX
        let x = starts[p]
        let pad = max(0.75, 0.06 * look.style.size)
        var l = look
        let c = look.cover
        let x0 = max(c.minX, x - pad)
        l = PDFScanLook(cover: CGRect(x: x0, y: c.minY, width: c.maxX - x0, height: c.height), paper: look.paper, ink: look.ink,
                        style: look.style, origin: CGPoint(x: x - (lead.isFinite ? lead : 0), y: look.origin.y),
                        inkWidth: Double(look.inkRight - x), wordStarts: look.wordStarts, inkRight: look.inkRight)
        return (l, n[..<p].joined(separator: " "), drawn)
    }

    private struct AddPlan {
        let id: UUID
        let page: Int
        let origin: CGPoint
        let text: String
        let style: PDFTextStyle
        var request: Int
    }

    func run() throws -> PDFEditBuild {
        guard !edits.isEmpty else {
            return PDFEditBuild(data: session.originalData, written: [], editedPages: [], splices: [:], renames: [:],
                                lineSubstitutions: [:], addSubstitutions: [:], substitutedFonts: [], fitScales: [:],
                                expectedText: [:], addedStreams: [:], addIDsByPage: [:])
        }
        var plans: [LinePlan] = []
        var adds: [AddPlan] = []
        var scans: [ScanPlan] = []
        var marks: [(id: UUID, page: Int, kind: PDFMarkKind)] = []
        var offsets: [PDFLineID: CGVector] = [:]
        for case .move(let id, let offset, _) in edits { offsets[id] = offset }
        let changedLines = Set(edits.compactMap(\.textLine))
        for e in edits {
            switch e {
            case .move(let id, let offset, let scope):
                // Moved and changed: the line's other entry carries the offset.
                if changedLines.contains(id) { continue }
                guard let l = session.line(id) else { throw ConversionError.unsupported(tr("\(id) doesn’t exist.")) }
                if let look = session.scanLook(id) {
                    // Words in a picture can't move: they are covered, and drawn again where they go.
                    let shown = String(l.text.reversed().drop(while: { $0 == " " }).reversed())
                    plans.append(try plan(id, newText: "", spacing: .keep, scope: scope, delete: true))
                    requests.append(PDFTransplant.Request(text: shown, font: CTFontCreateWithName(look.style.fontName as CFString, 100, nil)))
                    scans.append(ScanPlan(id: id, look: look.moved(offset), text: shown, spacing: .fit, request: requests.count - 1))
                } else {
                    if case .readOnly(let why) = session.availability(id) { throw ConversionError.unsupported(why) }
                    plans.append(LinePlan(id: id, content: session.content(page: id.page), line: l, spacing: .flow, scope: scope, delete: false,
                                          cuts: [], host: nil, middle: "", newText: l.text, offset: offset))
                }
            case .text(let id, let text, let spacing, let scope):
                if let look = session.scanLook(id) {
                    let offset = offsets[id] ?? .zero
                    let shown = String(text.reversed().drop(while: { $0 == " " }).reversed())
                    if PDFTransplant.isEmoji(shown) { throw ConversionError.unsupported(tr("Emoji can’t be added as PDF text.")) }
                    plans.append(try plan(id, newText: "", spacing: .keep, scope: scope, delete: true))
                    if shown.trimmingCharacters(in: .whitespaces).isEmpty {
                        scans.append(ScanPlan(id: id, look: look, text: nil, spacing: spacing, request: nil))
                    } else if offset == .zero, let old = session.line(id)?.text, let nw = narrowed(look, old: old, new: shown) {
                        let f = CTFontCreateWithName(look.style.fontName as CFString, 100, nil)
                        requests.append(PDFTransplant.Request(text: nw.kept + " ", font: f))
                        let keptReq = requests.count - 1
                        requests.append(PDFTransplant.Request(text: nw.drawn, font: f))
                        var sp = ScanPlan(id: id, look: nw.look, text: shown, spacing: spacing, request: requests.count - 1)
                        sp.keptText = nw.kept
                        sp.keptRequest = keptReq
                        sp.keptOrigin = look.origin
                        scans.append(sp)
                    } else {
                        requests.append(PDFTransplant.Request(text: shown, font: CTFontCreateWithName(look.style.fontName as CFString, 100, nil)))
                        scans.append(ScanPlan(id: id, look: look.moved(offset), text: shown, spacing: spacing, request: requests.count - 1))
                    }
                } else {
                    var p = try plan(id, newText: text, spacing: spacing, scope: scope, delete: false)
                    p.offset = offsets[id] ?? .zero
                    plans.append(p)
                }
            case .delete(let id, let scope):
                plans.append(try plan(id, newText: "", spacing: .keep, scope: scope, delete: true))
                if let look = session.scanLook(id) { scans.append(ScanPlan(id: id, look: look, text: nil, spacing: .keep, request: nil)) }
            case .styled(let id, let text, let style, let scope):
                // The line's own text goes (as Delete), a scan's old words are covered, and the text is drawn in the style.
                guard let l = session.line(id) else { throw ConversionError.unsupported(tr("\(id) doesn’t exist.")) }
                let shown = String(text.reversed().drop(while: { $0 == " " }).reversed())
                if PDFTransplant.isEmoji(shown) { throw ConversionError.unsupported(tr("Emoji can’t be added as PDF text.")) }
                plans.append(try plan(id, newText: "", spacing: .keep, scope: scope, delete: true))
                let scan = session.scanLook(id)
                let look = PDFScanLook(cover: scan?.cover ?? .null, paper: scan?.paper ?? [], ink: scan?.ink ?? [], style: style,
                                       origin: scan?.origin ?? l.origin, inkWidth: scan?.inkWidth ?? Double(l.bounds.width))
                    .moved(offsets[id] ?? .zero)
                if shown.trimmingCharacters(in: .whitespaces).isEmpty {
                    if scan != nil { scans.append(ScanPlan(id: id, look: look, text: nil, spacing: .flow, request: nil)) }
                } else {
                    requests.append(PDFTransplant.Request(text: shown, font: CTFontCreateWithName(style.fontName as CFString, 100, nil)))
                    var sp = ScanPlan(id: id, look: look, text: shown, spacing: .flow, request: requests.count - 1)
                    if scan == nil { sp.direction = l.direction; sp.line = l }
                    scans.append(sp)
                }
            case .mark(let id, let page, let kind):
                marks.append((id, page, kind))
            case .add(let id, let page, let origin, let text, let style):
                let ct = CTFontCreateWithName(style.fontName as CFString, 100, nil)
                requests.append(PDFTransplant.Request(text: text.replacingOccurrences(of: "\n", with: " "), font: ct))
                adds.append(AddPlan(id: id, page: page, origin: origin, text: text, style: style, request: requests.count - 1))
            }
        }
        // Encode the new text: the run's own font first, the rest from a font on this Mac.
        for i in plans.indices where !plans[i].middle.isEmpty {
            plans[i].pieces = try pieces(for: &plans[i])
        }
        if !requests.isEmpty { transplant = try PDFTransplant.draw(requests) }
        for i in plans.indices where !plans[i].pieces.isEmpty { try resolveTransplants(&plans[i]) }
        for p in plans { try emit(p) }
        for sp in scans { if let t = sp.text { expected[sp.id] = t } }
        var addedStreams: [Int: Int] = [:]
        var addIDs: [Int: [UUID]] = [:]
        var scanLines: [Int: [PDFLineID]] = [:]
        var scanCovers: [Int: [CGRect]] = [:]
        for page in Set(adds.map(\.page) + scans.map(\.id.page) + marks.map(\.page) + lifted.map(\.id.page)).sorted() {
            let list = adds.filter { $0.page == page }
            let pageScans = scans.filter { $0.id.page == page }
            let pageMarks = marks.filter { $0.page == page }.map(\.kind)
            let pageLifted = lifted.filter { $0.id.page == page }
            addedStreams[page] = try emitAdds(list, scans: pageScans, lifted: pageLifted.map(\.drawing), marks: pageMarks, page: page)
            addIDs[page] = list.map(\.id)
            scanLines[page] = pageScans.filter { $0.text != nil }.map(\.id) + pageLifted.map(\.id)
            scanCovers[page] = pageScans.map(\.look.cover).filter { !$0.isNull } + pageMarks.map { $0.bounds.insetBy(dx: -1, dy: -1) }
        }
        let renames = try writeTargets()
        for (pi, d) in pendingPages { update.put(session.pages[pi].number, .dict(d), generation: session.pages[pi].generation) }
        for (n, d) in pendingDicts { update.put(n, .dict(d)) }
        let data = update.data()
        var written = update.writtenNumbers
        if let x = update.xrefStreamNumber { written.insert(x) }
        var spliceMap: [Target: [(range: Range<Int>, length: Int)]] = [:]
        for (t, list) in groupedSplices() { spliceMap[t] = list.map { ($0.range, $0.bytes.count) } }
        return PDFEditBuild(data: data, written: written, editedPages: editedPages, splices: spliceMap, renames: renames,
                            lineSubstitutions: lineSubs, addSubstitutions: addSubs, substitutedFonts: substitutedFonts,
                            fitScales: fitScales, expectedText: expected, addedStreams: addedStreams, addIDsByPage: addIDs,
                            scanLinesByPage: scanLines, scanCovers: scanCovers)
    }

    /// Common prefix and suffix in glyph units; the middle replaces the units between.
    private func plan(_ id: PDFLineID, newText: String, spacing: PDFSpacing, scope: PDFEditScope, delete: Bool) throws -> LinePlan {
        guard let line = session.line(id) else { throw ConversionError.unsupported(tr("\(id) doesn’t exist.")) }
        if case .readOnly(let why) = session.availability(id) { throw ConversionError.unsupported(why) }
        let content = session.content(page: id.page)
        let units = line.units
        let new = Array(newText.precomposedStringWithCanonicalMapping)
        var ua = 0, ub = units.count
        if !delete {
            var pc = 0
            while ua < units.count {
                let t = Array(units[ua].text.precomposedStringWithCanonicalMapping)
                guard !t.isEmpty, pc + t.count <= new.count, Array(new[pc..<(pc + t.count)]) == t else { break }
                pc += t.count; ua += 1
            }
            var sc = 0
            while ub > ua {
                let t = Array(units[ub - 1].text.precomposedStringWithCanonicalMapping)
                guard !t.isEmpty, sc + t.count <= new.count - pc, Array(new[(new.count - sc - t.count)..<(new.count - sc)]) == t else { break }
                sc += t.count; ub -= 1
            }
            var middle = String(new[pc..<(new.count - sc)])
            // An insertion that lands just after a gap shown as a space, and ends in one, is the same text before the gap:
            // there it goes on from the word it was typed after.
            if ua == ub, ua > 1, units[ua - 1].run == nil, middle.count > 1, middle.last == " ", units[ua - 1].text == " " {
                middle = " " + middle.dropLast()
                ua -= 1
                ub -= 1
            }
            var cuts: [Cut] = []
            var host: Int?
            var closed = Set<Int>()
            for k in ua..<ub {
                let u = units[k]
                if let r = u.run, let g = u.glyph {
                    if let i = cuts.indices.last, cuts[i].run == r { cuts[i].g1 = g + 1 } else { cuts.append(Cut(run: r, g0: g, g1: g + 1)) }
                    if host == nil { host = r }
                    continue
                }
                // A gap shown as a space: between two runs, or a kerning gap inside one.
                guard k > 0, k + 1 < units.count, let a = units[k - 1].run, let b = units[k + 1].run, let gb = units[k + 1].glyph else { continue }
                if a != b { closed.insert(b); continue }           // (a wide gap stays: see layout)
                // So does wide kerning: it sets the parts of a row apart.
                let run = content.runs[b], prior = run.glyphs[gb - 1]
                if (run.glyphs[gb].x0 - prior.x0 - prior.advance) * hypot(run.trm.a, run.trm.b) > content.wideGap(line) { continue }
                let before = k > ua, after = k + 1 < ub
                if before && after { continue }              // inside the cut: goes with it
                if before, let i = cuts.indices.last, cuts[i].run == a { cuts[i].dropAfter = true }
                else {
                    cuts.append(Cut(run: b, g0: gb, g1: gb, dropBefore: true))
                    if host == nil { host = b }
                }
            }
            if host == nil {
                // An insertion: after the glyph before it, unless a gap separates them (then before the next glyph).
                var placed = false
                // Typed at the start of a word that is placed on its own, after a space: it belongs to that word.
                if ua > 0, ua < units.count, let a = units[ua - 1].run, let b = units[ua].run, let g = units[ua].glyph,
                   a != b || (g > 0 && content.runs[b].glyphs[g].element != content.runs[b].glyphs[g - 1].element),
                   units[ua - 1].text.allSatisfy(\.isWhitespace), !units[ua].text.allSatisfy(\.isWhitespace),
                   middle.first.map({ !$0.isWhitespace }) == true {
                    cuts = [Cut(run: b, g0: g, g1: g)]; host = b; placed = true
                }
                if !placed, ua > 0, let r = units[ua - 1].run, let g = units[ua - 1].glyph { cuts = [Cut(run: r, g0: g + 1, g1: g + 1, afterPrevious: true)]; host = r; placed = true }
                if !placed {
                    for u in units[ua...] {
                        if let r = u.run, let g = u.glyph { cuts = [Cut(run: r, g0: g, g1: g)]; host = r; placed = true; break }
                    }
                }
                if !placed {
                    for u in units[..<ua].reversed() {
                        if let r = u.run, let g = u.glyph { cuts = [Cut(run: r, g0: g + 1, g1: g + 1, afterPrevious: true)]; host = r; placed = true; break }
                    }
                }
                guard placed else { throw ConversionError.unsupported(tr("\(id) can’t be edited.")) }
            }
            // A cut that starts in the middle of a later run with nothing removed before it: still fine.
            return LinePlan(id: id, content: content, line: line, spacing: spacing, scope: scope, delete: false, cuts: cuts, host: host,
                            middle: middle, newText: newText, closedGaps: closed,
                            changesStart: ua == 0 && units[ub...].contains { !$0.text.allSatisfy(\.isWhitespace) })
        }
        var cuts: [Cut] = []
        for r in line.runs where !content.runs[r].glyphs.isEmpty { cuts.append(Cut(run: r, g0: 0, g1: content.runs[r].glyphs.count)) }
        return LinePlan(id: id, content: content, line: line, spacing: .keep, scope: scope, delete: true, cuts: cuts, host: nil,
                        middle: "", newText: "")
    }

    private func pieces(for p: inout LinePlan) throws -> [Piece] {
        guard let host = p.host else { return [] }
        let run = p.content.runs[host]
        guard let font = p.content.font(of: run) else { throw ConversionError.unsupported(tr("This text’s font is missing from the PDF.")) }
        var encoded = font.encode(p.middle)
        if encoded.contains(where: { $0.bytes == nil }) {
            session.ensureEvidence()
            encoded = font.encode(p.middle)
        }
        var out: [Piece] = []
        for e in encoded {
            if let b = e.bytes {
                let w = e.codes.reduce(0.0) { $0 + font.advance(of: $1) }
                out.append(Piece(text: e.text, own: b, transplant: nil, width: w, codes: e.codes))
                continue
            }
            if run.renderMode >= 4 {
                throw ConversionError.unsupported(tr("“\(e.text)” isn’t in this text’s font, and clipping text can only use characters its font already has."))
            }
            if run.fontFromGState { throw ConversionError.unsupported(tr("“\(e.text)” isn’t in this text’s font, and this text’s font can’t be switched.")) }
            if PDFTransplant.isEmoji(e.text) { throw ConversionError.unsupported(tr("Emoji can’t be added as PDF text.")) }
            let match = PDFFontMatch.installedFont(for: font)
            requests.append(PDFTransplant.Request(text: e.text, font: match.font))
            out.append(Piece(text: e.text, own: nil, transplant: requests.count - 1, width: 0, codes: []))
            let name = PDFFontMatch.displayName(match.font)
            substitutedFonts.insert(name)
            let count = e.text.count
            var subs = lineSubs[p.id] ?? []
            if let k = subs.firstIndex(where: { $0.fontName == name }) { subs[k].characters += count }
            else { subs.append(PDFFontSubstitution(characters: count, fontName: name, exact: match.exact, approximate: font.kind == .type3)) }
            lineSubs[p.id] = subs
        }
        return out
    }

    /// Fills in widths of transplanted pieces (they become one piece per scratch font).
    private func resolveTransplants(_ p: inout LinePlan) throws {
        guard let t = transplant else { return }
        var out: [Piece] = []
        for piece in p.pieces {
            guard let r = piece.transplant else { out.append(piece); continue }
            for seg in t.segments[r] {
                out.append(Piece(text: seg.text, own: nil, transplant: seg.scratchFont, width: seg.width, codes: [], foreignBytes: seg.bytes))
            }
        }
        p.pieces = out
    }

    // MARK: Emitting a line

    private func target(for content: PDFPageContent, stream si: Int, scope: PDFEditScope) -> Target {
        let s = content.streams[si]
        let page = content.page.index
        if let form = s.form {
            let users = session.formPages()[s.objectNumber]?.count ?? 1
            if scope == .thisPage && users > 1 && form.depth == 1 { return .pageCopy(object: s.objectNumber, page: page) }
            return .object(s.objectNumber)
        }
        return (contentRefCount[s.objectNumber] ?? 1) > 1 ? .pageCopy(object: s.objectNumber, page: page) : .object(s.objectNumber)
    }

    private func emit(_ p: LinePlan) throws {
        let c = p.content
        let t = target(for: c, stream: p.line.stream, scope: p.scope)
        markEdited(t, page: c.page.index, form: c.streams[p.line.stream].isForm)
        own(p, t)
        if !p.delete { expected[p.id] = p.newText }
        let cuts = p.cutsByRun, runs = Set(p.line.runs)
        var changes: [Int: RunChange] = [:]
        for r in p.line.runs { changes[r] = change(c.runs[r], in: c, cut: cuts[r], pieces: r == p.host ? p.pieces : []) }
        let growth = keepGrowth(p, changes)
        let placed = p.delete ? [:] : layout(p, changes)
        let lift = !p.delete && leavesClip(p, changes, placed)
        var drawing: [UInt8] = []
        /// The run whose start the operator before it already moves (they follow one another with no positioning
        /// between), and by how much.
        var arriving: (run: Int, x: Double)?
        for r in p.line.runs {
            let run = c.runs[r]
            let cut = cuts[r]
            let at = placed[r] ?? Placing()
            let change = changes[r] ?? RunChange()
            let pieces = r == p.host ? p.pieces : []
            let keeps = p.spacing == .keep && !(r == p.host && growth > 0)
            if lift {
                drawing += try lifted(run, in: c, cut: cut, pieces: pieces, keeps: keeps, at: at, target: t)
                let spacer = Cut(run: r, g0: 0, g1: run.glyphs.count)
                let bytes = try rewrite(run, in: c, cut: spacer, pieces: [], spacing: .keep, target: t)
                add(Splice(target: t, range: run.opRange, bytes: PDFEditBuilder.separated(bytes, at: run.opRange, in: c.streams[run.stream].data), order: order))
                order += 1
                continue
            }
            let lead = at.x - (arriving?.run == r ? arriving!.x : 0)
            let after = at.x + at.innerSum + at.scale * (run.endX + (keeps ? 0 : change.delta)) - run.endX
            var trail = 0.0
            arriving = nil
            if !p.delete, let next = chainedText(after: r, in: c) {
                // Text that follows on without a position of its own starts where it should: along with its line; what reads
                // on from it (a superscript, which is a line of its own here) as far as the text before it grew; anything
                // set apart where it was.
                let want = runs.contains(next) ? (placed[next]?.x ?? 0) : readsOn(r, in: c, line: p.line) ? after - textSpace(p.offset, run).x : 0
                trail = want - after
                arriving = (next, want)
            }
            let unit = max(1e-9, hypot(run.trm.a, run.trm.b))
            func moves(_ v: Double) -> Bool { abs(v) * unit > 0.003 }
            guard cut != nil || moves(lead) || moves(trail) || moves(at.rise) || at.scale != 1 || !at.inner.isEmpty else { continue }
            let bytes = try rewrite(run, in: c, cut: cut, pieces: pieces, spacing: keeps ? .keep : .flow, target: t,
                                    lead: moves(lead) ? lead : 0, trail: moves(trail) ? trail : 0, rise: moves(at.rise) ? at.rise : 0, scale: at.scale, inner: at.inner)
            add(Splice(target: t, range: run.opRange, bytes: PDFEditBuilder.separated(bytes, at: run.opRange, in: c.streams[run.stream].data),
                       order: order)); order += 1
        }
        if lift { lifted.append((p.id, drawing)) }
        // ActualText around the run: rewrite it with the same change. Text drawn elsewhere goes from every span it was in.
        if lift {
            var spans: [(at: PDFTextRun.ActualText, text: String)] = []
            for r in p.line.runs {
                guard let at = c.runs[r].actualText else { continue }
                if let i = spans.firstIndex(where: { $0.at.range == at.range && $0.at.stream == at.stream }) { spans[i].text += c.runs[r].text }
                else { spans.append((at, c.runs[r].text)) }
            }
            for span in spans {
                let old = PDFEditBuilder.decodeTextString(span.at.bytes), own = span.text.trimmingCharacters(in: .whitespaces)
                // It stands for more than this line: only the line's own part goes.
                let new = old.trimmingCharacters(in: .whitespaces) == own ? ""
                    : !own.isEmpty && old.components(separatedBy: own).count == 2 ? old.replacingOccurrences(of: own, with: "") : old
                if new == old { continue }
                add(Splice(target: t, range: span.at.range, bytes: PDFEditBuilder.encodeTextString(new).serialized(), order: order)); order += 1
            }
        } else if let host = p.host ?? p.cuts.first?.run, let at = c.runs[host].actualText {
            let oldText = PDFEditBuilder.decodeTextString(at.bytes)
            let old = p.line.text
            var newAT = p.newText
            if oldText.trimmingCharacters(in: .whitespaces) != old.trimmingCharacters(in: .whitespaces) {
                let cutText = p.cuts.map { cut in c.runs[cut.run].glyphs[cut.g0..<cut.g1].map(\.text).joined() }.joined()
                if !cutText.isEmpty, oldText.components(separatedBy: cutText).count == 2 {
                    newAT = oldText.replacingOccurrences(of: cutText, with: p.middle)
                }
            }
            let enc = PDFEditBuilder.encodeTextString(newAT)
            add(Splice(target: t, range: at.range, bytes: enc.serialized(), order: order)); order += 1
        }
    }

    // MARK: Laying a line out

    /// Keep Position with nothing before the new text: what comes after stays, so longer text grows the other way.
    /// By how much: all the change adds, over the runs it touches.
    private func keepGrowth(_ p: LinePlan, _ changes: [Int: RunChange]) -> Double {
        guard p.spacing == .keep, p.changesStart, !p.delete, p.host == p.line.runs.first, runsForward(p) else { return 0 }
        return max(0, p.cuts.reduce(0) { $0 + (changes[$1.run]?.delta ?? 0) * hypot(p.content.runs[$1.run].trm.a, p.content.runs[$1.run].trm.b) })
    }

    /// The line's runs draw their characters along its direction (not mirrored by a negative size or scale).
    private func runsForward(_ p: LinePlan) -> Bool {
        p.line.runs.allSatisfy { r in
            let run = p.content.runs[r]
            return hypot(run.trm.a, run.trm.b) > 1e-9 && run.fontSize * run.hScale > 0
        }
    }

    /// The run after `r` when it starts where `r` ends, with no positioning operator between them.
    private func chained(after r: Int, in c: PDFPageContent) -> Int? {
        guard r + 1 < c.runs.count else { return nil }
        let a = c.runs[r], b = c.runs[r + 1]
        // A text object can go on in the page's next content stream.
        let together = a.stream == b.stream || (!c.streams[a.stream].isForm && !c.streams[b.stream].isForm)
        return b.followsOn && together && a.textObject == b.textObject ? r + 1 : nil
    }

    /// The same, past operators that show nothing.
    private func chainedText(after r: Int, in c: PDFPageContent) -> Int? {
        var k = r
        while let n = chained(after: k, in: c) {
            if !c.runs[n].glyphs.isEmpty { return n }
            k = n
        }
        return nil
    }

    /// What follows run `r` with no position of its own is read on from it: beside its end, about on its baseline.
    private func readsOn(_ r: Int, in c: PDFPageContent, line: PDFTextLine) -> Bool {
        let a = c.runs[r]
        if let n = chainedText(after: r, in: c) {
            let b = c.runs[n]
            guard let first = b.glyphs.first, a.trm.a * b.trm.a + a.trm.b * b.trm.b > 0.999 * hypot(a.trm.a, a.trm.b) * hypot(b.trm.a, b.trm.b) else { return false }
            let d = line.direction, size = max(0.1, line.pointSize)
            func at(_ run: PDFTextRun, _ x: Double) -> (s: Double, t: Double) {
                let p = CGPoint(x: x, y: run.rise).applying(run.trm)
                return (p.x * d.dx + p.y * d.dy, -p.x * d.dy + p.y * d.dx)
            }
            let end = at(a, a.glyphs.last { Self.visible($0) }.map { $0.x0 + $0.width } ?? a.glyphs.first?.x0 ?? 0), start = at(b, first.x0)
            let gap = start.s - end.s
            guard gap < c.wideGap(line), gap > -0.6 * size, abs(start.t - end.t) < 0.9 * size else { return false }
            return !(gap > 0.1 * size && c.rules.crosses(direction: d, baseline: end.t, size: size, from: end.s, to: start.s))
        }
        return false
    }

    /// A page-space vector in a run's text space.
    private func textSpace(_ v: CGVector, _ run: PDFTextRun) -> (x: Double, y: Double) {
        let m = run.trm
        let det = m.a * m.d - m.b * m.c
        guard abs(det) > 1e-12, v != .zero else { return (0, 0) }
        return (Double((v.dx * m.d - v.dy * m.c) / det), Double((v.dy * m.a - v.dx * m.b) / det))
    }

    private static func visible(_ g: PDFGlyph) -> Bool { !g.isSpace && !g.text.allSatisfy(\.isWhitespace) }

    /// Where a cut begins: after the glyph before it, or at its first glyph.
    private func cutStart(_ run: PDFTextRun, _ cut: Cut) -> Double {
        let g = run.glyphs
        if cut.afterPrevious, cut.g0 > 0, cut.g0 <= g.count { return g[cut.g0 - 1].x0 + g[cut.g0 - 1].advance }
        return cut.g0 < g.count ? g[cut.g0].x0 : g.last.map { $0.x0 + $0.advance } ?? run.endX
    }

    /// The widths of a run with its cut and the new pieces; only glyphs of `part` count for what is visible.
    private func change(_ run: PDFTextRun, in c: PDFPageContent, cut: Cut?, pieces: [Piece], part: Range<Int>? = nil) -> RunChange {
        let glyphs = run.glyphs
        let part = part ?? 0..<glyphs.count
        func end(_ k: Int) -> Double { glyphs[k].x0 + glyphs[k].width }
        func lastVisible(_ range: Range<Int>) -> Int? { range.clamped(to: glyphs.indices).last { Self.visible(glyphs[$0]) } }
        guard let cut else { return RunChange(visibleEnd: lastVisible(part).map(end)) }
        let gaps = kerning(run, beside: cut)
        let start = cutStart(run, cut) - gaps.before
        let stop = cut.g1 > cut.g0 ? glyphs[cut.g1 - 1].x0 + glyphs[cut.g1 - 1].advance : start + gaps.before
        var out = RunChange(oldAdvance: stop + gaps.after - start)
        if part.lowerBound < cut.g0, let k = lastVisible(part.lowerBound..<cut.g0) { out.visibleEnd = end(k) }
        let font = c.font(of: run)
        var x = start
        for piece in pieces {
            if piece.own != nil, let font {
                for code in piece.codes {
                    let isSpace = !font.isComposite && code == 32
                    let w = font.advance(of: code) * run.fontSize
                    if !isSpace, !font.text(of: code).allSatisfy(\.isWhitespace) { out.visibleEnd = x + w * run.hScale }
                    x += (w + run.charSpacing + (isSpace ? run.wordSpacing : 0)) * run.hScale
                }
            } else {
                let count = piece.text.count, blank = piece.text.reversed().prefix(while: \.isWhitespace).count
                // Word spacing applies to a one-byte code 32, whatever font it is in.
                let simple = piece.transplant.flatMap { transplant?.fonts.font(key: "#\($0)") }.map { !$0.isComposite } ?? false
                let codes = simple ? piece.foreignBytes.count : count
                let spaces = simple ? piece.foreignBytes.filter { $0 == 32 }.count : 0
                let w = (piece.width * run.fontSize * transplantScale(font) + run.charSpacing * Double(codes) + run.wordSpacing * Double(spaces)) * run.hScale
                if count > blank { out.visibleEnd = x + w * Double(count - blank) / Double(count) - (blank == 0 ? run.charSpacing * run.hScale : 0) }
                x += w
            }
        }
        out.newAdvance = x - start
        if cut.g1 < part.upperBound, let k = lastVisible(max(cut.g1, part.lowerBound)..<part.upperBound) { out.visibleEnd = end(k) + out.delta }
        return out
    }

    /// The kerning gaps a cut takes with it, in text space.
    private func kerning(_ run: PDFTextRun, beside cut: Cut) -> (before: Double, after: Double) {
        let unit = run.fontSize * run.hScale
        func gap(_ k: Int, _ step: Int) -> Double {
            var v = 0.0, i = k
            while i >= 0, i < run.elements.count, let d = run.elements[i].value.double { v += -d / 1000 * unit; i += step }
            return v
        }
        var out = (before: 0.0, after: 0.0)
        if cut.dropBefore, cut.g0 < run.glyphs.count, run.glyphs[cut.g0].index == 0 { out.before = gap(run.glyphs[cut.g0].element - 1, -1) }
        if cut.dropAfter, cut.g1 > 0, cut.g1 < run.glyphs.count, run.glyphs[cut.g1].index == 0 { out.after = gap(run.glyphs[cut.g1].element - 1, -1) }
        return out
    }

    /// Where each run of the line goes: the rest of the line moves along with a change (a wide gap takes it up
    /// first), the line stays set to the left, centred or to the right inside its cell, Fit Width squeezes it, and then
    /// the whole line moves by the offset.
    private func layout(_ p: LinePlan, _ changes: [Int: RunChange]) -> [Int: Placing] {
        let c = p.content, line = p.line
        let dir = line.direction
        func along(_ run: PDFTextRun, _ x: Double) -> Double {
            let q = CGPoint(x: x, y: run.rise).applying(run.trm)
            return q.x * dir.dx + q.y * dir.dy
        }
        struct Item {
            let run: PDFTextRun
            /// The run's glyphs it stands for (all of them, unless wide kerning sets parts of the run apart).
            let glyphs: Range<Int>
            let unit: Double
            let pen: Double
            let start: Double
            /// The end of its visible text and of its last advance, before and after the change.
            let end: Double
            let advance: Double
            let newEnd: Double
            let delta: Double
            var shift = 0.0
            var scale = 1.0
        }
        let size = max(0.1, line.pointSize)
        let wide = c.wideGap(line)
        let cuts = p.cutsByRun
        var items: [Item] = []
        for r in line.runs {
            let run = c.runs[r]
            let g = run.glyphs
            guard !g.isEmpty else { continue }
            let unit = hypot(run.trm.a, run.trm.b)
            let cut = cuts[r]
            let pieces = r == p.host ? p.pieces : []
            // Where the run's parts start (Fit Width squeezes a run whole).
            var starts = [0]
            if p.spacing == .flow, unit > 1e-9 {
                var across = false
                for k in g.indices.dropFirst() where g[k].element != g[k - 1].element && (g[k].x0 - g[k - 1].x0 - g[k - 1].advance) * unit > wide {
                    if let cut, (cut.dropBefore && k == cut.g0) || (cut.dropAfter && k == cut.g1) { continue }
                    if let cut, k > cut.g0 && k < cut.g1 { across = true; continue }
                    starts.append(k)
                }
                // A cut that takes a wide gap with it: what's left of the part after the gap stays where it is.
                if across, let cut, cut.g1 < g.count, !starts.contains(cut.g1) { starts.append(cut.g1); starts.sort() }
            }
            for (i, first) in starts.enumerated() {
                let part = first..<(i + 1 < starts.count ? starts[i + 1] : g.count)
                // The part the cut begins in (an insertion between two parts belongs to the one before, when it follows it).
                let at = cut.map { $0.afterPrevious ? $0.g0 - 1 : min($0.g0, g.count - 1) }
                let mine = at.map(part.contains) ?? false
                let ch = change(run, in: c, cut: mine ? cut : nil, pieces: mine ? pieces : [], part: part)
                let start = along(run, g[first].x0)
                let end = part.last { Self.visible(g[$0]) }.map { along(run, g[$0].x0 + g[$0].width) } ?? start
                items.append(Item(run: run, glyphs: part, unit: unit, pen: along(run, i == 0 ? 0 : g[first].x0), start: start, end: end,
                                  advance: along(run, g[part.upperBound - 1].x0 + g[part.upperBound - 1].advance),
                                  newEnd: ch.visibleEnd.map { along(run, $0) } ?? start, delta: mine ? ch.delta * unit : 0))
            }
        }
        /// The gap before an item, shown as a space, was removed. A wide one stays: it sets parts of the line apart.
        func opensGap(_ i: Int) -> Bool {
            items[i].glyphs.lowerBound == 0 && p.closedGaps.contains(items[i].run.index) && i > 0 && items[i].start - items[..<i].map(\.end).max()! <= wide
        }
        let changed = items.indices.filter { items[$0].delta != 0 || opensGap($0) }
        let regular = runsForward(p)
        if p.spacing == .keep {
            let growth = keepGrowth(p, changes)
            if growth > 0 { items[0].shift = -growth }
        } else if regular, !changed.isEmpty {
            /// The gap before each run, and the parts of the line wide gaps (or the dots that lead to a page number)
            /// divide it into.
            var gaps = [0.0], part = [0]
            // Runs of spaces before the first word are its indent. Further on, spaces count where the text just goes on;
            // where it's placed, the gap is from the last word.
            let word = items.firstIndex { $0.end > $0.start } ?? 0
            func edge(_ i: Int) -> Double { i < word ? max(items[i].end, items[i].advance) : items[i].end }
            var reach = edge(0)
            func follows(_ i: Int) -> Bool { items[i].glyphs.lowerBound > 0 || items[i].run.followsOn }
            func leads(_ i: Int) -> Bool { !items[i].run.followsOn && PDFPageContent.isLeader(items[i].run.text) }
            for i in items.indices.dropFirst() {
                gaps.append(items[i].start - (follows(i) ? max(reach, items[i - 1].advance) : reach))
                let apart = gaps[i] > wide || (items[i].glyphs.lowerBound == 0 && (leads(i) || leads(i - 1)))
                part.append(part[i - 1] + (apart ? 1 : 0))
                reach = max(reach, edge(i))
            }
            let touched = Set(changed.map { part[$0] })
            /// How far the ink of the parts before reaches, once something changed.
            var ink = -Double.infinity
            for k in 0...(part.last ?? 0) {
                let mine = items.indices.filter { part[$0] == k }
                guard let i0 = mine.first, let i1 = mine.last else { continue }
                let s0 = items[i0].start, s1 = mine.map { items[$0].end }.max()!
                // A part after a wide gap stays where it is, unless what's before it runs into it. The dots that lead to a
                // page number stay whatever the title does.
                let pushed = ink > -.infinity && i0 > 0 ? max(0, ink + min(max(0, gaps[i0]), 0.3 * size) - s0) : 0
                guard touched.contains(k) else {
                    if leads(i0) { continue }
                    for i in mine { items[i].shift = pushed }
                    if ink > -.infinity { ink = max(ink, s1 + pushed) }
                    continue
                }
                // The changed part, its left edge kept for now.
                for (a, b) in zip(mine, mine.dropFirst()) {
                    items[b].shift = items[a].shift + items[a].delta
                    if opensGap(b) { items[b].shift -= max(0, items[b].start - items[a].advance) }
                }
                var width = mine.map { items[$0].newEnd + items[$0].shift }.max()! - s0
                guard width > 0.0001 else { ink = max(ink, i0 > 0 ? items[..<i0].map { $0.end + $0.shift }.max()! : -.infinity); continue }
                if p.spacing == .fit, s1 - s0 > 0.0001, abs(width - (s1 - s0)) > 0.0001 {
                    let scale = min(1.3, max(0.7, (s1 - s0) / width))
                    for i in mine {
                        items[i].shift = (items[i].pen + items[i].shift - s0) * scale + s0 - items[i].pen
                        items[i].scale = scale
                    }
                    width *= scale
                    fitScales[p.id] = scale
                }
                let before = i0 > 0 ? items[..<i0].map { $0.end + $0.shift }.max() : nil
                let after = i1 + 1 < items.count ? items[i1 + 1].start : nil
                let place: PDFLinePlacement
                if before == nil && after == nil { place = c.placement(of: line) }
                else {
                    place = c.placement(of: line, from: s0, to: s1, text: mine.map { i in items[i].run.glyphs[items[i].glyphs].map(\.text).joined() }.joined(), before: before, after: after)
                }
                let slide = max(place.start(forWidth: width) - s0, pushed)
                let from = pushed > 0 ? slide : place.start(forWidth: width) - s0
                for i in mine { items[i].shift += from }
                ink = max(ink, s0 + from + width)
            }
        }
        var out: [Int: Placing] = [:]
        var last: Item?
        for i in items {
            if let before = last, before.run.index == i.run.index {
                // A later part of the same run: how much further it goes than the part before it and its growth.
                let by = i.shift - before.shift - before.delta
                let x = textSpace(CGVector(dx: dir.dx * by, dy: dir.dy * by), i.run).x
                if abs(x) * i.unit > 0.003 { out[i.run.index, default: Placing()].inner.append((i.glyphs.lowerBound, x)) }
            } else {
                let v = textSpace(CGVector(dx: dir.dx * i.shift + p.offset.dx, dy: dir.dy * i.shift + p.offset.dy), i.run)
                if v.x != 0 || v.y != 0 || i.scale != 1 { out[i.run.index] = Placing(x: v.x, rise: v.y, scale: i.scale) }
            }
            last = i
        }
        // Mirrored text isn't laid out again: what follows on from a change moves along with it, as it would.
        if !regular, p.spacing == .flow {
            for (r, next) in zip(line.runs, line.runs.dropFirst()) where chainedText(after: r, in: c) == next {
                let x = (out[r]?.x ?? 0) + (changes[r]?.delta ?? 0)
                if x != 0 || out[next] != nil { out[next, default: Placing()].x = x }
            }
        }
        return out
    }

    /// The new text leaves the box the line is clipped to, further than it already did: there it wouldn't show.
    private func leavesClip(_ p: LinePlan, _ changes: [Int: RunChange], _ placed: [Int: Placing]) -> Bool {
        let c = p.content
        guard p.line.runs.contains(where: { c.runs[$0].clip != nil }), c.canRedraw(p.line) else { return false }
        // Text that was cut off at its box to begin with stays cut off there when it's edited. Moved, what showed must show.
        let cutOff = p.line.runs.contains { PDFEditAnalysis.hiddenGlyphs(c.runs[$0]).contains(true) }
        if cutOff && p.offset == .zero { return false }
        var leaves = false
        for r in p.line.runs {
            let run = c.runs[r]
            guard let clip = run.clip, let first = run.glyphs.first else { continue }
            let at = placed[r] ?? Placing()
            func box(_ x0: Double, _ x1: Double, _ rise: Double) -> CGRect { PDFEditAnalysis.inkBox(run, x0, x1, rise: rise) }
            if cutOff {
                // Any letter that showed and wouldn't.
                let was = PDFEditAnalysis.hiddenGlyphs(run)
                for (k, g) in run.glyphs.enumerated() where Self.visible(g) && !was[k] {
                    if PDFEditAnalysis.isHidden(box(g.x0 + at.x, g.x0 + g.width + at.x, run.rise + at.rise), by: clip) { leaves = true }
                }
                continue
            }
            guard let newEnd = changes[r]?.visibleEnd else { continue }
            let oldEnd = run.glyphs.last(where: Self.visible).map { $0.x0 + $0.width } ?? first.x0
            let a = box(first.x0, oldEnd, run.rise), b = box(first.x0 + at.x, first.x0 + at.x + at.innerSum + (newEnd - first.x0) * at.scale, run.rise + at.rise)
            func out(_ r: CGRect) -> [CGFloat] { [clip.minX - r.minX, r.maxX - clip.maxX, clip.minY - r.minY, r.maxY - clip.maxY] }
            for (was, now) in zip(out(a), out(b)) where now > 0.5 && now > max(0, was) + 0.25 { leaves = true }
        }
        return leaves
    }

    /// One run drawn on its own in page space, for the stream at the end of the page (inside BT … ET).
    private func lifted(_ run: PDFTextRun, in c: PDFPageContent, cut: Cut?, pieces: [Piece], keeps: Bool, at: Placing, target: Target) throws -> [UInt8] {
        func f(_ d: Double) -> String { PDFNumber.format(d) }
        /// With digits enough for a font set at 250,000 points in a tiny coordinate system.
        func exact(_ d: CGFloat) -> String {
            guard d.isFinite else { return "0" }
            var t = String(format: "%.12f", Double(d))
            while t.hasSuffix("0") { t.removeLast() }
            if t.hasSuffix(".") { t.removeLast() }
            return t == "-0" ? "0" : t
        }
        let m = CGAffineTransform(translationX: at.x, y: at.rise).concatenating(run.trm)
        let color = run.fill.map(f).joined(separator: " ") + (run.fill.count == 1 ? " g" : run.fill.count == 3 ? " rg" : " k")
        var out = run.states.map { String(decoding: PDFWriterBytes.name($0), as: UTF8.self) + " gs " }.joined()
        out += "\(f(run.charSpacing)) Tc \(f(run.wordSpacing)) Tw \(f(run.hScale * 100)) Tz \(f(run.rise)) Ts 0 Tr \(color) "
        out += String(decoding: PDFWriterBytes.name(run.fontName), as: UTF8.self) + " \(run.fontSizeText) Tf "
        out += "\(exact(m.a)) \(exact(m.b)) \(exact(m.c)) \(exact(m.d)) \(f(m.tx)) \(f(m.ty)) Tm "
        let bytes = try rewrite(run, in: c, cut: cut, pieces: pieces, spacing: keeps ? .keep : .flow, target: target, scale: at.scale, inner: at.inner, positioned: false)
        return Array(out.utf8) + bytes + [32]
    }

    /// A form edited for all pages changes every page that draws it.
    private func markEdited(_ t: Target, page: Int, form: Bool) {
        editedPages.insert(page)
        if form, case .object(let n) = t, let users = session.formPages()[n] { editedPages.formUnion(users) }
    }

    private func add(_ s: Splice) {
        var s = s
        s.plan = currentPlan
        splices.append(s)
    }

    /// A line of a form that is drawn more than once (on several pages, or twice on one) is planned once per drawing, and
    /// each may lay it out differently: the last one stands, whole.
    private func own(_ p: LinePlan, _ t: Target) {
        currentPlan += 1
        let starts = p.line.runs.map { p.content.runs[$0].opRange.lowerBound }
        let before = Set(starts.compactMap { owners[t]?[$0] })
        if !before.isEmpty { splices.removeAll { $0.target == t && before.contains($0.plan) } }
        for x in starts { owners[t, default: [:]][x] = currentPlan }
    }

    /// Adds a space where the new bytes would otherwise run into the token before or after them.
    static func separated(_ bytes: [UInt8], at r: Range<Int>, in data: [UInt8]) -> [UInt8] {
        func regular(_ c: UInt8) -> Bool { !PDFLexer.isWhite(c) && !PDFLexer.isDelimiter(c) }
        let before: UInt8? = r.lowerBound > 0 ? data[r.lowerBound - 1] : nil
        let after: UInt8? = r.upperBound < data.count ? data[r.upperBound] : nil
        guard let first = bytes.first, let last = bytes.last else {
            if let b = before, let a = after, regular(b), regular(a) { return [32] }
            return []
        }
        var out = bytes
        if let b = before, regular(b), regular(first) { out.insert(32, at: 0) }
        if let a = after, regular(a), regular(last) { out.append(32) }
        return out
    }

    /// The bytes that replace one show operator: its glyphs without the cut, with the new pieces there. `lead` and
    /// `trail` move the text position before and after it (text space), `rise` lifts it off its baseline, `scale`
    /// squeezes it. Nothing that comes after it is affected beyond `trail`. `positioned` is false where the position
    /// is already set (the line move of ' and " is left out).
    private func rewrite(_ run: PDFTextRun, in c: PDFPageContent, cut: Cut?, pieces: [Piece], spacing: PDFSpacing, target: Target,
                         lead: Double = 0, trail: Double = 0, rise: Double = 0, scale: Double = 1, inner: [(glyph: Int, x: Double)] = [],
                         positioned: Bool = true) throws -> [UInt8] {
        let data = c.streams[run.stream].data
        let glyphs = run.glyphs
        // The stream at the end of the page is put together as text, so its strings are written in hex.
        let hex = !positioned || run.elements.first { $0.value.bytes != nil }.map { data[$0.range.lowerBound] == 60 } ?? false
        enum Item { case raw([UInt8], number: Bool), codes([UInt8]), number(Double) }
        var before: [Item] = [], after: [Item] = []
        let n = glyphs.count
        let unit = run.fontSize * run.hScale * scale
        /// The TJ number that moves the text position by `x`.
        func number(_ x: Double) -> Item? { unit == 0 || x == 0 ? nil : .number(-x * 1000 / unit) }
        /// Moves before the string a part of the run starts with.
        var innerMoves: [Int: Double] = [:]
        for i in inner where i.glyph < n && glyphs[i.glyph].index == 0 { innerMoves[glyphs[i.glyph].element, default: 0] += i.x }
        func whole(_ el: (value: PDFValue, range: Range<Int>)) -> Item {
            if !positioned, let b = el.value.bytes { return .codes(b) }
            return .raw(Array(data[el.range]), number: el.value.double != nil)
        }
        if let cut {
            let g0 = cut.g0, g1 = cut.g1
            let follows = cut.afterPrevious && g0 > 0 && g0 == g1
            let startEl = follows ? glyphs[g0 - 1].element : g0 < n ? glyphs[g0].element : (glyphs.last?.element ?? 0)
            let startIdx = follows ? glyphs[g0 - 1].index + 1 : g0 < n ? glyphs[g0].index : (glyphs.last.map { $0.index + 1 } ?? 0)
            let endEl = g1 > g0 ? glyphs[g1 - 1].element : startEl
            let endIdx = g1 > g0 ? glyphs[g1 - 1].index + 1 : startIdx
            for (ei, el) in run.elements.enumerated() {
                if let x = innerMoves[ei], let m = number(x) { if ei <= startEl { before.append(m) } else if ei >= endEl { after.append(m) } }
                if ei < startEl { before.append(whole(el)); continue }
                if ei > endEl { after.append(whole(el)); continue }
                guard el.value.bytes != nil else { continue }           // kerning inside the replaced span goes
                let codes = glyphs.filter { $0.element == ei }
                if ei == startEl {
                    let head = codes.filter { $0.index < startIdx }.flatMap(\.bytes)
                    if !head.isEmpty { before.append(.codes(head)) }
                }
                if ei == endEl {
                    let tail = codes.filter { $0.index >= endIdx }.flatMap(\.bytes)
                    if endIdx > 0, g1 < n, let i = inner.first(where: { $0.glyph == g1 && glyphs[g1].element == ei }), let m = number(i.x) { after.append(m) }
                    if !tail.isEmpty { after.append(.codes(tail)) }
                }
            }
            func isNumber(_ i: Item?) -> Bool { if case .raw(_, true)? = i { return true }; return false }
            if cut.dropBefore { while isNumber(before.last) { before.removeLast() } }
            if cut.dropAfter { while isNumber(after.first) { after.removeFirst() } }
        } else {
            for (ei, el) in run.elements.enumerated() {
                if let x = innerMoves[ei], let m = number(x) { before.append(m) }
                before.append(whole(el))
            }
        }
        let font = c.font(of: run)
        var keepNumber: Item?
        if spacing == .keep && unit != 0 {
            let k = change(run, in: c, cut: cut, pieces: pieces).delta * 1000 / unit
            if abs(k) > 0.0005 { keepNumber = .number(k) }
        }

        // Groups: own-font items (one TJ or Tj) and transplanted strings.
        enum Group { case own([Item]), foreign(name: String, bytes: [UInt8]) }
        var groups: [Group] = []
        func appendOwn(_ i: Item) {
            if case .own(var items)? = groups.last { items.append(i); groups[groups.count - 1] = .own(items) } else { groups.append(.own([i])) }
        }
        if let m = number(lead) { appendOwn(m) }
        before.forEach(appendOwn)
        for piece in pieces {
            if let b = piece.own { appendOwn(.codes(b)) }
            else if let sf = piece.transplant {
                let name = try fontResourceName(scratchFont: sf, run: run, content: c, target: target)
                groups.append(.foreign(name: name, bytes: piece.foreignBytes))
            }
        }
        if let k = keepNumber { appendOwn(k) }
        after.forEach(appendOwn)
        if let m = number(trail) { appendOwn(m) }

        var out: [UInt8] = []
        func add(_ s: String) { out += Array(s.utf8) }
        if scale != 1 { add("\(PDFNumber.format(run.hScale * 100 * scale)) Tz ") }
        if rise != 0 { add("\(PDFNumber.format(run.rise + rise)) Ts ") }
        if positioned, run.op == "'" { add("T* ") }
        if positioned, run.op == "\"", run.operands.count >= 3 {
            out += Array(data[run.operands[0].range]); add(" Tw ")
            out += Array(data[run.operands[1].range]); add(" Tc T* ")
        }
        func str(_ b: [UInt8]) -> [UInt8] { PDFValue.string(b, hex: hex).serialized() }
        var switched = false
        let sizeText = run.fontSizeText
        for (gi, g) in groups.enumerated() {
            switch g {
            case .own(let items):
                if switched { out += PDFWriterBytes.name(run.fontName); add(" \(sizeText) Tf "); switched = false }
                // Neighbouring code strings become one string.
                var merged: [Item] = []
                for i in items {
                    if case .codes(let b) = i, case .codes(let a)? = merged.last { merged[merged.count - 1] = .codes(a + b) } else { merged.append(i) }
                }
                if merged.isEmpty { continue }
                let single = merged.count == 1 && run.op != "TJ"
                if single, case .codes(let b) = merged[0] { out += str(b); add(" Tj ") }
                else if single, case .raw(let r, _) = merged[0] { out += r; add(" Tj ") }
                else {
                    add("[")
                    for (k, i) in merged.enumerated() {
                        if k > 0 { add(" ") }
                        switch i {
                        case .raw(let r, _): out += r
                        case .codes(let b): out += str(b)
                        case .number(let d): add(PDFNumber.format(d))
                        }
                    }
                    add("] TJ ")
                }
            case .foreign(let name, let bytes):
                let size = run.fontSize * transplantScale(font)
                out += PDFWriterBytes.name(name); add(" \(PDFNumber.format(size)) Tf ")
                out += PDFValue.string(bytes, hex: true).serialized(); add(" Tj ")
                switched = true
                if gi == groups.count - 1 { out += PDFWriterBytes.name(run.fontName); add(" \(sizeText) Tf "); switched = false }
            }
        }
        if rise != 0 { add("\(PDFNumber.format(run.rise)) Ts ") }
        if scale != 1 { add("\(PDFNumber.format(run.hScale * 100)) Tz ") }
        while out.last == 32 { out.removeLast() }
        return out
    }

    /// Type 3 fonts have their own glyph space: new characters are set at the size their font matrix suggests.
    private func transplantScale(_ font: PDFEditFont?) -> Double {
        guard let font, font.kind == .type3 else { return 1 }
        if let bb = font.fontBBox {
            let h = Double(bb.applying(font.fontMatrix).height)
            if h > 0.05 && h < 20 { return h }
        }
        return font.fontMatrix.a * 1000
    }

    // MARK: Resources

    /// Copies a scratch font in (once per build) and gives it a name in the resources the run's stream uses.
    private func fontResourceName(scratchFont sf: Int, run: PDFTextRun, content c: PDFPageContent, target: Target) throws -> String {
        let number = try copiedFont(sf)
        let s = c.streams[run.stream]
        let holderKey: String
        if s.form != nil { holderKey = "form:\(target)" } else { holderKey = "page:\(c.page.index)" }
        if let n = fontNames["\(holderKey)|\(number)"] { return n }
        let name: String
        if s.form != nil {
            name = mergeFontIntoForm(target: target, stream: s, content: c, font: number)
        } else {
            name = mergeFontIntoPage(c.page.index, font: number)
        }
        fontNames["\(holderKey)|\(number)"] = name
        return name
    }

    private func copiedFont(_ sf: Int) throws -> Int {
        if let n = copiedFonts[sf] { return n }
        guard let t = transplant else { throw ConversionError.toolFailed(tr("Couldn’t prepare the replacement characters.")) }
        let n = try copy(sf, from: t.scratch)
        // Quartz writes CID-keyed CFF fonts without ToUnicode: write one from Core Text's string indices.
        if var d = update.currentValue(n)?.dict, d["ToUnicode"] == nil, let pairs = t.pairs[sf], !pairs.isEmpty {
            let length = d["Subtype"]?.name == "Type0" ? 2 : 1
            let cmapNumber = update.allocate()
            update.putStream(cmapNumber, dict: PDFDict(), decoded: PDFTransplant.toUnicodeCMap(pairs, codeLength: length))
            d["ToUnicode"] = .ref(cmapNumber, 0)
            update.put(n, .dict(d), generation: 0)
        }
        copiedFonts[sf] = n
        return n
    }

    private func copy(_ n: Int, from src: PDFObjectFile) throws -> Int {
        if let m = copyMemo[n] { return m }
        let number = update.allocate()
        copyMemo[n] = number
        guard let o = src.object(n) else { update.put(number, .null, generation: 0); return number }
        func remap(_ v: PDFValue) throws -> PDFValue {
            switch v {
            case .ref(let r, _): return .ref(try copy(r, from: src), 0)
            case .array(let a): return .array(try a.map(remap))
            case .dict(let d):
                var out = PDFDict()
                for (k, x) in d.pairs where k != "Parent" { out[k] = try remap(x) }
                return .dict(out)
            default: return v
            }
        }
        let v = try remap(o.value)
        if let raw = o.stream, let d = v.dict { update.putRawStream(number, dict: d, raw: raw, generation: 0) }
        else { update.put(number, v, generation: 0) }
        return number
    }

    private func freshName(in fonts: PDFDict?, prefix: String = "DWF") -> String {
        var k = 1
        while fonts?["\(prefix)\(k)"] != nil { k += 1 }
        return "\(prefix)\(k)"
    }

    /// The page's /Font gets the new entry: a new version of the /Font object, else of the Resources object,
    /// else of the page (with inherited resources copied in).
    /// A picture as an image XObject (RGB, with a soft mask when it has transparency). Returns its object number.
    private func imageXObject(_ png: Data) throws -> (Int, Int, Int)? {
        guard let src = CGImageSourceCreateWithData(png as CFData, nil), let cg = CGImageSourceCreateImageAtIndex(src, 0, nil) else { return nil }
        let w = cg.width, h = cg.height
        guard w > 0, h > 0, w * h <= 16_000_000 else { return nil }
        var px = [UInt8](repeating: 0, count: w * h * 4)
        let ok: Bool = px.withUnsafeMutableBytes { buf in
            guard let ctx = CGContext(data: buf.baseAddress, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4,
                                      space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return false }
            ctx.draw(cg, in: CGRect(x: 0, y: 0, width: w, height: h))
            return true
        }
        guard ok else { return nil }
        var rgb = [UInt8](repeating: 0, count: w * h * 3), alpha = [UInt8](repeating: 255, count: w * h)
        var transparent = false
        for i in 0..<(w * h) {
            let a = px[i * 4 + 3]
            alpha[i] = a
            if a < 255 { transparent = true }
            for k in 0..<3 {
                let c = px[i * 4 + k]
                rgb[i * 3 + k] = a == 0 ? 255 : UInt8(min(255, (Int(c) * 255 + Int(a) / 2) / Int(a)))
            }
        }
        func imageDict(_ space: String) -> PDFDict {
            PDFDict([("Type", .name("XObject")), ("Subtype", .name("Image")), ("Width", .integer(w)), ("Height", .integer(h)),
                     ("ColorSpace", .name(space)), ("BitsPerComponent", .integer(8))])
        }
        var dict = imageDict("DeviceRGB")
        if transparent {
            let mask = update.allocate()
            update.putStream(mask, dict: imageDict("DeviceGray"), decoded: alpha)
            dict["SMask"] = .ref(mask, 0)
        }
        let n = update.allocate()
        update.putStream(n, dict: dict, decoded: rgb)
        return (n, w, h)
    }

    private func mergeFontIntoPage(_ pi: Int, font number: Int) -> String {
        mergeResourceIntoPage(pi, category: "Font", number: number, prefix: "DWF")
    }

    /// The page's resource dictionary of `category` (Font, ExtGState, XObject) gets a new entry for object `number`.
    private func mergeResourceIntoPage(_ pi: Int, category: String, number: Int, prefix: String) -> String {
        let page = session.pages[pi]
        var pageDict = pendingPages[pi] ?? page.dict
        let resValue: PDFValue? = pageDict["Resources"]
        var resources = resValue.flatMap { resolveCurrent($0)?.dict } ?? page.resources
        let fontValue = resources[category]
        if let fref = fontValue?.ref?.number, var fd = pendingDicts[fref] ?? resolveCurrent(.ref(fref, 0))?.dict {
            let name = freshName(in: fd, prefix: prefix)
            fd[name] = .ref(number, 0)
            pendingDicts[fref] = fd
            return name
        }
        var fd = fontValue.flatMap { resolveCurrent($0)?.dict } ?? PDFDict()
        let name = freshName(in: fd, prefix: prefix)
        fd[name] = .ref(number, 0)
        resources[category] = .dict(fd)
        if let rref = resValue?.ref?.number {
            pendingDicts[rref] = resources
        } else {
            pageDict["Resources"] = .dict(resources)
            pendingPages[pi] = pageDict
        }
        return name
    }

    private func mergeFontIntoForm(target: Target, stream s: PDFContentStream, content c: PDFPageContent, font number: Int) -> String {
        var formDict = pendingFormDicts[target] ?? s.dict
        let resValue = formDict["Resources"]
        if case .object = target, let rref = resValue?.ref?.number {
            var res = resolveCurrent(.ref(rref, 0))?.dict ?? PDFDict()
            if let fref = res["Font"]?.ref?.number, var fd = resolveCurrent(.ref(fref, 0))?.dict {
                let name = freshName(in: fd); fd[name] = .ref(number, 0); pendingDicts[fref] = fd; return name
            }
            var fd = res["Font"].flatMap { resolveCurrent($0)?.dict } ?? PDFDict()
            let name = freshName(in: fd); fd[name] = .ref(number, 0)
            res["Font"] = .dict(fd); pendingDicts[rref] = res
            return name
        }
        var res = resValue.flatMap { resolveCurrent($0)?.dict } ?? s.resources
        if case .object = target, let fref = res["Font"]?.ref?.number, var fd = resolveCurrent(.ref(fref, 0))?.dict {
            let name = freshName(in: fd); fd[name] = .ref(number, 0); pendingDicts[fref] = fd; return name
        }
        var fd = res["Font"].flatMap { resolveCurrent($0)?.dict } ?? PDFDict()
        let name = freshName(in: fd); fd[name] = .ref(number, 0)
        res["Font"] = .dict(fd)
        formDict["Resources"] = .dict(res)
        pendingFormDicts[target] = formDict
        return name
    }

    private func resolveCurrent(_ v: PDFValue) -> PDFValue? {
        if let n = v.ref?.number {
            if let d = pendingDicts[n] { return .dict(d) }
            return file.object(n).map { file.resolve($0.value) }
        }
        return v
    }

    // MARK: Add Text

    /// q … Q around the page's own content (plus Q for any q it leaves open), then the new text in its own
    /// q … Q. Returns the appended stream's object number.
    private func emitAdds(_ list: [AddPlan], scans: [ScanPlan] = [], lifted: [[UInt8]] = [], marks: [PDFMarkKind] = [], page pi: Int) throws -> Int {
        let t = transplant
        if t == nil && (!list.isEmpty || scans.contains { $0.request != nil }) {
            throw ConversionError.toolFailed(tr("Couldn’t prepare the text to add."))
        }
        let page = session.pages[pi]
        let c = session.content(page: pi)
        editedPages.insert(pi)
        let angle = Double(page.rotate) * .pi / 180
        let cosA = cos(angle), sinA = sin(angle)
        func f(_ d: Double) -> String { PDFNumber.format(d) }
        var body = "\n" + String(repeating: "Q\n", count: max(0, c.unbalancedSaves) + 1)
        // Scanned lines: paper over the old words, then the new words in the closest font (page space, horizontal).
        for sp in scans where !sp.look.cover.isNull && sp.look.paper.count == 3 {
            let r = sp.look.cover, p = sp.look.paper
            body += "q \(f(p[0])) \(f(p[1])) \(f(p[2])) rg \(f(r.minX)) \(f(r.minY)) \(f(r.width)) \(f(r.height)) re f Q\n"
        }
        // Highlights: under the page's own content where there's no picture (a marker under the text: no
        // transparency, which would make Core Graphics redraw the whole page through a group); over a picture (a scan),
        // painted on top with Multiply so the words in it stay as dark as they were.
        var under = ""
        var highlights: [([CGRect], Double, Double, Double)] = []
        for m in marks {
            guard case .highlight(let rs, let r, let g, let b) = m else { continue }
            let overPicture = rs.filter { rc in c.images.contains { !$0.bounds.intersection(rc).isNull } }
            let plain = rs.filter { rc in !overPicture.contains(rc) }
            if !overPicture.isEmpty { highlights.append((overPicture, r, g, b)) }
            if !plain.isEmpty {
                under += "q \(f(r)) \(f(g)) \(f(b)) rg "
                for rc in plain { under += "\(f(rc.minX)) \(f(rc.minY)) \(f(rc.width)) \(f(rc.height)) re " }
                under += "f Q\n"
            }
        }
        if !highlights.isEmpty {
            let gs = update.allocate()
            update.put(gs, .dict(PDFDict([("Type", .name("ExtGState")), ("BM", .name("Multiply"))])))
            let gsName = mergeResourceIntoPage(pi, category: "ExtGState", number: gs, prefix: "DWGS")
            for (rects, r, g, b) in highlights {
                body += "q /\(gsName) gs \(f(r)) \(f(g)) \(f(b)) rg "
                for rc in rects { body += "\(f(rc.minX)) \(f(rc.minY)) \(f(rc.width)) \(f(rc.height)) re " }
                body += "f Q\n"
            }
        }
        for sp in scans {
            guard let req = sp.request, let t else { continue }
            let st = sp.look.style
            let segs = t.segments[req]
            let width = segs.reduce(0) { $0 + $1.width } * st.size
            var scale = 1.0
            if sp.spacing == .fit, width > 0 { scale = min(1.3, max(0.7, sp.look.inkWidth / width)) }
            if scale != 1 { fitScales[sp.id] = scale }
            body += "q BT 0 Tc 0 Tw 0 Ts \(f(st.red)) \(f(st.green)) \(f(st.blue)) rg "
            // Kept words: invisible, where the scan shows them (squeezed to end where the redrawn words start).
            if let kr = sp.keptRequest {
                let kSegs = t.segments[kr]
                let kw = kSegs.reduce(0) { $0 + $1.width } * st.size
                let room = Double(sp.look.origin.x - sp.keptOrigin.x)
                let kScale = kw > 0 && room > 0 ? min(4, max(0.25, room / kw)) : 1
                body += "3 Tr \(f(100 * kScale)) Tz 1 0 0 1 \(f(sp.keptOrigin.x)) \(f(sp.keptOrigin.y)) Tm "
                for seg in kSegs {
                    let number = try copiedFont(seg.scratchFont)
                    let key = "page:\(pi)|\(number)"
                    let name = fontNames[key] ?? mergeFontIntoPage(pi, font: number)
                    fontNames[key] = name
                    body += "/\(name) \(f(st.size)) Tf "
                    body += String(decoding: PDFValue.string(seg.bytes, hex: true).serialized(), as: UTF8.self) + " Tj "
                }
            }
            let dv = sp.direction
            var origin = sp.look.origin
            if let l = sp.line {
                // A restyled line keeps its right edge or its middle where it was set to the right or centred.
                let shift = c.placement(of: l).start(forWidth: width) - c.placement(of: l).start
                origin.x += dv.dx * shift; origin.y += dv.dy * shift
            }
            let slant = st.syntheticItalic ? 0.21 : 0
            body += st.syntheticBold ? "2 Tr \(f(st.red)) \(f(st.green)) \(f(st.blue)) RG \(f(st.size * 0.035)) w " : "0 Tr "
            body += "\(f(100 * scale)) Tz \(f(dv.dx)) \(f(dv.dy)) \(f(slant * dv.dx - dv.dy)) \(f(slant * dv.dy + dv.dx)) \(f(origin.x)) \(f(origin.y)) Tm "
            for seg in segs {
                let number = try copiedFont(seg.scratchFont)
                let key = "page:\(pi)|\(number)"
                let name = fontNames[key] ?? mergeFontIntoPage(pi, font: number)
                fontNames[key] = name
                body += "/\(name) \(f(st.size)) Tf "
                body += String(decoding: PDFValue.string(seg.bytes, hex: true).serialized(), as: UTF8.self) + " Tj "
            }
            body += "ET Q\n"
        }
        // Lines that outgrew the box they were clipped to, one text object each.
        for l in lifted { body += "q BT " + String(decoding: l, as: UTF8.self) + "ET Q\n" }
        for a in list {
            let st = a.style
            let slant = st.syntheticItalic ? 0.21 : 0
            body += "q BT 0 Tc 0 Tw 100 Tz 0 Ts \(st.syntheticBold ? 2 : 0) Tr \(f(st.red)) \(f(st.green)) \(f(st.blue)) rg "
            if st.syntheticBold { body += "\(f(st.red)) \(f(st.green)) \(f(st.blue)) RG \(f(st.size * 0.035)) w " }
            body += "\(f(cosA)) \(f(sinA)) \(f(slant * cosA - sinA)) \(f(slant * sinA + cosA)) \(f(a.origin.x)) \(f(a.origin.y)) Tm "
            var subs: [PDFFontSubstitution] = []
            guard let t else { continue }
            for seg in t.segments[a.request] {
                let number = try copiedFont(seg.scratchFont)
                let key = "page:\(pi)|\(number)"
                let name = fontNames[key] ?? mergeFontIntoPage(pi, font: number)
                fontNames[key] = name
                body += "/\(name) \(f(st.size)) Tf "
                body += String(decoding: PDFValue.string(seg.bytes, hex: true).serialized(), as: UTF8.self) + " Tj "
                let fontName = t.fonts.font(key: "#\(seg.scratchFont)").map { PDFEditFont.displayName($0.plainName) } ?? st.fontName
                if fontName != PDFEditFont.displayName(st.fontName), let k = subs.firstIndex(where: { $0.fontName == fontName }) {
                    subs[k].characters += seg.text.count
                } else if fontName != PDFEditFont.displayName(st.fontName) {
                    subs.append(PDFFontSubstitution(characters: seg.text.count, fontName: fontName, exact: true, approximate: false))
                }
            }
            body += "ET Q\n"
            addSubs[a.id] = subs
        }
        // Pictures last, on top of everything, upright for the reader.
        for m in marks {
            guard case .image(let png, let rect) = m else { continue }
            guard let (img, w, h) = try imageXObject(png) else { throw ConversionError.unsupported(tr("That picture can’t be read.")) }
            let name = mergeResourceIntoPage(pi, category: "XObject", number: img, prefix: "DWIm")
            // Unit square → the rectangle, turned with the page so the picture reads upright.
            let upright = page.rotate % 180 == 0 ? CGSize(width: rect.width, height: rect.height) : CGSize(width: rect.height, height: rect.width)
            _ = (w, h)
            let u = CGVector(dx: cosA * upright.width, dy: sinA * upright.width)
            let v = CGVector(dx: -sinA * upright.height, dy: cosA * upright.height)
            let ox = rect.minX - min(0, u.dx) - min(0, v.dx), oy = rect.minY - min(0, u.dy) - min(0, v.dy)
            body += "q \(f(u.dx)) \(f(u.dy)) \(f(v.dx)) \(f(v.dy)) \(f(ox)) \(f(oy)) cm /\(name) Do Q\n"
        }
        let open = update.allocate(), close = update.allocate()
        update.putStream(open, dict: PDFDict(), decoded: Array((under + "q\n").utf8))
        update.putStream(close, dict: PDFDict(), decoded: Array(body.utf8))
        var pageDict = pendingPages[pi] ?? page.dict
        let existing: [PDFValue]
        switch pageDict["Contents"] {
        case .array(let a)?: existing = a
        case .ref(let n, let g)?:
            if let arr = file.object(n)?.value.array { existing = arr } else { existing = [.ref(n, g)] }
        default: existing = []
        }
        pageDict["Contents"] = .array([.ref(open, 0)] + existing + [.ref(close, 0)])
        pendingPages[pi] = pageDict
        return close
    }

    // MARK: Writing

    private func groupedSplices() -> [Target: [Splice]] {
        var by: [Target: [Splice]] = [:]
        for s in splices { by[s.target, default: []].append(s) }
        for (t, list) in by {
            // The same operator edited twice (a form drawn twice on a page): the later edit wins.
            var latest: [Range<Int>: Splice] = [:]
            for s in list { if let o = latest[s.range], o.order > s.order { continue }; latest[s.range] = s }
            by[t] = latest.values.sorted { $0.range.lowerBound < $1.range.lowerBound }
        }
        return by
    }

    /// New data for every edited stream; copies where the stream is shared and the edit is for one page.
    private func writeTargets() throws -> [Int: [Int: Int]] {
        var renames: [Int: [Int: Int]] = [:]
        let grouped = groupedSplices()
        var targets = Set(grouped.keys)
        targets.formUnion(pendingFormDicts.keys)
        for t in targets.sorted(by: { "\($0)" < "\($1)" }) {
            let list = grouped[t] ?? []
            guard let (data, dict) = sourceData(t) else { continue }
            var d = data
            for s in list.sorted(by: { $0.range.lowerBound > $1.range.lowerBound }) where s.range.upperBound <= d.count {
                d.replaceSubrange(s.range, with: s.bytes)
            }
            var streamDict = pendingFormDicts[t] ?? dict
            switch t {
            case .object(let n):
                update.putStream(n, dict: streamDict, decoded: d)
            case .pageCopy(let n, let pi):
                let copy = update.allocate()
                if streamDict["Resources"] == nil, isForm(n) {
                    // A copied form keeps the resources it was drawn with.
                    streamDict["Resources"] = .dict(formResources(n, page: pi))
                }
                update.putStream(copy, dict: streamDict, decoded: d, generation: 0)
                renames[pi, default: [:]][n] = copy
                try repoint(page: pi, from: n, to: copy)
            }
        }
        return renames
    }

    private func isForm(_ n: Int) -> Bool { file.object(n)?.value.dict?["Subtype"]?.name == "Form" }

    private func formResources(_ n: Int, page pi: Int) -> PDFDict {
        let c = session.content(page: pi)
        return c.streams.first { $0.objectNumber == n }?.resources ?? PDFDict()
    }

    private func sourceData(_ t: Target) -> ([UInt8], PDFDict)? {
        var candidates: [Int] = []
        switch t {
        case .pageCopy(_, let p): candidates = [p]
        case .object(let n):
            candidates = session.pages.filter { $0.contents.contains(n) }.map(\.index)
            if candidates.isEmpty { candidates = (session.formPages()[n] ?? []).sorted() }
        }
        for pi in candidates {
            if let s = session.content(page: pi).streams.first(where: { $0.objectNumber == t.object }) { return (s.data, s.dict) }
        }
        return nil
    }

    /// Points the page at its own copy of a content stream or a form.
    private func repoint(page pi: Int, from n: Int, to copy: Int) throws {
        let page = session.pages[pi]
        var pageDict = pendingPages[pi] ?? page.dict
        if page.contents.contains(n) {
            var list: [PDFValue]
            switch pageDict["Contents"] {
            case .array(let a)?: list = a
            case .ref(let cn, let g)?: list = file.object(cn)?.value.array ?? [.ref(cn, g)]
            default: list = []
            }
            list = list.map { $0.ref?.number == n ? .ref(copy, 0) : $0 }
            pageDict["Contents"] = list.count == 1 ? list[0] : .array(list)
            pendingPages[pi] = pageDict
            return
        }
        // A form drawn from the page: the page gets its own resources with the XObject entry renamed.
        var res = pageDict["Resources"].flatMap { resolveCurrent($0)?.dict } ?? page.resources
        var xo = res["XObject"].flatMap { resolveCurrent($0)?.dict } ?? PDFDict()
        for k in xo.keys where xo[k]?.ref?.number == n { xo[k] = .ref(copy, 0) }
        res["XObject"] = .dict(xo)
        pageDict["Resources"] = .dict(res)
        pendingPages[pi] = pageDict
    }

    // MARK: Text strings

    static func decodeTextString(_ b: [UInt8]) -> String {
        if b.count >= 2, b[0] == 0xFE, b[1] == 0xFF {
            var u: [UInt16] = []
            var i = 2
            while i + 1 < b.count { u.append(UInt16(b[i]) << 8 | UInt16(b[i + 1])); i += 2 }
            return String(decoding: u, as: UTF16.self)
        }
        if b.count >= 3, b[0] == 0xEF, b[1] == 0xBB, b[2] == 0xBF { return String(decoding: b.dropFirst(3), as: UTF8.self) }
        return String(bytes: b, encoding: .isoLatin1) ?? ""
    }

    static func encodeTextString(_ s: String) -> PDFValue {
        if s.unicodeScalars.allSatisfy({ $0.value >= 0x20 && $0.value < 0x7F }) { return .string(Array(s.utf8), hex: false) }
        var b: [UInt8] = [0xFE, 0xFF]
        for u in s.utf16 { b += [UInt8(u >> 8), UInt8(u & 0xFF)] }
        return .string(b, hex: true)
    }
}

// MARK: - Reading the candidate back

/// The candidate re-read: where each edited line and added text is now, how much it overflows, and the areas
/// and glyphs the gate checks.
final class PDFEditAnalysis {
    struct LineState {
        var quad: [CGPoint]
        var overflow: Double
        /// Where its baseline starts now (nil when nothing is drawn).
        var origin: CGPoint?
        /// Its text as the candidate shows it, character by character.
        var text = ""
        /// Where it was moved to: PDFKit may read text it now lies on top of in between.
        var moved = false
    }

    private(set) var lines: [PDFLineID: LineState] = [:]
    private(set) var addedQuads: [UUID: [CGPoint]] = [:]
    /// Per page: old ∪ new areas that may change.
    private(set) var dirty: [Int: [CGRect]] = [:]
    /// Per page: new visible glyphs that must have ink.
    private(set) var newGlyphs: [Int: [NewGlyph]] = [:]

    struct NewGlyph {
        let box: CGRect
        /// Where the same glyph was, when it is one of the original's: one that had no ink there (white on white) needs none now.
        var was: CGRect? = nil
    }
    private(set) var candidateFile: PDFObjectFile?

    init(session: PDFEditSession, build: PDFEditBuild) {
        guard !build.written.isEmpty, let cf = try? PDFObjectFile(build.data) else { return }
        candidateFile = cf
        let cfonts = PDFEditFontCache(cf)
        let cpages = cf.pages()
        guard cpages.count == session.pages.count else { return }
        for pi in build.editedPages.sorted() {
            let orig = session.content(page: pi)
            let cand = PDFPageContent(file: cf, page: cpages[pi], fonts: cfonts)
            analyze(page: pi, orig: orig, cand: cand, build: build, session: session)
        }
    }

    private func analyze(page pi: Int, orig: PDFPageContent, cand: PDFPageContent, build: PDFEditBuild, session: PDFEditSession) {
        let renames = build.renames[pi] ?? [:]
        // Splices that apply to this page, per original object.
        var splicesFor: [Int: [(range: Range<Int>, length: Int)]] = [:]
        for (t, list) in build.splices {
            switch t {
            case .object(let n): splicesFor[n] = list
            case .pageCopy(let n, let p) where p == pi: splicesFor[n] = list
            default: break
            }
        }
        // Candidate runs by (object, start) and occurrence.
        var candRuns: [String: [PDFTextRun]] = [:]
        for r in cand.runs { candRuns["\(cand.streams[r.stream].objectNumber)@\(r.opRange.lowerBound)", default: []].append(r) }
        // Each drawing of an object (a form can be drawn more than once), its runs in order.
        var drawings: [Int: [Int]] = [:]
        var candByStream: [Int: [PDFTextRun]] = [:]
        for r in cand.runs {
            if candByStream[r.stream] == nil { drawings[cand.streams[r.stream].objectNumber, default: []].append(r.stream) }
            candByStream[r.stream, default: []].append(r)
        }
        for k in candByStream.keys { candByStream[k]!.sort { $0.opRange.lowerBound < $1.opRange.lowerBound } }
        // Splices in order, with how far everything after each has moved.
        var edits: [Int: (list: [(range: Range<Int>, length: Int)], shifts: [Int])] = [:]
        for (obj, list) in splicesFor {
            let sorted = list.sorted { $0.range.lowerBound < $1.range.lowerBound }
            var shift = 0
            edits[obj] = (sorted, [0] + sorted.map { shift += $0.length - $0.range.count; return shift })
        }
        func firstIndex(_ n: Int, _ test: (Int) -> Bool) -> Int {
            var lo = 0, hi = n
            while lo < hi { let m = (lo + hi) / 2; if test(m) { hi = m } else { lo = m + 1 } }
            return lo
        }
        func newPosition(_ obj: Int, _ x: Int) -> Int {
            guard let e = edits[obj] else { return x }
            return x + e.shifts[firstIndex(e.list.count) { e.list[$0].range.upperBound > x }]
        }
        func spliceContaining(_ obj: Int, _ r: Range<Int>) -> Range<Int>? {
            guard let e = edits[obj] else { return nil }
            let i = firstIndex(e.list.count) { e.list[$0].range.upperBound >= r.upperBound }
            guard i < e.list.count, e.list[i].range.lowerBound <= r.lowerBound else { return nil }
            let start = newPosition(obj, e.list[i].range.lowerBound)
            return start..<(start + e.list[i].length)
        }
        func runs(_ obj: Int, drawing: Int, in r: Range<Int>) -> [PDFTextRun] {
            guard let streams = drawings[obj], let list = candByStream[streams[min(drawing, streams.count - 1)]] else { return [] }
            var i = firstIndex(list.count) { list[$0].opRange.lowerBound >= r.lowerBound }
            var out: [PDFTextRun] = []
            while i < list.count, list[i].opRange.upperBound <= r.upperBound { out.append(list[i]); i += 1 }
            return out
        }
        var dirtyRects: [CGRect] = []
        var glyphRects: [NewGlyph] = []
        var mapped: [Int: [PDFTextRun]] = [:]
        var overlayRuns: [PDFLineID: [PDFTextRun]] = [:]
        var occurrence: [String: Int] = [:]
        var chainChanged = false
        let movedRuns = Set(session.edits.compactMap(\.movedLine).filter { $0.page == pi }.compactMap { session.line($0) }.flatMap(\.runs))
        for r in orig.runs {
            let obj = orig.streams[r.stream].objectNumber
            let newObj = renames[obj] ?? obj
            let k = "\(obj)@\(r.opRange.lowerBound)"
            let occ = occurrence[k, default: 0]
            occurrence[k] = occ + 1
            if let sr = spliceContaining(obj, r.opRange) {
                chainChanged = true
                let news = runs(newObj, drawing: occ, in: sr)
                mapped[r.index] = news
                dirtyRects.append(PDFEditAnalysis.generous(orig, r))
                // Letters that were cut off at the box they're clipped to needn't show now; those typed and those that
                // showed must.
                let hidden = PDFEditAnalysis.hiddenGlyphs(r)
                let cutOff = hidden.contains(true)
                let same = PDFEditAnalysis.kept(r, news.flatMap { $0.glyphs.map(\.code) })
                let moved = cutOff && movedRuns.contains(r.index)
                var position = 0
                for n in news {
                    dirtyRects.append(PDFEditAnalysis.generous(cand, n))
                    for (gi, g) in n.glyphs.enumerated() {
                        defer { position += 1 }
                        guard n.renderMode != 3, n.renderMode != 7, !g.isSpace, !g.text.allSatisfy(\.isWhitespace), g.width > 0 else { continue }
                        let box = PDFEditGeometry.bounds(cand.quad(n, from: gi, to: gi + 1))
                        if let clip = n.clip, PDFEditAnalysis.isHidden(PDFEditAnalysis.inkBox(n, g.x0, g.x0 + g.width, rise: n.rise), by: clip) {
                            if cutOff, let k = same[position], hidden[k] || !moved { continue }
                            // Cut off now: whatever else is drawn there isn't its ink.
                            glyphRects.append(NewGlyph(box: .infinite))
                            continue
                        }
                        glyphRects.append(NewGlyph(box: box, was: same[position].map { PDFEditGeometry.bounds(orig.quad(r, from: $0, to: $0 + 1)) }))
                    }
                }
            } else {
                let start = newPosition(obj, r.opRange.lowerBound)
                let list = candRuns["\(newObj)@\(start)"] ?? []
                let n = occ < list.count ? list[occ] : list.first
                mapped[r.index] = n.map { [$0] } ?? []
                // Text that follows on from a changed operator is put back where it was by a number worked out from this
                // Mac's widths; the last hundredths of a point may show.
                if let n, !PDFEditAnalysis.samePlace(r, n) || (r.followsOn && chainChanged) {
                    dirtyRects.append(PDFEditAnalysis.generous(orig, r))
                    dirtyRects.append(PDFEditAnalysis.generous(cand, n))
                }
                if !r.followsOn { chainChanged = false }
            }
        }
        // Added text: everything drawn by the appended stream.
        if let close = build.addedStreams[pi] {
            let added = cand.runs.filter { cand.streams[$0.stream].objectNumber == close }
            for n in added {
                dirtyRects.append(PDFEditAnalysis.generous(cand, n))
                if n.renderMode == 3 || n.renderMode == 7 { continue }
                for (gi, g) in n.glyphs.enumerated() where !g.text.allSatisfy(\.isWhitespace) && g.width > 0 {
                    glyphRects.append(NewGlyph(box: PDFEditGeometry.bounds(cand.quad(n, from: gi, to: gi + 1))))
                }
            }
            // One text object per scanned line's new text, then one per added text, in edit order.
            let scanIDs = build.scanLinesByPage[pi] ?? []
            let ids = build.addIDsByPage[pi] ?? []
            var byObject: [Int: [PDFTextRun]] = [:]
            for n in added { byObject[n.textObject, default: []].append(n) }
            for (k, key) in byObject.keys.sorted().enumerated() {
                if k < scanIDs.count { overlayRuns[scanIDs[k]] = byObject[key]!; continue }
                guard k - scanIDs.count < ids.count else { break }
                let pts = byObject[key]!.flatMap { cand.quad($0) }
                addedQuads[ids[k - scanIDs.count]] = PDFEditAnalysis.boxQuad(pts, direction: byObject[key]!.first.map { PDFEditAnalysis.direction($0) } ?? CGVector(dx: 1, dy: 0))
            }
        }
        dirtyRects += build.scanCovers[pi] ?? []
        dirty[pi] = dirtyRects.filter { !$0.isNull }
        newGlyphs[pi] = glyphRects.filter { !$0.box.isNull && $0.box.width > 0 && $0.box.height > 0 }

        // Lines of this page that were edited or moved.
        let crop = cand.page.cropBox
        for id in Set(session.edits.compactMap(\.line)) where id.page == pi {
            guard let line = session.line(id) else { continue }
            var pts: [CGPoint] = []
            var spans: [(Double, Double)] = []
            var origin: CGPoint?
            let dir = line.direction, up = CGVector(dx: -dir.dy, dy: dir.dx)
            func along(_ p: CGPoint) -> Double { p.x * dir.dx + p.y * dir.dy }
            let shown = overlayRuns[id] ?? line.runs.flatMap({ mapped[$0] ?? [] })
            for n in shown {
                do {
                    if origin == nil, let g = n.glyphs.first { origin = CGPoint(x: g.x0, y: n.rise).applying(n.trm) }
                    guard let lastVisible = n.glyphs.lastIndex(where: { !$0.isSpace && !$0.text.allSatisfy(\.isWhitespace) }) else { continue }
                    pts += cand.quad(n, from: 0, to: lastVisible + 1)
                    for (gi, g) in n.glyphs.enumerated() where !g.isSpace && !g.text.allSatisfy(\.isWhitespace) {
                        let q = cand.quad(n, from: gi, to: gi + 1)
                        if q.count == 4 { spans.append((along(q[0]), along(q[1]))) }
                    }
                }
            }
            let quad = pts.isEmpty ? [] : PDFEditAnalysis.boxQuad(pts, direction: dir)
            // Room: between the table borders and the text beside it on the same baseline, or the crop box edges, never
            // less than the line had. For a line that was moved, the room where it is now: only text too wide for it
            // counts (where it sits in it is what you chose).
            let lineStart = along(line.quad[0]), lineEnd = along(line.quad[1])
            let newStart = spans.map(\.0).min() ?? lineStart, newEnd = spans.map(\.1).max() ?? lineStart
            let offset = session.offset(of: id)
            let moved = offset != .zero
            let base = line.origin.x * up.dx + line.origin.y * up.dy + (moved ? offset.dx * up.dx + offset.dy * up.dy : 0)
            let middle = (newStart + newEnd) / 2
            let corners = [CGPoint(x: crop.minX, y: crop.minY), CGPoint(x: crop.maxX, y: crop.minY), CGPoint(x: crop.maxX, y: crop.maxY), CGPoint(x: crop.minX, y: crop.maxY)]
            var limit = corners.map(along).max() ?? .infinity, floor = corners.map(along).min() ?? -.infinity
            for other in orig.lines where other.index != line.index {
                guard abs(other.direction.dx * dir.dx + other.direction.dy * dir.dy) > 0.999,
                      abs(other.origin.x * up.dx + other.origin.y * up.dy - base) < 0.35 * line.pointSize else { continue }
                let s = min(along(other.quad[0]), along(other.quad[1])), z = max(along(other.quad[0]), along(other.quad[1]))
                if moved {
                    // What it was put on top of isn't beside it.
                    if s > middle { limit = min(limit, s) } else if z < middle { floor = max(floor, z) }
                } else {
                    if s > lineStart + 0.5 { limit = min(limit, s) }
                    if z < lineEnd - 0.5 { floor = max(floor, z) }
                }
            }
            var cell = orig.rules.cell(direction: dir, baseline: line.origin.x * up.dx + line.origin.y * up.dy, size: line.pointSize, from: lineStart, to: lineEnd)
            if moved, cell.lo != nil || cell.hi != nil { cell = orig.rules.cell(direction: dir, baseline: base, size: line.pointSize, from: middle, to: middle) }
            if let hi = cell.hi { limit = min(limit, hi) }
            if let lo = cell.lo { floor = max(floor, lo) }
            var overflow: Double
            if moved {
                let edges = corners.map(along)
                overflow = max(0, (newEnd - newStart) - (limit - floor), newEnd - edges.max()!, edges.min()! - newStart)
            } else {
                limit = max(limit, lineEnd)
                floor = min(floor, lineStart)
                overflow = max(0, newEnd - limit, floor - newStart)
            }
            if spans.isEmpty { overflow = 0 }
            // Glyphs that now overlap the next glyph (Keep Position with longer text).
            let sorted = spans.sorted { $0.0 < $1.0 }
            var overlap = 0.0
            for k in 1..<max(1, sorted.count) { overlap = max(overlap, sorted[k - 1].1 - sorted[k].0) }
            var origOverlap = 0.0
            let ospans = line.runs.flatMap { ri -> [(Double, Double)] in
                let r = orig.runs[ri]
                return r.glyphs.indices.filter { !r.glyphs[$0].isSpace && !r.glyphs[$0].text.allSatisfy(\.isWhitespace) }.compactMap {
                    let q = orig.quad(r, from: $0, to: $0 + 1)
                    return q.count == 4 ? (along(q[0]), along(q[1])) : nil
                }
            }.sorted { $0.0 < $1.0 }
            for k in 1..<max(1, ospans.count) { origOverlap = max(origOverlap, ospans[k - 1].1 - ospans[k].0) }
            if overlap - origOverlap > 0.25 { overflow = max(overflow, overlap - origOverlap) }
            lines[id] = LineState(quad: quad, overflow: overflow, origin: origin, text: shown.map(\.text).joined(), moved: moved)
        }
    }

    static func direction(_ r: PDFTextRun) -> CGVector {
        let m = r.trm
        let len = max(1e-9, hypot(m.a, m.b))
        return CGVector(dx: m.a / len, dy: m.b / len)
    }

    /// Where the letters between two points of a run's text space have ink, about: baseline to cap height and a little under.
    static func inkBox(_ r: PDFTextRun, _ x0: Double, _ x1: Double, rise: Double) -> CGRect {
        PDFEditGeometry.bounds(PDFTextRun.corners(x0: x0, x1: x1, lo: rise, hi: rise + 0.6 * r.fontSize, m: r.trm))
    }

    /// Most of a letter's box is outside the box it is clipped to.
    static func isHidden(_ box: CGRect, by clip: CGRect) -> Bool {
        let seen = box.intersection(clip)
        return seen.isNull || seen.width * seen.height < 0.6 * box.width * box.height
    }

    /// Per glyph of a run: it has ink that its clip hides.
    static func hiddenGlyphs(_ r: PDFTextRun) -> [Bool] {
        guard let clip = r.clip else { return Array(repeating: false, count: r.glyphs.count) }
        return r.glyphs.map { g in
            !g.isSpace && !g.text.allSatisfy(\.isWhitespace) && g.width > 0 && isHidden(inkBox(r, g.x0, g.x0 + g.width, rise: r.rise), by: clip)
        }
    }

    /// For each new glyph of a run, the original glyph it is (the same beginning and end), or nil for one that is new.
    static func kept(_ r: PDFTextRun, _ codes: [UInt32]) -> [Int?] {
        let old = r.glyphs.map(\.code)
        var a = 0, b = 0
        while a < old.count, a < codes.count, old[a] == codes[a] { a += 1 }
        while b < old.count - a, b < codes.count - a, old[old.count - 1 - b] == codes[codes.count - 1 - b] { b += 1 }
        return codes.indices.map { i in i < a ? i : i >= codes.count - b ? old.count - (codes.count - i) : nil }
    }

    /// The run's whole box with room for any glyph of its size (the gate allows changes inside it).
    static func generous(_ c: PDFPageContent, _ r: PDFTextRun) -> CGRect {
        let f = c.font(of: r)
        let lo = r.rise + min(f?.descent ?? -0.3, -0.35) * r.fontSize, hi = r.rise + max(f?.ascent ?? 1, 1.05) * r.fontSize
        let x1 = r.glyphs.reduce(max(0, r.endX)) { max($0, $1.x0 + $1.width) }
        let pts = PDFTextRun.corners(x0: r.glyphs.reduce(min(0, r.endX)) { min($0, $1.x0) } - abs(r.fontSize) * 0.1, x1: x1 + abs(r.fontSize) * 0.1, lo: lo, hi: hi, m: r.trm)
        return PDFEditGeometry.bounds(pts)
    }

    static func samePlace(_ a: PDFTextRun, _ b: PDFTextRun) -> Bool {
        let m1 = a.trm, m2 = b.trm
        func close(_ x: CGFloat, _ y: CGFloat) -> Bool { abs(x - y) < 0.001 }
        guard close(m1.a, m2.a), close(m1.b, m2.b), close(m1.c, m2.c), close(m1.d, m2.d), close(m1.tx, m2.tx), close(m1.ty, m2.ty),
              a.glyphs.count == b.glyphs.count else { return false }
        return zip(a.glyphs, b.glyphs).allSatisfy { abs($0.x0 - $1.x0) < 0.001 && $0.code == $1.code }
    }

    /// The smallest box along `direction` around the points.
    static func boxQuad(_ pts: [CGPoint], direction d: CGVector) -> [CGPoint] {
        guard !pts.isEmpty else { return [] }
        let up = CGVector(dx: -d.dy, dy: d.dx)
        let s = pts.map { $0.x * d.dx + $0.y * d.dy }, h = pts.map { $0.x * up.dx + $0.y * up.dy }
        let s0 = s.min()!, s1 = s.max()!, h0 = h.min()!, h1 = h.max()!
        func p(_ a: Double, _ b: Double) -> CGPoint { CGPoint(x: d.dx * a + up.dx * b, y: d.dy * a + up.dy * b) }
        return [p(s0, h0), p(s1, h0), p(s1, h1), p(s0, h1)]
    }
}
