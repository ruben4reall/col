import Foundation

/// SRT and WebVTT subtitles: SRT ↔ VTT, and either one → TXT (just the spoken lines).
/// The parser is forgiving, because subtitle files in the wild rarely follow either spec: it accepts a
/// byte-order mark, UTF-16 or Windows-1252 text, CRLF or CR line ends, missing blank lines between cues,
/// cue numbers glued to the previous cue, VTT headers, NOTE/STYLE/REGION blocks, cue identifiers and
/// settings, VTT times without hours, and comma or period before the milliseconds.
enum Subtitles {
    static var commands: [WheelCommand] {
        [
            command("vtt", "VTT", from: ["srt"], write: vtt),
            command("srt", "SRT", from: ["vtt"], write: srt),
            command("txt", "TXT", from: ["srt", "vtt"], write: plainText),
        ]
    }

    /// A Convert petal that reads subtitles and writes them back out as `id` next to the source.
    private static func command(_ id: String, _ title: String, from sources: Set<String>,
                                write: @escaping ([Cue]) -> String) -> WheelCommand {
        WheelCommand(wheel: .convert, id: id, title: title,
                     applies: { Ext.all($0, in: sources) },
                     run: { files, _, progress in
                         try files.enumerated().map { i, url in
                             let cues = try read(url)
                             let out = outputURL(for: url, ext: id)
                             try write(cues).write(to: out, atomically: true, encoding: .utf8)
                             progress(Double(i + 1) / Double(files.count))
                             return out
                         }
                     })
    }

    /// One subtitle: times in milliseconds, text lines as written (tags included).
    struct Cue: Equatable {
        var id: String?
        var start: Int
        var end: Int
        /// VTT cue settings after the end time ("align:start line:0"); empty for SRT.
        var settings = ""
        var lines: [String] = []
    }

    // MARK: Reading

    /// Reads and parses a subtitle file; throws when nothing in it looks like a cue.
    static func read(_ url: URL) throws -> [Cue] {
        guard let data = try? Data(contentsOf: url, options: .mappedIfSafe) else {
            throw ConversionError.unreadable(url.lastPathComponent)
        }
        guard data.count < 200_000_000 else {
            throw ConversionError.unsupported(tr("\(url.lastPathComponent) is too big to be a subtitle file."))
        }
        let text = decode(data)
        let cues = parse(text, vtt: Ext.of(url) == "vtt")
        guard !cues.isEmpty else {
            throw ConversionError.unsupported(tr("No subtitles found in \(url.lastPathComponent)."))
        }
        return cues
    }

    /// Text from bytes: UTF-8 (with or without BOM), UTF-16 (BOM, or guessed from zero bytes), else Windows-1252.
    /// A file that mixes UTF-8 and Windows-1252 (a line added in another editor) is read line by line,
    /// so one stray byte doesn't garble every accented letter in it.
    static func decode(_ data: Data) -> String {
        let b = [UInt8](data.prefix(4))
        var text: String?
        if b.starts(with: [0xEF, 0xBB, 0xBF]) {
            let body = data.dropFirst(3)
            text = String(data: body, encoding: .utf8) ?? decodeMixed([UInt8](body), mostlyUTF8: true)
        } else if b.starts(with: [0xFF, 0xFE]) {
            text = String(data: data.dropFirst(2), encoding: .utf16LittleEndian)
        } else if b.starts(with: [0xFE, 0xFF]) {
            text = String(data: data.dropFirst(2), encoding: .utf16BigEndian)
        } else if b.count == 4, b[1] == 0, b[3] == 0, b[0] != 0 {
            text = String(data: data, encoding: .utf16LittleEndian)
        } else if b.count == 4, b[0] == 0, b[2] == 0, b[1] != 0 {
            text = String(data: data, encoding: .utf16BigEndian)
        }
        if text == nil { text = String(data: data, encoding: .utf8) }
        var s = text ?? decodeMixed([UInt8](data))
        while s.hasPrefix("\u{FEFF}") { s.removeFirst() }
        return s
    }

