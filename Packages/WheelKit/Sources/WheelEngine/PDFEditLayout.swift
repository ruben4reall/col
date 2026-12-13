import CoreGraphics
import Foundation

// Where a line sits: the table borders around it (its cell), whether it is set to the left, centred or to the right,
// and so where longer or shorter text in its place starts. The builder (what is saved) and the inline editor (what
// you see while typing) ask the same question here, so they agree.

/// How a line is set in its cell or column.
enum PDFTextAlignment: String { case left, centre, right }

/// Straight horizontal and vertical lines drawn on a page, such as table borders, in page space. Pieces that continue
/// one another (a border drawn row by row, or dotted) are one rule.
struct PDFPageRules {
    /// A rule across an axis: where it crosses (`at`), how far it runs (`lo`…`hi`) and half its thickness.
    struct Rule {
        var at: Double
        var lo: Double
        var hi: Double
        var half: Double
    }

    private(set) var vertical: [Rule] = []
    private(set) var horizontal: [Rule] = []
    var isEmpty: Bool { vertical.isEmpty && horizontal.isEmpty }

    /// A drawing with more straight sides than this isn't a table; the rest are left out.
    static let maxRules = 40_000
    /// Thicker than this it's a bar or a filled box, not a border.
    static let maxThickness = 4.0

    mutating func add(from a: CGPoint, to b: CGPoint, width: Double) {
        guard vertical.count + horizontal.count < Self.maxRules, width <= Self.maxThickness,
              [a.x, a.y, b.x, b.y].allSatisfy({ $0.isFinite && abs($0) < 1e6 }) else { return }
        let dx = abs(a.x - b.x), dy = abs(a.y - b.y)
        if dx < 0.05, dy > 0.05 {
            vertical.append(Rule(at: Double(a.x + b.x) / 2, lo: Double(min(a.y, b.y)), hi: Double(max(a.y, b.y)), half: width / 2))
        } else if dy < 0.05, dx > 0.05 {
            horizontal.append(Rule(at: Double(a.y + b.y) / 2, lo: Double(min(a.x, b.x)), hi: Double(max(a.x, b.x)), half: width / 2))
        }
    }

    /// A filled rectangle thin enough to be a border.
    mutating func add(filled r: CGRect) {
        let w = Double(r.width), h = Double(r.height)
        if w <= Self.maxThickness, w < h {
            add(from: CGPoint(x: r.midX, y: r.minY), to: CGPoint(x: r.midX, y: r.maxY), width: w)
        } else if h <= Self.maxThickness, h < w {
            add(from: CGPoint(x: r.minX, y: r.midY), to: CGPoint(x: r.maxX, y: r.midY), width: h)
        }
    }

    /// Joins the pieces and sorts the rules by where they cross.
    mutating func finish() {
        vertical = Self.merged(vertical)
        horizontal = Self.merged(horizontal)
    }

    private static func merged(_ list: [Rule]) -> [Rule] {
        var out: [Rule] = []
        for (_, group) in Dictionary(grouping: list, by: { Int(($0.at * 2).rounded()) }) {
            var current: Rule?
            for r in group.sorted(by: { $0.lo < $1.lo }) {
                if var c = current, r.lo <= c.hi + 2.5 {
                    c.hi = max(c.hi, r.hi)
                    c.half = max(c.half, r.half)
                    current = c
                } else {
                    if let c = current { out.append(c) }
                    current = r
                }
            }
            if let c = current { out.append(c) }
        }
        return out.sorted { $0.at < $1.at }
    }

    /// The rules across `direction`, along it (`at` grows with the direction) and across it (`lo`…`hi` grow upwards).
    /// Empty for text that isn't horizontal or vertical on the page.
    private func across(_ d: CGVector) -> (list: [Rule], sign: Double, flip: Double)? {
        if abs(d.dy) < 0.001 { return (vertical, d.dx > 0 ? 1 : -1, d.dx > 0 ? 1 : -1) }
        if abs(d.dx) < 0.001 { return (horizontal, d.dy > 0 ? 1 : -1, d.dy > 0 ? -1 : 1) }
        return nil
    }

