import AppKit

/// Drawing into pictures: every part of a clock is drawn once, then only moved, so a clock that runs costs next to
/// nothing.
enum Canvas {
    static let space = CGColorSpace(name: CGColorSpace.displayP3) ?? CGColorSpaceCreateDeviceRGB()

    /// A picture of `size` points. The origin is its centre, y going up.
    static func image(size: CGSize, scale: CGFloat, _ draw: (CGContext) -> Void) -> CGImage? {
        let width = Int((size.width * scale).rounded(.up)), height = Int((size.height * scale).rounded(.up))
        guard width > 0, height > 0, width < 16_384, height < 16_384,
              let context = CGContext(data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0,
                                      space: space, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
        else { return nil }
        context.scaleBy(x: scale, y: scale)
        context.translateBy(x: CGFloat(width) / scale / 2, y: CGFloat(height) / scale / 2)
        context.interpolationQuality = .high
        draw(context)
        return context.makeImage()
    }
}

/// A colour in light values, with the arithmetic the artists need.
struct Tone: Equatable {
    var red: CGFloat, green: CGFloat, blue: CGFloat

    init(_ red: CGFloat, _ green: CGFloat, _ blue: CGFloat) {
        self.red = red
        self.green = green
        self.blue = blue
    }

    init(white: CGFloat) { self.init(white, white, white) }

    func cg(_ alpha: CGFloat = 1) -> CGColor {
        CGColor(colorSpace: Canvas.space, components: [red, green, blue, alpha]) ?? CGColor(gray: red, alpha: alpha)
    }

    func mixed(with other: Tone, _ amount: CGFloat) -> Tone {
        Tone(red + (other.red - red) * amount, green + (other.green - green) * amount, blue + (other.blue - blue) * amount)
    }

    func lit(_ amount: CGFloat) -> Tone { mixed(with: Tone(white: 1), amount) }
    func shaded(_ amount: CGFloat) -> Tone { mixed(with: Tone(white: 0), amount) }
}

/// The same grain each time a surface is drawn.
struct Grain {
    private var state: UInt64

    init(_ seed: UInt64) { state = seed }

    /// Between 0 and 1.
    mutating func next() -> CGFloat {
        state &+= 0x9E37_79B9_7F4A_7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
        z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
        return CGFloat((z ^ (z >> 31)) >> 40) / CGFloat(1 << 24)
    }
}

extension CGContext {
    /// Draws with the state put back afterwards.
    func scoped(_ draw: () -> Void) {
        saveGState()
        draw()
        restoreGState()
    }

    func disc(_ radius: CGFloat, at centre: CGPoint = .zero) {
        addEllipse(in: CGRect(x: centre.x - radius, y: centre.y - radius, width: radius * 2, height: radius * 2))
    }

    func clipRing(_ outer: CGFloat, _ inner: CGFloat) {
        beginPath()
        disc(outer)
        disc(inner)
        clip(using: .evenOdd)
    }

    /// Light turning around the centre, as on turned metal: tones from twelve o'clock, clockwise, closing on the first.
    func fillConic(_ stops: [(CGFloat, CGColor)]) {
        guard let gradient = CGGradient(colorsSpace: Canvas.space, colors: stops.map(\.1) as CFArray, locations: stops.map(\.0)) else { return }
        scoped {
            // Core Graphics turns counterclockwise from three o'clock.
            scaleBy(x: -1, y: 1)
            CGContextDrawConicGradient(self, gradient, .zero, .pi / 2)
        }
    }

    func fillRadial(_ stops: [(CGFloat, CGColor)], radius: CGFloat, centre: CGPoint = .zero) {
        guard let gradient = CGGradient(colorsSpace: Canvas.space, colors: stops.map(\.1) as CFArray, locations: stops.map(\.0)) else { return }
        drawRadialGradient(gradient, startCenter: centre, startRadius: 0, endCenter: .zero, endRadius: radius, options: [.drawsAfterEndLocation])
    }

    func fillLinear(_ stops: [(CGFloat, CGColor)], from start: CGPoint, to end: CGPoint) {
        guard let gradient = CGGradient(colorsSpace: Canvas.space, colors: stops.map(\.1) as CFArray, locations: stops.map(\.0)) else { return }
        drawLinearGradient(gradient, start: start, end: end, options: [.drawsBeforeStartLocation, .drawsAfterEndLocation])
    }

    /// Text centred on a point, on its figures rather than on its line. The font comes at 100 points and is scaled to
    /// `size`: a font asked for at a fraction of a point would space its letters as tiny print.
    func draw(_ text: String, font: NSFont, size: CGFloat, colour: CGColor, at centre: CGPoint) {
        let line = CTLineCreateWithAttributedString(NSAttributedString(string: text, attributes: [
            .font: font, NSAttributedString.Key(kCTForegroundColorAttributeName as String): colour,
        ]))
        let bounds = CTLineGetBoundsWithOptions(line, .useGlyphPathBounds)
        guard !bounds.isNull, !bounds.isInfinite else { return }
        scoped {
            translateBy(x: centre.x, y: centre.y)
            scaleBy(x: size / 100, y: size / 100)
            textMatrix = .identity
            textPosition = CGPoint(x: -bounds.midX, y: -bounds.midY)
            CTLineDraw(line, self)
        }
    }
}

extension CGPoint {
    /// The point at `radius` from the centre, `turn` radians clockwise from twelve.
    static func polar(_ radius: CGFloat, _ turn: CGFloat) -> CGPoint {
        CGPoint(x: radius * sin(turn), y: radius * cos(turn))
    }
}
