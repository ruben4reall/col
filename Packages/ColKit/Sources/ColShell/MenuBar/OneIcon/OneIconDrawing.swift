import AppKit
import ColCore

/// What the folded icon draws, already decided: the drawing knows nothing of the Mac.
struct OneIconFace: Equatable {
    enum Glyph: Equatable {
        case symbol(String, variable: Double? = nil)
        case figure(String)
        case bluetooth(isOn: Bool)
    }

    /// Nil when the ring carries nothing: it is not drawn at all.
    var ring: Double?
    var figure: String?
    var showsBolt = false
    var centre: Glyph?
    var dots: Int?
    /// The ring's colours; empty for the menu bar's ink.
    var stops: [RGBA] = []

    /// In the menu bar's own ink, macOS tints the whole icon itself.
    var isTemplate: Bool { stops.isEmpty }
}

/// One reading standing on its own beside the others, once the icon is unfolded.
struct OneIconSegment: Equatable {
    enum Content: Equatable {
        case battery(level: Double, figure: String, isPlugged: Bool, tint: RGBA?)
        case glyph(OneIconFace.Glyph, text: String?)
    }

    var reading: MacReading
    var content: Content
}

/// Draws the one icon, folded, unfolded and on its way between the two, as an image for the menu bar.
@MainActor
enum OneIconDrawing {
    private static let gap: CGFloat = 12
    /// Room at the right end for the lit reading's rounded edge.
    private static let inset: CGFloat = gap / 2

    // MARK: Images

    static func folded(_ face: OneIconFace, side: CGFloat, former: OneIconFace? = nil, progress: CGFloat = 1) -> NSImage {
        let size = NSSize(width: side + 2, height: side)
        return image(size: size, isTemplate: face.isTemplate && former?.isTemplate ?? true) { ink in
            mark(face, former: former, progress: progress, in: CGRect(origin: .zero, size: size), side: side, ink: ink)
        }
    }

    /// `progress` runs from the folded mark, at the right end, to the readings side by side.
    static func unfolded(_ segments: [OneIconSegment], face: OneIconFace, side: CGFloat, progress: CGFloat, highlighted: MacReading?) -> NSImage {
        let frames = frames(of: segments, side: side)
        let size = NSSize(width: max(frames.last?.frame.maxX ?? 0, side) + inset, height: side)
        let isTemplate = face.isTemplate && segments.allSatisfy { segment in
            if case .battery(_, _, _, let tint) = segment.content { tint == nil } else { true }
        }
        return image(size: size, isTemplate: isTemplate) { ink in
            let leaving = 1 - min(1, progress * 2.2)
            if leaving > 0 {
                faded(leaving) {
                    let rect = CGRect(x: size.width - side - 2, y: 0, width: side + 2, height: side)
                    mark(face, former: nil, progress: 1, in: rect, side: side, ink: ink)
                }
            }
            // They come out of the mark one after the other, the nearest first, each sliding the last few points.
            let wait = 0.45 / Double(max(segments.count - 1, 1))
            for (index, (segment, frame)) in zip(segments, frames.map(\.frame)).enumerated() {
                let start = 0.15 + wait * Double(segments.count - 1 - index)
                let arrived = min(1, max(0, (progress - start) / 0.4))
                guard arrived > 0 else { continue }
                // Quick at first, settling at the end, as the system's own motion does.
                let settled = 1 - pow(1 - arrived, 3)
                let place = frame.offsetBy(dx: 9 * (1 - settled), dy: 0)
                faded(arrived) {
                    if segment.reading == highlighted {
                        ink.withAlphaComponent(0.16).setFill()
                        NSBezierPath(roundedRect: place.insetBy(dx: -gap / 2 + 1, dy: 0), xRadius: side * 0.3, yRadius: side * 0.3).fill()
                    }
                    draw(segment, in: place, ink: ink)
                }
            }
        }
    }

    /// Draws as one layer at `alpha`: symbols, which AppKit draws as images, do not follow the context's own.
    private static func faded(_ alpha: CGFloat, _ draw: () -> Void) {
        guard alpha < 1, let context = NSGraphicsContext.current?.cgContext else { return draw() }
        context.saveGState()
        context.setAlpha(alpha)
        context.beginTransparencyLayer(auxiliaryInfo: nil)
        draw()
        context.endTransparencyLayer()
        context.restoreGState()
    }

    /// Where each reading stands in the unfolded image.
    static func frames(of segments: [OneIconSegment], side: CGFloat) -> [(reading: MacReading, frame: CGRect)] {
        var x = gap / 2
        return segments.map { segment in
            let width = width(of: segment)
            defer { x += width + gap }
            return (segment.reading, CGRect(x: x, y: 0, width: width, height: side))
        }
    }