    /// The rule stands beside the letters of a line on `baseline`: it covers them from the baseline to above their
    /// middle, and is longer than a letter is tall.
    private func beside(_ r: Rule, _ flip: Double, _ baseline: Double, _ size: Double) -> Bool {
        let a = r.lo * flip, b = r.hi * flip
        return min(a, b) <= baseline + 0.1 * size && max(a, b) >= baseline + 0.6 * size && r.hi - r.lo >= 0.8 * size
    }

    /// A rule stands between two points along a line.
    func crosses(direction d: CGVector, baseline: Double, size: Double, from: Double, to: Double, slack: Double = 0.5) -> Bool {
        guard from <= to, let (list, sign, flip) = across(d), !list.isEmpty else { return false }
        let a = min(from * sign, to * sign) - slack, b = max(from * sign, to * sign) + slack
        var i = Self.lowerBound(list, a)
        while i < list.count, list[i].at <= b {
            if beside(list[i], flip, baseline, size) { return true }
            i += 1
        }
        return false
    }

    /// A rule along the lines lies between two baselines (`t0` and `t1`, across the direction) where the text at `s` is.
    func separates(direction d: CGVector, at s: Double, from t0: Double, to t1: Double) -> Bool {
        let list = abs(d.dy) < 0.001 ? horizontal : abs(d.dx) < 0.001 ? vertical : []
        guard !list.isEmpty else { return false }
        // Across the direction: up is (−dy, dx). Along it: the coordinate the rule runs in.
        let up = abs(d.dy) < 0.001 ? (d.dx > 0 ? 1.0 : -1) : (d.dy > 0 ? -1.0 : 1)
        let sign = abs(d.dy) < 0.001 ? (d.dx > 0 ? 1.0 : -1) : (d.dy > 0 ? 1.0 : -1)
        let a = min(t0 * up, t1 * up), b = max(t0 * up, t1 * up), x = s * sign
        var i = Self.lowerBound(list, a)
        while i < list.count, list[i].at <= b {
            if list[i].lo <= x, list[i].hi >= x { return true }
            i += 1
        }
        return false
    }

    /// The inner sides of the rules nearest to text that runs from `s0` to `s1` along a line: its cell.
    func cell(direction d: CGVector, baseline: Double, size: Double, from s0: Double, to s1: Double) -> (lo: Double?, hi: Double?) {
        guard let (list, sign, flip) = across(d), !list.isEmpty else { return (nil, nil) }
        // Text that already touches or just crosses its border still belongs to that cell.
        let tolerance = min(0.2 * size, (s1 - s0) / 3)
        // Rules the words themselves cross are a grid or a drawing behind them, not a cell's sides.
        if s1 - s0 > 0.8 * size, crosses(direction: d, baseline: baseline, size: size, from: s0 + 0.3 * size, to: s1 - 0.3 * size, slack: 0) { return (nil, nil) }
        func below(_ v: Double) -> Double? {
            var i = Self.lowerBound(list, v + 1e-9) - 1
            while i >= 0 { if beside(list[i], flip, baseline, size) { return list[i].at + list[i].half }; i -= 1 }
            return nil
        }
        func above(_ v: Double) -> Double? {
            var i = Self.lowerBound(list, v)
            while i < list.count { if beside(list[i], flip, baseline, size) { return list[i].at - list[i].half }; i += 1 }
            return nil
        }
        if sign > 0 { return (below(s0 + tolerance), above(s1 - tolerance)) }
        return (above(-s0 - tolerance).map { -$0 }, below(-s1 + tolerance).map { -$0 })
    }

    private static func lowerBound(_ list: [Rule], _ v: Double) -> Int {
        var lo = 0, hi = list.count
        while lo < hi {
            let mid = (lo + hi) / 2
            if list[mid].at < v { lo = mid + 1 } else { hi = mid }
        }
        return lo
    }
}

/// Where a line (or a part of one) sits along its baseline, in page points along its direction.
struct PDFLinePlacement {
    var alignment: PDFTextAlignment
    /// The text's own start and end.
    var start: Double
    var end: Double
    /// The room around it: its cell's inner sides, or the text beside it. Nil where nothing bounds it.
    var lo: Double?
    var hi: Double?
    /// The space kept from the room's sides when text is moved to stay inside.
    var margin: Double