    /// Bytes that aren't valid UTF-8 throughout. Lines that are valid UTF-8 are read as UTF-8, the others as
    /// Windows-1252; in a file that is mostly UTF-8 (more valid multi-byte sequences than stray bytes), only
    /// the stray bytes of a broken line are read as Windows-1252. `mostlyUTF8` overrides the count (a BOM says so).
    static func decodeMixed(_ bytes: [UInt8], mostlyUTF8: Bool? = nil) -> String {
        let utf8Wins: Bool
        if let mostlyUTF8 {
            utf8Wins = mostlyUTF8
        } else {
            var sequences = 0, stray = 0, i = 0
            while i < bytes.count {
                if bytes[i] < 0x80 { i += 1 } else if let n = utf8Length(bytes, at: i) { sequences += 1; i += n } else { stray += 1; i += 1 }
            }
            utf8Wins = sequences > stray
        }
        var out = String.UnicodeScalarView()
        var start = 0
        while start < bytes.count {
            var end = start
            while end < bytes.count, bytes[end] != 0x0A, bytes[end] != 0x0D { end += 1 }
            if end < bytes.count { end += 1 }   // the line end, which is ASCII either way
            let line = bytes[start..<end]
            if let valid = String(bytes: line, encoding: .utf8) {
                out.append(contentsOf: valid.unicodeScalars)
            } else {
                var i = start
                while i < end {
                    if utf8Wins, bytes[i] >= 0x80, let n = utf8Length(bytes, at: i), i + n <= end {
                        out.append(contentsOf: String(decoding: bytes[i..<(i + n)], as: UTF8.self).unicodeScalars)
                        i += n
                    } else {
                        out.append(cp1252(bytes[i]))
                        i += 1
                    }
                }
            }
            start = end
        }
        return String(out)
    }

    /// Length of the well-formed UTF-8 multi-byte sequence starting at `i` (2…4), or nil.
    private static func utf8Length(_ b: [UInt8], at i: Int) -> Int? {
        let n: Int, second: ClosedRange<UInt8>
        switch b[i] {
        case 0xC2...0xDF: n = 2; second = 0x80...0xBF
        case 0xE0: n = 3; second = 0xA0...0xBF
        case 0xE1...0xEC, 0xEE...0xEF: n = 3; second = 0x80...0xBF
        case 0xED: n = 3; second = 0x80...0x9F
        case 0xF0: n = 4; second = 0x90...0xBF
        case 0xF1...0xF3: n = 4; second = 0x80...0xBF
        case 0xF4: n = 4; second = 0x80...0x8F
        default: return nil
        }
        guard i + n <= b.count, second.contains(b[i + 1]) else { return nil }
        for k in 2..<n where !(0x80...0xBF).contains(b[i + k]) { return nil }
        return n
    }

    /// Windows-1252 0x80…0x9F; the five bytes it leaves undefined become U+FFFD instead of failing the file.
    private static let cp1252High: [UInt32] = [
        0x20AC, 0xFFFD, 0x201A, 0x0192, 0x201E, 0x2026, 0x2020, 0x2021, 0x02C6, 0x2030, 0x0160, 0x2039, 0x0152, 0xFFFD, 0x017D, 0xFFFD,
        0xFFFD, 0x2018, 0x2019, 0x201C, 0x201D, 0x2022, 0x2013, 0x2014, 0x02DC, 0x2122, 0x0161, 0x203A, 0x0153, 0xFFFD, 0x017E, 0x0178,
    ]

    private static func cp1252(_ byte: UInt8) -> Unicode.Scalar {
        guard (0x80...0x9F).contains(byte) else { return Unicode.Scalar(byte) }   // ASCII and Latin-1 match
        return Unicode.Scalar(cp1252High[Int(byte) - 0x80]) ?? "\u{FFFD}"
    }