    /// The reading under a point of the unfolded image: between two of them, the nearer one.
    static func reading(at x: CGFloat, of segments: [OneIconSegment], side: CGFloat) -> MacReading? {
        frames(of: segments, side: side).min { abs($0.frame.midX - x) - $0.frame.width / 2 < abs($1.frame.midX - x) - $1.frame.width / 2 }?.reading
    }

    private static func image(size: NSSize, isTemplate: Bool, draw: @escaping @MainActor (NSColor) -> Void) -> NSImage {
        let image = NSImage(size: size, flipped: false) { _ in
            MainActor.assumeIsolated {
                let isDark = NSAppearance.currentDrawing().bestMatch(from: [.aqua, .darkAqua]) == .darkAqua
                draw(isTemplate ? .black : isDark ? .white : NSColor(white: 0, alpha: 0.88))
            }
            return true
        }
        image.isTemplate = isTemplate
        image.cacheMode = .never
        return image
    }

    // MARK: The mark

    private static func mark(_ face: OneIconFace, former: OneIconFace?, progress: CGFloat, in rect: CGRect, side: CGFloat, ink: NSColor) {
        // On its way from what it showed before: the ring slides, the rest crosses over.
        if let former, progress < 1 {
            var ring = face
            ring.centre = nil
            ring.dots = nil
            if let start = former.ring, let end = face.ring { ring.ring = start + (end - start) * Double(progress) }
            self.ring(ring, in: rect, side: side, ink: ink)
            for (part, alpha) in [(former, 1 - progress), (face, progress)] {
                faded(alpha) {
                    centre(part, in: rect, side: side, ink: ink)
                    dots(part, in: rect, side: side, ink: ink)
                }
            }
            return
        }
        ring(face, in: rect, side: side, ink: ink)
        centre(face, in: rect, side: side, ink: ink)
        dots(face, in: rect, side: side, ink: ink)
    }

    private static func radius(_ side: CGFloat) -> CGFloat { side * 0.402 }
    private static func middle(_ rect: CGRect, side: CGFloat) -> CGPoint { CGPoint(x: rect.midX, y: rect.midY - side * 0.03) }
    private static func point(_ angle: Double, from centre: CGPoint, radius: CGFloat) -> CGPoint {
        CGPoint(x: centre.x + radius * cos(angle * .pi / 180), y: centre.y + radius * sin(angle * .pi / 180))
    }

    private static func ring(_ face: OneIconFace, in rect: CGRect, side: CGFloat, ink: NSColor) {
        guard let fraction = face.ring, let context = NSGraphicsContext.current?.cgContext else { return }
        let centre = middle(rect, side: side), radius = radius(side), line = side * 0.098
        let pieces = OneIconRing.pieces(fraction: fraction, gaps: OneIconRing.gaps(figure: face.figure?.count ?? 0, bolt: face.showsBolt))
        context.setLineCap(.round)
        context.setLineWidth(line)
        // A round end goes past the line by half its width: the pieces stop that much short where they meet an opening.
        let cap = Double(line / 2 / (radius * CGFloat(OneIconRing.sweep) * .pi / 180))
        for isLit in [false, true] {
            for piece in pieces where piece.isLit == isLit {
                let startsAtOpening = !pieces.contains { $0.to == piece.from }
                let endsAtOpening = !pieces.contains { $0.from == piece.to }
                let from = piece.from + (startsAtOpening ? cap : 0)
                let to = max(from + 0.001, piece.to - (endsAtOpening ? cap : 0))
                if !isLit {
                    ink.withAlphaComponent(0.28).setStroke()
                    arc(from, to, centre: centre, radius: radius, in: context)
                    context.strokePath()
                } else if face.stops.isEmpty {
                    ink.setStroke()
                    arc(from, to, centre: centre, radius: radius, in: context)
                    context.strokePath()
                } else {
                    // The colours run along the ring in short steps: a gradient that follows a curve.
                    let steps = max(1, Int((to - from) * 40))
                    for step in 0..<steps {
                        let a = from + (to - from) * Double(step) / Double(steps)
                        let b = from + (to - from) * Double(step + 1) / Double(steps)
                        context.setLineCap(step == 0 || step == steps - 1 ? .round : .butt)
                        context.setStrokeColor(colour(face.stops, at: (a + b) / 2).cgColor)
                        arc(a, min(to, b + 0.004), centre: centre, radius: radius, in: context)
                        context.strokePath()
                    }
                    context.setLineCap(.round)
                }
            }
        }
        if let figure = face.figure {
            let size = side * (figure.count > 2 ? 0.285 : 0.325)
            text(figure, size: size, weight: .bold, centre: CGPoint(x: centre.x, y: centre.y + radius), ink: ink)
        }
        if face.showsBolt {
            symbol("bolt.fill", size: side * 0.27, weight: .black, centre: point(-4, from: centre, radius: radius), ink: ink)
        }
    }