    /// Where text `width` wide starts: its right edge, centre or left edge stays, and it stays inside its room when
    /// it fits there (it is never pushed further in than the text it replaces was).
    func start(forWidth width: Double) -> Double {
        var x: Double
        switch alignment {
        case .left: x = start
        case .centre: x = (start + end - width) / 2
        case .right: x = end - width
        }
        let a = lo.map { min($0 + margin, start) } ?? -.infinity, b = hi.map { max($0 - margin, end) } ?? .infinity
        if width <= b - a { x = min(max(x, a), b - width) }
        return x
    }
}

/// A part of a line that a wide gap sets apart from the rest (most lines are one part), along the line's direction.
struct PDFLinePart {
    let start: Double
    let end: Double
    let text: String
}

extension PDFPageContent {
    /// The line can be drawn the same way again elsewhere on the page: filled, in a plain colour, in a font the page
    /// names, not in a form, with nothing around it that can't be repeated.
    func canRedraw(_ line: PDFTextLine) -> Bool {
        guard !streams[line.stream].isForm, let fonts = file.resolve(page.resources["Font"])?.dict else { return false }
        return line.runs.allSatisfy { k in
            let r = runs[k]
            return r.renderMode == 0 && r.fillIsDevice && r.repeatable && [1, 3, 4].contains(r.fill.count) && !r.fontFromGState && fonts[r.fontName] != nil
        }
    }

    /// A line's position along its direction and across it.
    private struct Frame {
        let dir: CGVector
        let up: CGVector
        init(_ d: CGVector) { dir = d; up = CGVector(dx: -d.dy, dy: d.dx) }
        func along(_ p: CGPoint) -> Double { p.x * dir.dx + p.y * dir.dy }
        func across(_ p: CGPoint) -> Double { p.x * up.dx + p.y * up.dy }
    }

    /// Parts of a line further apart than this are set apart, not words of one text: a change in one leaves the others
    /// where they are. At least an em, and clearly more than the line's own gaps (loosely justified words).
    func wideGap(_ line: PDFTextLine) -> Double {
        let f = Frame(line.direction)
        let size = line.pointSize
        var gaps: [Double] = []
        var reach: Double?, pen = 0.0
        for r in line.runs {
            let run = runs[r]
            let g = run.glyphs
            func along(_ x: Double) -> Double { f.along(CGPoint(x: x, y: run.rise).applying(run.trm)) }
            for k in g.indices {
                if k == 0 || g[k].element != g[k - 1].element, let e = reach {
                    let gap = along(g[k].x0) - (k > 0 || run.followsOn ? max(e, pen) : e)
                    if gap > 0.15 * size { gaps.append(gap) }
                }
                pen = along(g[k].x0 + g[k].advance)
                if !g[k].isSpace, !g[k].text.allSatisfy(\.isWhitespace) { reach = max(reach ?? -.infinity, along(g[k].x0 + g[k].width)) }
            }
        }
        guard gaps.count >= 3 else { return size }
        gaps.sort()
        return max(size, 2.2 * gaps[gaps.count / 2])
    }

    /// The widest space between two visible characters of a line, spaces included.
    private func widestGap(_ line: PDFTextLine, from s0: Double, to s1: Double) -> Double {
        let f = Frame(line.direction)
        var reach: Double?, widest = 0.0
        for r in line.runs {
            let run = runs[r]
            for g in run.glyphs where !g.isSpace && !g.text.allSatisfy(\.isWhitespace) {
                let a = f.along(CGPoint(x: g.x0, y: run.rise).applying(run.trm)), b = f.along(CGPoint(x: g.x0 + g.width, y: run.rise).applying(run.trm))
                guard b > s0 - 0.01, a < s1 + 0.01 else { continue }
                if let reach { widest = max(widest, a - reach) }
                reach = max(reach ?? b, b)
            }
        }
        return widest
    }

    /// A row of dots (or the like) that leads to what follows it: a contents line's title can't move its page number.
    static func isLeader(_ text: String) -> Bool {
        let t = text.filter { !$0.isWhitespace }
        return t.count >= 4 && t.allSatisfy { ".·․‥…_-–‧•".contains($0) }
    }

    func hasWideGaps(_ line: PDFTextLine) -> Bool { parts(of: line).count > 1 }

