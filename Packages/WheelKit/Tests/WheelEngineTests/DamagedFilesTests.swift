import AppKit
import Testing
@testable import WheelEngine

/// A damaged file holds any number, anywhere. The petal may refuse it; Col must still be there afterwards.
@Suite(.serialized) struct DamagedFilesTests {
    let folder: URL

    init() throws {
        folder = FileManager.default.temporaryDirectory.appendingPathComponent("col-damaged-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    }

    private func file(_ name: String, _ text: String) throws -> URL {
        let url = folder.appendingPathComponent(name)
        try Data(text.utf8).write(to: url)
        return url
    }

    private func clean() { try? FileManager.default.removeItem(at: folder) }

    @Test func aNumberWithoutMeaningIsStillANumber() {
        let odd: [Double] = [1e300, -1e300, .infinity, -.infinity, .nan]
        let read: [Int] = odd.map { Int($0) }
        let most = 1_000_000_000_000_000
        #expect(read == [most, -most, most, -most, 0])
        let plain: [Double] = [12.9, -12.9, 0, 4_294_967_296]
        let whole: [Int] = plain.map { Int($0) }
        #expect(whole == [12, -12, 0, 4_294_967_296])
    }

    /// An OpenDocument text whose letters are nine million million million points high.
    @Test(arguments: ["docx", "rtf", "html", "md", "pdf"]) func lettersOfAnySizeConvert(_ target: String) throws {
        let names = ["office", "style", "text"].map { "xmlns:\($0)=\"urn:oasis:names:tc:opendocument:xmlns:\($0):1.0\"" }.joined(separator: " ")
            + " xmlns:fo=\"urn:oasis:names:tc:opendocument:xmlns:xsl-fo-compatible:1.0\""
        let zip = ZipWriter()
        try zip.add("mimetype", string: "application/vnd.oasis.opendocument.text", compress: false)
        try zip.add("META-INF/manifest.xml", string: """
        <manifest:manifest xmlns:manifest="urn:oasis:names:tc:opendocument:xmlns:manifest:1.0"><manifest:file-entry manifest:full-path="/" \
        manifest:media-type="application/vnd.oasis.opendocument.text"/><manifest:file-entry manifest:full-path="content.xml" manifest:media-type="text/xml"/></manifest:manifest>
        """)
        try zip.add("content.xml", string: """
        <?xml version="1.0" encoding="UTF-8"?><office:document-content \(names) office:version="1.2"><office:automatic-styles>
        <style:style style:name="T" style:family="text"><style:text-properties fo:font-size="9223372036854775807pt"/></style:style></office:automatic-styles>
        <office:body><office:text><text:p><text:span text:style-name="T">Big</text:span></text:p><text:p>Small</text:p></office:text></office:body></office:document-content>
        """)
        let letter = folder.appendingPathComponent("letter.odt")
        try zip.write(to: letter)
        let out = try #require(try TextDocuments.convert(letter, to: target, options: [:]) { _ in }.first)
        #expect(FileManager.default.fileExists(atPath: out.path))
        clean()
    }

    /// A picture that claims two thousand million bits per sample, or more pixels than memory, is drawn as it can be or left out.
    @Test(.timeLimit(.minutes(1)), arguments: ["/Width 8 /Height 8 /BitsPerComponent 2147483648", "/Width 99999 /Height 99999 /BitsPerComponent 8",
                                               "/Width 99999999999 /Height 8 /BitsPerComponent 1",
                                               "/Width 8 /Height 8 /BitsPerComponent 8 /ColorSpace [/Indexed /DeviceRGB 9223372036854775807 <FF0000>]"])
    func aPictureOfAnySizeInAPDF(_ claims: String) throws {
        let pixels = String(repeating: "0123456789", count: 20)
        let mask = "<< /Type /XObject /Subtype /Image \(claims.contains("/ColorSpace") ? claims : claims + " /ColorSpace /DeviceGray") /Length 200 >>\nstream\n\(pixels)\nendstream"
        let document = try file("picture.pdf", Self.pdf([
            "<< /Type /Catalog /Pages 2 0 R >>", "<< /Type /Pages /Kids [3 0 R] /Count 1 /MediaBox [0 0 200 200] >>",
            "<< /Type /Page /Parent 2 0 R /Contents 4 0 R /Resources << /XObject << /A 5 0 R /B 6 0 R >> >> >>",
            "<< /Length 63 >>\nstream\nq 50 0 0 50 10 10 cm /A Do Q q 50 0 0 50 90 90 cm /B Do Q       \nendstream", mask,
            "<< /Type /XObject /Subtype /Image /Width 8 /Height 8 /BitsPerComponent 8 /ColorSpace /DeviceRGB /SMask 5 0 R /Length 200 >>\nstream\n\(pixels)\nendstream",
        ]))
        let command = try #require(Registry.command(.convert, named: "svg", files: [document]))
        let out = try #require(try command.run?([document], [:], { _ in }).first)
        #expect(try String(contentsOf: out, encoding: .utf8).contains("<svg"))
        clean()
    }

    /// A font whose first character is number -5, or a hundred thousand million.
    @Test(arguments: ["-5", "99999999999"]) func aFontThatStartsAnywhereInAPDF(_ first: String) throws {
        let document = try file("font.pdf", Self.pdf([
            "<< /Type /Catalog /Pages 2 0 R >>", "<< /Type /Pages /Kids [3 0 R] /Count 1 /MediaBox [0 0 200 200] >>",
            "<< /Type /Page /Parent 2 0 R /Contents 4 0 R /Resources << /Font << /F 5 0 R /G 6 0 R >> >> >>",
            "<< /Length 80 >>\nstream\nBT /F 20 Tf 20 100 Td (Letters) Tj /G 20 Tf 0 -40 Td <00410042> Tj ET           \nendstream",
            "<< /Type /Font /Subtype /TrueType /BaseFont /Helvetica /FirstChar \(first) /LastChar 126 /Widths [500 600 700] >>",
            "<< /Type /Font /Subtype /Type0 /BaseFont /Arial /Encoding /Identity-H /DescendantFonts [7 0 R] >>",
            "<< /Type /Font /Subtype /CIDFontType2 /BaseFont /Arial /CIDSystemInfo << /Registry (Adobe) /Ordering (Identity) /Supplement 0 >> /W [\(first) [500 600] \(first) \(first) 400] >>",
        ]))
        let command = try #require(Registry.command(.convert, named: "svg", files: [document]))
        #expect(try command.run?([document], [:], { _ in }).isEmpty == false)
        clean()
    }

    /// Cells and rows repeated as many times as a number can say, and a format with a hundred thousand million digits.
    @Test(.timeLimit(.minutes(1))) func aSheetRepeatedWithoutEnd() throws {
        let most = "9223372036854775807"
        let sheet = try file("sheet.fods", """
        <?xml version="1.0" encoding="UTF-8"?>
        <office:document xmlns:office="urn:oasis:names:tc:opendocument:xmlns:office:1.0" xmlns:table="urn:oasis:names:tc:opendocument:xmlns:table:1.0" \
        xmlns:text="urn:oasis:names:tc:opendocument:xmlns:text:1.0" xmlns:number="urn:oasis:names:tc:opendocument:xmlns:datastyle:1.0" \
        xmlns:style="urn:oasis:names:tc:opendocument:xmlns:style:1.0" office:mimetype="application/vnd.oasis.opendocument.spreadsheet">
        <office:automatic-styles><number:number-style style:name="N1"><number:number number:decimal-places="99999999999" number:min-integer-digits="99999999999"/></number:number-style>
        <style:style style:name="ce1" style:family="table-cell" style:data-style-name="N1"/></office:automatic-styles>
        <office:body><office:spreadsheet><table:table table:name="S">
        <table:table-row table:number-rows-repeated="\(most)"><table:table-cell table:number-columns-repeated="\(most)"/><table:table-cell table:number-columns-repeated="\(most)"/></table:table-row>
        <table:table-row table:number-rows-repeated="\(most)"><table:table-cell/></table:table-row>
        </table:table><table:table table:name="T"><table:table-row><table:table-cell table:style-name="ce1" office:value-type="float" office:value="3"><text:p>3</text:p></table:table-cell>
        </table:table-row></table:table></office:spreadsheet></office:body></office:document>
        """)
        let book = try SpreadsheetsIO.read(sheet)
        #expect(book.sheets.count == 2)
        clean()
    }

    /// Twenty thousand groups one inside the other: the old PowerPoint format lets a file say so.
    @Test func slidesNestedWithoutEnd() {
        func record(_ type: UInt16, _ body: [UInt8], container: Bool) -> [UInt8] {
            let head: UInt16 = container ? 0xF : 0, n = UInt32(body.count)
            return [UInt8(head & 0xFF), UInt8(head >> 8), UInt8(type & 0xFF), UInt8(type >> 8)]
                + (0..<4).map { UInt8((n >> (8 * UInt32($0))) & 0xFF) } + body
        }
        func le(_ values: [UInt32]) -> [UInt8] { values.flatMap { v in (0..<4).map { UInt8((v >> (8 * UInt32($0))) & 0xFF) } } }
        // Written from the outside in: each header holds the length of all that follows.
        let depth = 20_000
        var slide: [UInt8] = []
        for level in 0..<depth { slide += record(level == 0 ? 0x03EE : 0x040C, [], container: true).prefix(4) + le([UInt32((depth - 1 - level) * 8)]) }
        let list = record(0x0FF0, record(0x03F3, le([2, 0, 0, 256, 0]), container: false), container: true)
        let document = record(0x03E8, list, container: true)
        var stream = document + slide
        let directory = UInt32(stream.count)
        stream += record(0x1772, le([1 | 2 << 20, 0, UInt32(document.count)]), container: false)
        stream += record(0x0FF5, le([256, 0, 0, directory, 1, 2, 0]), container: false)
        let reader = PPTDocumentReader(stream: stream, currentUser: nil, pictures: [])
        #expect((try? reader.convert(title: "Deep"))?.files.isEmpty == false)
    }

    /// A PDF from its objects, numbered in order, the first being the catalog.
    private static func pdf(_ objects: [String]) -> String {
        var text = "%PDF-1.7\n", offsets: [Int] = []
        for (i, body) in objects.enumerated() {
            offsets.append(text.utf8.count)
            text += "\(i + 1) 0 obj\n\(body)\nendobj\n"
        }
        let start = text.utf8.count
        text += "xref\n0 \(objects.count + 1)\n0000000000 65535 f \n" + offsets.map { String(format: "%010d 00000 n \n", $0) }.joined()
        return text + "trailer\n<< /Size \(objects.count + 1) /Root 1 0 R >>\nstartxref\n\(start)\n%%EOF\n"
    }
}