    private static func arc(_ from: Double, _ to: Double, centre: CGPoint, radius: CGFloat, in context: CGContext) {
        context.addArc(center: centre, radius: radius, startAngle: OneIconRing.angle(at: from) * .pi / 180,
                       endAngle: OneIconRing.angle(at: to) * .pi / 180, clockwise: true)
    }

    private static func dots(_ face: OneIconFace, in rect: CGRect, side: CGFloat, ink: NSColor) {
        guard let lit = face.dots else { return }
        let centre = middle(rect, side: side), size = side * 0.128
        for (index, angle) in OneIconRing.dotAngles.enumerated() {
            let place = point(angle, from: centre, radius: radius(side))
            ink.withAlphaComponent(index < lit ? 1 : 0.28).setFill()
            NSBezierPath(ovalIn: CGRect(x: place.x - size / 2, y: place.y - size / 2, width: size, height: size)).fill()
        }
    }

    private static func centre(_ face: OneIconFace, in rect: CGRect, side: CGFloat, ink: NSColor) {
        guard let glyph = face.centre else { return }
        var place = middle(rect, side: side)
        // Alone in its icon, it has all the room.
        let isAlone = face.ring == nil && face.dots == nil
        if face.dots != nil { place.y += side * 0.025 }
        draw(glyph, size: side * (isAlone ? 0.72 : 0.4), centre: place, ink: ink, figureScale: isAlone ? 0.75 : 0.92)
    }

    private static func draw(_ glyph: OneIconFace.Glyph, size: CGFloat, centre: CGPoint, ink: NSColor, figureScale: CGFloat) {
        switch glyph {
        case .symbol(let name, let variable):
            symbol(name, size: size, weight: .bold, variable: variable, centre: centre, ink: ink)
        case .figure(let figure):
            text(figure, size: size * figureScale * (figure.count > 2 ? 0.74 : 1), weight: .heavy, centre: centre, ink: ink)
        case .bluetooth(let isOn):
            guard let rune = NSImage(named: NSImage.bluetoothTemplateName) else { return }
            let height = size * 1.25, width = height * rune.size.width / max(rune.size.height, 1)
            tinted(rune, in: CGRect(x: centre.x - width / 2, y: centre.y - height / 2, width: width, height: height), ink: ink.withAlphaComponent(isOn ? 1 : 0.35))
        }
    }

    // MARK: The readings, unfolded

    private static let textFont = NSFont.monospacedDigitSystemFont(ofSize: 12, weight: .medium)
    private static let batterySize = CGSize(width: 25, height: 13)

    private static func width(of segment: OneIconSegment) -> CGFloat {
        switch segment.content {
        case .battery: return batterySize.width + 2.5
        case .glyph(let glyph, let text):
            let icon = glyphWidth(glyph)
            guard let text, !text.isEmpty else { return icon }
            var width = measure(text)
            // Rates change every second: the place kept for them does not.
            if segment.reading == .network { width = max(width, measure(SystemMath.formatRate(888_000))) }
            return icon + 4 + ceil(width)
        }
    }

    private static func glyphWidth(_ glyph: OneIconFace.Glyph) -> CGFloat {
        switch glyph {
        case .bluetooth: 10
        case .figure: 18
        case .symbol(let name, _): name.hasPrefix("speaker") ? 20 : 17
        }
    }

    private static func measure(_ text: String) -> CGFloat { ceil((text as NSString).size(withAttributes: [.font: textFont]).width) }

    private static func draw(_ segment: OneIconSegment, in frame: CGRect, ink: NSColor) {
        switch segment.content {
        case .battery(let level, let figure, let isPlugged, let tint):
            battery(level: level, figure: figure, isPlugged: isPlugged, tint: tint, in: frame, ink: ink)
        case .glyph(let glyph, let words):
            let width = glyphWidth(glyph)
            draw(glyph, size: 13, centre: CGPoint(x: frame.minX + width / 2, y: frame.midY), ink: ink, figureScale: 1)
            if let words, !words.isEmpty {
                let attributes: [NSAttributedString.Key: Any] = [.font: textFont, .foregroundColor: ink]
                let height = (words as NSString).size(withAttributes: attributes).height
                (words as NSString).draw(at: CGPoint(x: frame.minX + width + 4, y: frame.midY - height / 2), withAttributes: attributes)
            }
        }
    }