    /// The line's parts: its runs, and the strings of one run that wide kerning keeps apart.
    func parts(of line: PDFTextLine) -> [PDFLinePart] {
        if let p = lineParts[line.index] { return p }
        let f = Frame(line.direction)
        let wide = wideGap(line)
        var out: [PDFLinePart] = []
        var start = 0.0, text = ""
        var reach: Double?, pen = 0.0
        var leads = false, inked = false
        for r in line.runs {
            let run = runs[r]
            let g = run.glyphs
            func along(_ x: Double) -> Double { f.along(CGPoint(x: x, y: run.rise).applying(run.trm)) }
            let leader = !run.followsOn && Self.isLeader(run.text)
            for k in g.indices {
                if k == 0 || g[k].element != g[k - 1].element {
                    let s = along(g[k].x0)
                    let part = k == 0 && (leader || leads)
                    if k == 0 { leads = leader }
                    // Spaces count where the text just goes on; where it's placed, the gap is from the last word.
                    if let e = reach, s - (k > 0 || run.followsOn ? max(e, pen) : e) > wide || part {
                        out.append(PDFLinePart(start: start, end: e, text: text))
                        text = ""
                        reach = nil
                        inked = false
                    }
                    if reach == nil { start = s; reach = s }
                }
                text += g[k].text
                pen = along(g[k].x0 + g[k].advance)
                if !g[k].isSpace, !g[k].text.allSatisfy(\.isWhitespace) { reach = max(reach ?? -.infinity, along(g[k].x0 + g[k].width)); inked = true }
                else if !inked { reach = max(reach ?? -.infinity, along(g[k].x0 + g[k].advance)) }        // an indent of spaces
            }
        }
        if let e = reach { out.append(PDFLinePart(start: start, end: e, text: text)) }
        lineParts[line.index] = out
        return out
    }

    /// How a line is set, and the room it has. Worked out from the page as it was opened.
    func placement(of line: PDFTextLine) -> PDFLinePlacement {
        if let p = placements[line.index] { return p }
        let f = Frame(line.direction)
        let p = placement(of: line, from: f.along(line.quad[0]), to: f.along(line.quad[1]), text: line.text)
        placements[line.index] = p
        return p
    }

    /// The same for the part of `line` from `s0` to `s1`; `before` and `after` are the line's own text beside it.
    func placement(of line: PDFTextLine, from s0: Double, to s1: Double, text: String, before: Double? = nil, after: Double? = nil) -> PDFLinePlacement {
        let f = Frame(line.direction)
        let size = max(0.1, line.pointSize)
        let base = f.across(line.origin)
        let cell = room(of: line, from: s0, to: s1)
        // Text beside it on the same baseline.
        var prev = before, next = after
        for o in lines where o.index != line.index && !o.hidden {
            guard o.direction.dx * line.direction.dx + o.direction.dy * line.direction.dy > 0.999,
                  abs(f.across(o.origin) - base) < 0.35 * size else { continue }
            let a = f.along(o.quad[0]), b = f.along(o.quad[1])
            if b <= s0 + 0.1 * size { prev = max(prev ?? b, b) }
            if a >= s1 - 0.1 * size { next = min(next ?? a, a) }
        }
        let gap = 0.25 * size
        let left = [cell.lo, prev.map { $0 + gap }].compactMap { $0 }.max()
        let right = [cell.hi, next.map { $0 - gap }].compactMap { $0 }.min()
        let alignment = alignment(of: line, from: s0, to: s1, text: text, cell: cell)
        // Where there's no cell, text set to the left only grows to the right, as it always has.
        let bounded = (cell.lo != nil && cell.hi != nil) || alignment != .left
        let margin = max(0, min(0.15 * size, cell.lo.map { s0 - $0 } ?? .infinity, cell.hi.map { $0 - s1 } ?? .infinity))
        return PDFLinePlacement(alignment: alignment, start: s0, end: s1, lo: bounded ? left : nil, hi: bounded ? right : nil, margin: margin)
    }