    /// Parses SRT or VTT. `vtt` turns on WebVTT's header and NOTE/STYLE/REGION blocks and
    /// lets any line before a timing line be a cue identifier (in SRT only a number can be).
    static func parse(_ text: String, vtt vttHint: Bool) -> [Cue] {
        let normalized = text.replacingOccurrences(of: "\r\n", with: "\n").replacingOccurrences(of: "\r", with: "\n")
        let lines = normalized.split(separator: "\n", omittingEmptySubsequences: false)
        let isVTT = vttHint || normalized.trimmingCharacters(in: .whitespacesAndNewlines).hasPrefix("WEBVTT")

        var cues: [Cue] = []
        var current: Cue?          // the cue whose text is being read
        var pending: [String] = [] // lines after a blank line that aren't in a cue (yet)
        var skippingBlock = false  // inside the VTT header or a NOTE/STYLE/REGION block

        /// Lines that turned out not to start a cue: in broken files they're text that a stray blank
        /// line cut off from the cue before, so they go there. (Junk before the first cue is dropped.)
        func flushPending() {
            if !pending.isEmpty, !cues.isEmpty { cues[cues.count - 1].lines += pending }
            pending.removeAll()
        }
        func closeCurrent() {
            if let c = current { cues.append(c) }
            current = nil
        }

        /// The identifier line before a timing line, taken out of the text it was read into.
        func takeCueID() -> String? {
            var id: String?
            if let last = pending.last {
                if isVTT || isInteger(last) { id = last; pending.removeLast() }
                flushPending()
            } else if var c = current, let last = c.lines.last, isInteger(last),
                      c.lines.count >= 2 || Int(last) == (c.id.flatMap { Int($0) } ?? -9) + 1 {
                // A cue number glued to the previous cue's text: the blank line before it is missing.
                c.lines.removeLast()
                id = last
                current = c
            }
            return id
        }

        for (index, raw) in lines.enumerated() {
            let line = raw.trimmingCharacters(in: .whitespaces)
            if index == 0, isVTT, line.hasPrefix("WEBVTT") { skippingBlock = true; continue }

            if line.contains(">"), let timing = parseTiming(line) {
                let id = takeCueID()
                closeCurrent()
                skippingBlock = false
                current = Cue(id: id, start: timing.start, end: timing.end, settings: timing.settings)
                continue
            }
            if looksLikeTiming(line) {
                // A timing line that can't be read ("00:00:03 --> soon"): skip that cue, rather than show the
                // timestamp as dialogue or add the cue's text to the one before.
                _ = takeCueID()
                closeCurrent()
                skippingBlock = true
                continue
            }
            if skippingBlock {
                if line.isEmpty { skippingBlock = false }
                continue
            }
            if line.isEmpty {
                closeCurrent()
                flushPending()
                continue
            }
            if current != nil {
                current!.lines.append(line)
                continue
            }
            if isVTT, pending.isEmpty, isBlockStart(line) {
                skippingBlock = true
                continue
            }
            pending.append(line)
        }
        closeCurrent()
        flushPending()
        return cues
    }

    /// A line meant as a timing line, even if it can't be read: a time-like start ("00:00:03:50 -->").
    private static func looksLikeTiming(_ line: String) -> Bool {
        guard let arrow = line.range(of: "-->") else { return false }
        let left = line[..<arrow.lowerBound]
        return left.first?.isASCII == true && left.first?.isNumber == true && left.contains(":")
            && left.allSatisfy { $0.isASCII && ($0.isNumber || ":.,; \t".contains($0)) }
    }

    private static func isInteger(_ s: String) -> Bool {
        !s.isEmpty && s.count < 10 && s.allSatisfy { $0.isASCII && $0.isNumber }
    }

    private static func isBlockStart(_ line: String) -> Bool {
        for word in ["NOTE", "STYLE", "REGION"] where line == word || line.hasPrefix(word + " ") || line.hasPrefix(word + "\t") {
            return true
        }
        return false
    }

    /// "00:01:02,500 --> 00:01:04,000 align:start" → times in ms plus the settings. Parsed by hand:
    /// it runs once per cue, and a 50,000-cue file shouldn't wait on regular expressions.
    static func parseTiming(_ line: String) -> (start: Int, end: Int, settings: String)? {
        guard let arrow = line.range(of: "->") else { return nil }
        var left = line[..<arrow.lowerBound]
        if left.hasSuffix("-") { left = left.dropLast() }
        let right = line[arrow.upperBound...].drop { $0 == " " || $0 == "\t" }
        let endToken = right.prefix { !$0.isWhitespace }
        let settings = right.dropFirst(endToken.count)   // starts with whitespace, so "00:02.000x" fails below
        guard let start = milliseconds(left.trimmingCharacters(in: .whitespaces)),
              let end = milliseconds(String(endToken)) else { return nil }
        return (start, end, settings.trimmingCharacters(in: .whitespaces))
    }

    /// "[h:]mm:ss[.,fff]" → milliseconds. Hours are optional (VTT); the fraction may have 1–3 digits.
    static func milliseconds(_ s: String) -> Int? {
        func number(_ part: Substring, maxDigits: Int) -> Int? {
            guard !part.isEmpty, part.count <= maxDigits, part.allSatisfy({ $0.isASCII && $0.isNumber }) else { return nil }
            return Int(part)
        }
        var main = Substring(s)
        var ms = 0
        var parts: [Substring]
        if let sep = s.lastIndex(where: { $0 == "," || $0 == "." }) {
            main = s[..<sep]
            let frac = s[s.index(after: sep)...]
            guard let f = number(frac, maxDigits: 3) else { return nil }
            ms = f * [100, 10, 1][frac.count - 1]
            parts = main.split(separator: ":", omittingEmptySubsequences: false)
        } else {
            parts = main.split(separator: ":", omittingEmptySubsequences: false)
            // "00:00:03:500": a colon typed for the comma. (Three digits, so not a frame number.)
            if parts.count == 4, parts[3].count == 3, let f = number(parts[3], maxDigits: 3) {
                ms = f
                parts.removeLast()
            }
        }
        guard parts.count == 2 || parts.count == 3 else { return nil }
        let h = parts.count == 3 ? number(parts[0], maxDigits: 6) : 0
        guard let h, let m = number(parts[parts.count - 2], maxDigits: 2), let sec = number(parts[parts.count - 1], maxDigits: 2)
        else { return nil }
        return ((h * 60 + m) * 60 + sec) * 1000 + ms
    }