    /// A battery as the menu bar draws it: filled to its level, the figure cut out of it.
    private static func battery(level: Double, figure: String, isPlugged: Bool, tint: RGBA?, in frame: CGRect, ink: NSColor) {
        guard let context = NSGraphicsContext.current?.cgContext else { return }
        let body = CGRect(x: frame.minX, y: frame.midY - batterySize.height / 2, width: batterySize.width, height: batterySize.height)
        let shape = NSBezierPath(roundedRect: body, xRadius: 4, yRadius: 4)
        let fill = tint?.nsColor ?? ink
        context.beginTransparencyLayer(auxiliaryInfo: nil)
        ink.withAlphaComponent(0.4).setFill()
        shape.fill()
        context.saveGState()
        shape.addClip()
        fill.setFill()
        CGRect(x: body.minX, y: body.minY, width: body.width * min(max(level, 0), 1), height: body.height).fill()
        context.restoreGState()
        // The figure is cut out where the battery is full and where it is not: it reads on both.
        context.setBlendMode(.destinationOut)
        let shift: CGFloat = isPlugged ? -3.2 : 0
        text(figure, size: figure.count > 2 ? 9 : 10, weight: .bold, centre: CGPoint(x: body.midX + shift, y: body.midY), ink: .black)
        if isPlugged {
            symbol("bolt.fill", size: 7.5, weight: .black, centre: CGPoint(x: body.midX + (figure.count > 2 ? 8.2 : 7.2), y: body.midY), ink: .black,
                   operation: .destinationOut)
        }
        context.setBlendMode(.normal)
        context.endTransparencyLayer()
        ink.withAlphaComponent(0.4).setFill()
        NSBezierPath(roundedRect: CGRect(x: body.maxX + 1, y: body.midY - 2, width: 1.5, height: 4), xRadius: 0.75, yRadius: 0.75).fill()
    }

    // MARK: Text, symbols, colours

    private static func text(_ string: String, size: CGFloat, weight: NSFont.Weight, centre: CGPoint, ink: NSColor) {
        let base = NSFont.systemFont(ofSize: size, weight: weight)
        let font = base.fontDescriptor.withDesign(.rounded).flatMap { NSFont(descriptor: $0, size: size) } ?? base
        let string = NSAttributedString(string: string, attributes: [.font: font, .foregroundColor: ink, .kern: -size * 0.02])
        let width = string.size().width
        // On the figures' own height, not the line's: they sit truly in the middle.
        string.draw(with: CGRect(x: centre.x - width / 2, y: centre.y - font.capHeight / 2, width: width + 1, height: size), options: [])
    }

    private static func symbol(_ name: String, size: CGFloat, weight: NSFont.Weight, variable: Double? = nil, centre: CGPoint, ink: NSColor,
                               operation: NSCompositingOperation = .sourceOver) {
        let image = variable.map { NSImage(systemSymbolName: name, variableValue: $0, accessibilityDescription: nil) }
            ?? NSImage(systemSymbolName: name, accessibilityDescription: nil)
        let configuration = NSImage.SymbolConfiguration(pointSize: size, weight: weight).applying(.init(paletteColors: [ink]))
        guard let drawn = image?.withSymbolConfiguration(configuration) else { return }
        drawn.draw(in: CGRect(x: centre.x - drawn.size.width / 2, y: centre.y - drawn.size.height / 2, width: drawn.size.width, height: drawn.size.height),
                   from: .zero, operation: operation, fraction: 1)
    }

    private static func tinted(_ image: NSImage, in rect: CGRect, ink: NSColor) {
        guard let context = NSGraphicsContext.current?.cgContext else { return }
        context.beginTransparencyLayer(auxiliaryInfo: nil)
        image.draw(in: rect)
        ink.setFill()
        rect.fill(using: .sourceIn)
        context.endTransparencyLayer()
    }

    static func colour(_ stops: [RGBA], at position: Double) -> NSColor {
        guard stops.count > 1 else { return stops.first?.nsColor ?? .white }
        let place = min(max(position, 0), 1) * Double(stops.count - 1)
        let index = min(Int(place), stops.count - 2), part = place - Double(index)
        let a = stops[index], b = stops[index + 1]
        return NSColor(srgbRed: a.red + (b.red - a.red) * part, green: a.green + (b.green - a.green) * part, blue: a.blue + (b.blue - a.blue) * part, alpha: 1)
    }
}