    /// The sides of the cell around a line: ruled borders, else the box it is clipped to when that is about a cell's
    /// size (spreadsheets clip each cell's text to its cell, borders or not).
    private func room(of line: PDFTextLine, from s0: Double, to s1: Double) -> (lo: Double?, hi: Double?) {
        let f = Frame(line.direction)
        let size = max(0.1, line.pointSize)
        var r = rules.cell(direction: line.direction, baseline: f.across(line.origin), size: size, from: s0, to: s1)
        guard r.lo == nil || r.hi == nil, let clip = line.runs.first.flatMap({ runs[$0].clip }) else { return r }
        let c = [CGPoint(x: clip.minX, y: clip.minY), CGPoint(x: clip.maxX, y: clip.maxY)].map(f.along)
        let lo = c.min()!, hi = c.max()!
        let page = [CGPoint(x: self.page.cropBox.minX, y: self.page.cropBox.minY), CGPoint(x: self.page.cropBox.maxX, y: self.page.cropBox.maxY)].map(f.along)
        // A box fitted tightly to the text says nothing about the cell.
        guard hi - lo < 0.6 * abs(page[1] - page[0]), lo <= s0 + 0.2 * size, hi >= s1 - 0.2 * size, (hi - lo) - (s1 - s0) > 0.3 * size else { return r }
        if r.lo == nil { r.lo = lo }
        if r.hi == nil { r.hi = hi }
        return r
    }

    /// Digits with their separators, signs, currency or a short unit: "8 632.79", "−1,024 ₽", "15 %".
    static func isNumeric(_ t: String) -> Bool {
        let digits = t.filter(\.isNumber).count, letters = t.filter(\.isLetter).count
        return digits > 0 && letters <= min(3, digits)
    }