    // MARK: Writing

    /// "01:02:03,004" (SRT, comma) or "01:02:03.004" (VTT, period). VTT output always includes hours.
    static func time(_ ms: Int, separator: Character) -> String {
        let t = max(0, ms)
        return String(format: "%02d:%02d:%02d", t / 3_600_000, t / 60_000 % 60, t / 1000 % 60)
            + String(separator) + String(format: "%03d", t % 1000)
    }

    static func srt(_ cues: [Cue]) -> String {
        var out = ""
        var n = 0
        for cue in cues {
            var text = cue.lines.map(srtLine).filter { !$0.isEmpty }
            guard !text.isEmpty else { continue }
            // SRT has no cue settings; players read {\an8} as "at the top" (vtt() maps it back to line:0).
            if isTopLine(cue.settings) || cue.lines.first?.range(of: #"\{\\an[789]\}"#, options: .regularExpression) != nil {
                text[0] = "{\\an8}" + text[0]
            }
            n += 1
            out += "\(n)\n\(time(cue.start, separator: ",")) --> \(time(cue.end, separator: ","))\n"
            out += text.joined(separator: "\n") + "\n\n"
        }
        return out
    }

    /// Whether VTT cue settings put the cue at the top of the picture: "line:0" (or another small line
    /// number, counted from the top) or a line position under 50%, with or without an alignment (",start").
    static func isTopLine(_ settings: String) -> Bool {
        for token in settings.split(whereSeparator: { $0 == " " || $0 == "\t" }) where token.hasPrefix("line:") {
            let value = token.dropFirst(5).prefix { $0 != "," }
            if value.hasSuffix("%") { return Double(value.dropLast()).map { $0 < 50 } ?? false }
            if let n = Int(value) { return (0...4).contains(n) }
        }
        return false
    }

    static func vtt(_ cues: [Cue]) -> String {
        var out = "WEBVTT\n\n"
        for cue in cues {
            var settings = ""
            // {\an7}…{\an9} put an SRT subtitle at the top of the picture.
            if cue.lines.first?.range(of: #"\{\\an[789]\}"#, options: .regularExpression) != nil { settings = " line:0" }
            let text = cue.lines.map(vttLine).filter { !$0.isEmpty }
            guard !text.isEmpty else { continue }
            if let id = cue.id, !id.contains("-->") { out += id + "\n" }
            out += "\(time(cue.start, separator: ".")) --> \(time(cue.end, separator: "."))\(settings)\n"
            out += text.joined(separator: "\n") + "\n\n"
        }
        return out
    }

    /// Only the spoken lines: no numbers, timings or tags, and a line repeated by the next cue
    /// (as rolling captions do) appears once.
    static func plainText(_ cues: [Cue]) -> String {
        var out: [String] = []
        for cue in cues {
            for line in cue.lines {
                let clean = spoken(line)
                if clean.isEmpty || clean == out.last { continue }
                out.append(clean)
            }
        }
        return out.isEmpty ? "" : out.joined(separator: "\n") + "\n"
    }

    // MARK: Cue text

    /// A piece of cue text: a markup tag or plain text.
    private enum Piece { case tag(String), text(String) }

    /// Splits text into tags ("<i>", "</c>", "<v Bob>", "<00:01.000>") and the text between them.
    /// A "<" that doesn't open a tag ("a < b") stays text.
    private static func pieces(_ line: String) -> [Piece] {
        guard line.contains("<") else { return [.text(line)] }
        var result: [Piece] = []
        var rest = Substring(line)
        while let r = rest.firstMatch(of: #/<(?:/?[A-Za-z][^<>]*|\d[\d:.]*)>/#) {
            if r.range.lowerBound > rest.startIndex { result.append(.text(String(rest[..<r.range.lowerBound]))) }
            result.append(.tag(String(r.output)))
            rest = rest[r.range.upperBound...]
        }
        if !rest.isEmpty { result.append(.text(String(rest))) }
        return result
    }

    /// The tag's name, lower-cased, without "/" or classes: "</c.yellow>" → "c".
    private static func tagName(_ tag: String) -> String {
        var t = tag.dropFirst().dropLast()
        if t.hasPrefix("/") { t = t.dropFirst() }
        let name = t.prefix { $0.isLetter }
        return name.lowercased()
    }

    /// Removes ASS/SSA override blocks ("{\an8}", "{\i1}") and turns their "\N" line breaks into spaces.
    private static func withoutOverrides(_ line: String) -> String {
        guard line.contains("\\") else { return line }
        return line.replacingOccurrences(of: #"\{\\[^}]*\}"#, with: "", options: .regularExpression)
            .replacingOccurrences(of: "\\N", with: " ").replacingOccurrences(of: "\\n", with: " ")
    }

    /// Drops ruby annotations (<rt>…</rt>), which are pronunciation hints rather than spoken text.
    private static func withoutRuby(_ line: String) -> String {
        guard line.range(of: "<rt", options: .caseInsensitive) != nil else { return line }
        return line.replacingOccurrences(of: #"<rt(?:\.[^>]*)?>.*?</rt>"#, with: "", options: [.regularExpression, .caseInsensitive])
    }

    private static let keptStyles: Set<String> = ["i", "b", "u"]

    /// Normalizes a style tag both formats share ("<i.loud>" → "<i>"), or nil for any other tag.
    private static func keptStyle(_ tag: String) -> String? {
        let name = tagName(tag)
        guard keptStyles.contains(name) else { return nil }
        return tag.hasPrefix("</") ? "</\(name)>" : "<\(name)>"
    }

    /// SRT text: italic, bold and underline survive; other VTT markup goes; entities become characters.
    private static func srtLine(_ line: String) -> String {
        pieces(withoutRuby(withoutOverrides(line))).map { piece -> String in
            switch piece {
            case .tag(let t): return keptStyle(t) ?? ""
            case .text(let s): return decodeEntities(s)
            }
        }.joined().trimmingCharacters(in: .whitespaces)
    }

    /// VTT text: italic, bold and underline survive (SRT's <font> doesn't exist in VTT); & and < are escaped,
    /// and "-->" (not allowed in a cue) is broken up.
    private static func vttLine(_ line: String) -> String {
        pieces(withoutOverrides(line)).map { piece -> String in
            switch piece {
            case .tag(let t): return keptStyle(t) ?? ""
            case .text(let s):
                return decodeEntities(s).replacingOccurrences(of: "&", with: "&amp;")
                    .replacingOccurrences(of: "<", with: "&lt;").replacingOccurrences(of: "-->", with: "--&gt;")
            }
        }.joined().trimmingCharacters(in: .whitespaces)
    }

    /// Plain words: every tag, override and annotation removed, entities decoded, spaces collapsed.
    static func spoken(_ line: String) -> String {
        let text = pieces(withoutRuby(withoutOverrides(line))).map { piece -> String in
            if case .text(let s) = piece { return decodeEntities(s) }
            return ""
        }.joined()
        let collapsed = text.replacingOccurrences(of: "\u{00A0}", with: " ").split(whereSeparator: { $0 == " " || $0 == "\t" })
        return collapsed.joined(separator: " ")
    }

    private static let entities: [String: String] = [
        "amp": "&", "lt": "<", "gt": ">", "quot": "\"", "apos": "'", "nbsp": "\u{00A0}",
        "lrm": "\u{200E}", "rlm": "\u{200F}",
    ]

    static func decodeEntities(_ s: String) -> String {
        guard s.contains("&") else { return s }
        var out = ""
        var rest = Substring(s)
        while let r = rest.firstMatch(of: #/&(#[0-9]{1,7}|#[xX][0-9a-fA-F]{1,6}|[a-zA-Z]{2,6});/#) {
            out += rest[..<r.range.lowerBound]
            let name = String(r.output.1)
            var replacement: String?
            if name.hasPrefix("#x") || name.hasPrefix("#X") {
                replacement = UInt32(name.dropFirst(2), radix: 16).flatMap(Unicode.Scalar.init).map { String($0) }
            } else if name.hasPrefix("#") {
                replacement = UInt32(name.dropFirst()).flatMap(Unicode.Scalar.init).map { String($0) }
            } else {
                replacement = entities[name]
            }
            out += replacement ?? String(r.output.0)
            rest = rest[r.range.upperBound...]
        }
        out += rest
        return out
    }
}