    /// Left, centre or right. Numbers go by the numbers of their column, words by the paragraph or the column they are
    /// in; on their own, by where they sit between their cell's borders, or in the middle of the page. Anything unclear
    /// is left: text wrongly taken for right or centred would slide out of its paragraph when it's edited.
    private func alignment(of line: PDFTextLine, from s0: Double, to s1: Double, text: String, cell: (lo: Double?, hi: Double?)) -> PDFTextAlignment {
        let f = Frame(line.direction)
        let size = max(0.1, line.pointSize)
        let base = f.across(line.origin)
        let numeric = Self.isNumeric(text)
        let tolerance = max(0.3, 0.035 * size)
        // A contents line ends where its page number does, however it is set.
        if !numeric, text.contains("....") || text.contains(". . . ") || text.contains("……") { return .left }
        // Nor a line whose ends are spread apart by its own spaces (a running head).
        if widestGap(line, from: s0, to: s1) > 2 * size { return .left }
        struct Peer { let t: Double; let a: Double; let b: Double; let numeric: Bool }
        var peers: [Peer] = []
        for o in lines where o.index != line.index && !o.hidden {
            guard o.direction.dx * line.direction.dx + o.direction.dy * line.direction.dy > 0.999,
                  o.pointSize > 0.75 * size, o.pointSize < 1.34 * size else { continue }
            let t = f.across(o.origin) - base
            guard abs(t) > 0.5 * size, abs(t) < 60 * size else { continue }
            for part in parts(of: o) {
                if let lo = cell.lo, let hi = cell.hi {
                    let c = room(of: o, from: part.start, to: part.end)
                    guard let l = c.lo, let h = c.hi, abs(l - lo) < 1.5, abs(h - hi) < 1.5 else { continue }
                } else {
                    guard part.end > s0 - size, part.start < s1 + size else { continue }
                }
                peers.append(Peer(t: t, a: part.start, b: part.end, numeric: Self.isNumeric(part.text)))
            }
        }
        let above = peers.filter { $0.t > 0 }.sorted { $0.t < $1.t }, below = peers.filter { $0.t < 0 }.sorted { $0.t > $1.t }
        // The nearest few on each side: a column, not the whole page.
        let near = Array(above.prefix(12)) + Array(below.prefix(12))
        func sameLeft(_ p: Peer) -> Bool { abs(p.a - s0) <= tolerance }
        func sameRight(_ p: Peer) -> Bool { abs(p.b - s1) <= tolerance }
        func sameMiddle(_ p: Peer) -> Bool { abs((p.a + p.b) - (s0 + s1)) / 2 <= tolerance }
        /// Peers that share one edge (or the middle), not both: text as wide as this one says nothing.
        func votes(_ list: [Peer]) -> (left: Int, right: Int, centre: Int) {
            (list.filter { sameLeft($0) && !sameRight($0) }.count, list.filter { sameRight($0) && !sameLeft($0) }.count,
             list.filter { sameMiddle($0) && !sameLeft($0) && !sameRight($0) }.count)
        }
        var inCell: (left: Double, right: Double)?
        if let lo = cell.lo, let hi = cell.hi { inCell = (s0 - lo, hi - s1) }
        func centredInCell(_ c: (left: Double, right: Double)) -> Bool { abs(c.left - c.right) <= max(0.75, 0.07 * size) }

        if numeric {
            let v = votes(near.filter(\.numeric))
            if v.right > 0, v.right >= v.left, v.right > v.centre { return .right }
            if v.left > 0, v.left > v.right, v.left >= v.centre { return .left }
            if v.centre > 0, v.centre > v.left, v.centre > v.right { return inCell == nil && v.centre < 2 ? .left : .centre }
            guard let c = inCell else { return .left }
            if centredInCell(c) { return .centre }
            return c.right < c.left ? .right : .left
        }

        // The lines right above and below, one under the other: a paragraph, or words wrapped in a cell.
        func adjoining(_ list: [Peer]) -> [Peer] {
            var out: [Peer] = []
            var last = 0.0
            for p in list where p.a < s1 && p.b > s0 {
                guard abs(p.t - last) <= 1.75 * size else { break }
                if abs(p.t - last) < 0.5 * size { continue }
                let middle = (max(p.a, s0) + min(p.b, s1)) / 2
                if rules.separates(direction: line.direction, at: middle, from: base + last, to: base + p.t) { break }
                out.append(p)
                last = p.t
                if out.count == 12 { break }
            }
            return out
        }
        let group = adjoining(above) + adjoining(below)
        if !group.isEmpty {
            let l = group.filter(sameLeft).count, r = group.filter(sameRight).count, m = group.filter(sameMiddle).count
            // Its edges shared with most of it, and not the other edge: ragged text set that way. A block whose lines
            // start together (some of them indented, or their last one short) is set to the left, justified or not.
            let others = group.filter { p in group.contains { $0.t != p.t && abs($0.a - p.a) <= tolerance } }.count
            if l > 0 || others * 2 > group.count { return .left }
            if m == group.count, r == 0 { return .centre }
            if r == group.count, r >= 2 || inCell.map({ $0.right < $0.left }) == true { return .right }
            return .left
        }

        // On its own: a heading, a label, a cell's one line.
        let v = votes(near)
        if let c = inCell {
            if centredInCell(c) {
                // Words that fill their cell are in its middle however they are set: the rest of the column says which.
                let fills = max(c.left, c.right) < 0.6 * size
                return fills && v.left > 0 ? .left : .centre
            }
            if v.left > 0, v.left >= v.right { return .left }
            let nearest = [above.first, below.first].compactMap { $0 }
            if v.right >= 2 && v.right > v.left || v.right == 1 && v.left == 0 && nearest.contains(where: { sameRight($0) && !sameLeft($0) }) { return .right }
            // The rest of the column starts together: this one is indented, not set to the right.
            let words = near.filter { !$0.numeric }
            if let most = words.map({ p in words.filter { abs($0.a - p.a) <= tolerance }.count }).max(), most >= 2, most * 2 >= words.count { return .left }
            return c.left > 0.8 * size && c.right <= 0.8 * size ? .right : .left
        }
        if v.left > 0 { return .left }
        // Over or under a column that ends together and doesn't start together (a block that does is justified).
        let rightOnly = near.filter { sameRight($0) && !sameLeft($0) }
        let ragged = rightOnly.filter { p in !rightOnly.contains { $0.t != p.t && abs($0.a - p.a) <= tolerance } || p.numeric }
        let justified = near.contains { sameLeft($0) && sameRight($0) && s1 - s0 > 12 * size }
        if !justified, ragged.count >= 2, ragged.count * 2 > rightOnly.count { return .right }
        if v.right > 0 { return .left }
        // A title, centred on the page.
        let crop = [CGPoint(x: page.cropBox.minX, y: page.cropBox.minY), CGPoint(x: page.cropBox.maxX, y: page.cropBox.maxY)].map(f.along)
        let middle = (crop[0] + crop[1]) / 2, extent = abs(crop[1] - crop[0])
        return abs((s0 + s1) / 2 - middle) < 1 && s1 - s0 < 0.7 * extent ? .centre : .left
    }
}
