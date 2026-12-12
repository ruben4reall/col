import AppKit

/// Draws a clock with hands, part by part, in units of its radius: the case and its dial, what glows on it, and each
/// hand with its glow and its shadow.
struct DialArtist {
    enum Style { case wall, pilot, picture }

    let style: Style
    let radius: CGFloat
    let scale: CGFloat
    let colour: ClockColour
    let glow: ClockGlow
    var showsDate = false
    var date = Date()
    var art: ClockArt?
    var placement = ClockPicture(id: "")

    private var hasCase: Bool { placement.shape == .cased }
    /// A picture may call for shorter hands: its own case can be wide.
    private var reach: CGFloat { style == .picture ? placement.reach : 1 }

    /// The clock and the shadow it throws on the wall.
    var canvas: CGSize { CGSize(width: radius * 2.5, height: radius * 2.5) }

    /// Where the dial ends and the case begins.
    private var dialRadius: CGFloat {
        switch style {
        case .wall: 0.845
        case .pilot: 0.90
        case .picture: hasCase ? 0.88 : 1
        }
    }

    private func draw(_ size: CGSize? = nil, reach: CGFloat = 1, _ body: (CGContext) -> Void) -> CGImage? {
        Canvas.image(size: size ?? canvas, scale: scale) { context in
            context.scaleBy(x: radius * reach, y: radius * reach)
            body(context)
        }
    }

    // MARK: The clock without its hands

    func clock() -> CGImage? {
        if style == .picture, placement.shape == .free { return hung() }
        return draw { context in
            context.scoped {
                // Lit from above: the shadow falls on the wall, below.
                context.setShadow(offset: CGSize(width: 0, height: -0.055 * radius * scale), blur: 0.14 * radius * scale, color: CGColor(gray: 0, alpha: 0.85))
                context.setFillColor(CGColor(gray: 0, alpha: 1))
                context.disc(0.985)
                context.fillPath()
            }
            switch style {
            case .wall: wall(context)
            case .pilot: pilot(context)
            case .picture: pictured(context)
            }
        }
    }

    private func wall(_ context: CGContext) {
        Steel.polish(context, 1, 0.965)
        Steel.brush(context, 0.965, 0.885)
        Steel.polish(context, 0.885, 0.845, turned: true)
        dial(context)
        engraving(context)
        minuteTrack(context)
        for hour in 0..<12 where !(showsDate && hour == 3) { marker(context, hour) }
        if showsDate { dateWindow(context, at: 0.625) }
        depth(context)
    }

    private func pilot(_ context: CGContext) {
        Steel.brush(context, 1, 0.925, dark: 0.45)
        Steel.polish(context, 0.925, 0.90, turned: true)
        dial(context)
        let print = colour.print
        context.setFillColor(print.cg())
        for minute in 0..<60 where minute % 5 != 0 {
            mark(context, turn(minute, of: 60), from: 0.80, to: 0.855, width: 0.0075)
        }
        paint(context, pilotLume(), tone: colour.isLight ? Tone(0.12, 0.12, 0.13) : lumeByDay)
        if showsDate { dateWindow(context, at: 0.375, small: true) }
        depth(context)
    }

    private func pictured(_ context: CGContext) {
        if hasCase {
            Steel.polish(context, 1, 0.965)
            Steel.brush(context, 0.965, 0.905)
            Steel.polish(context, 0.905, 0.88, turned: true)
        }
        context.scoped {
            context.beginPath()
            context.disc(dialRadius)
            context.clip()
            context.setFillColor(CGColor(gray: 0.09, alpha: 1))
            context.fill(CGRect(x: -1, y: -1, width: 2, height: 2))
            if let picture = art?.picture.day { place(context, picture) }
        }
        if hasCase { depth(context) }
    }

    /// Draws a picture where the user put it. In a circle it covers the circle; hung as it is, it fits the clock's size.
    private func place(_ context: CGContext, _ picture: CGImage) {
        let width = CGFloat(picture.width), height = CGFloat(max(picture.height, 1))
        let free = placement.shape == .free
        let scale = dialRadius * 2 * placement.zoom / (free ? max(width, height) : min(width, height))
        let size = CGSize(width: width * scale, height: height * scale)
        context.interpolationQuality = .high
        context.draw(picture, in: CGRect(x: placement.x * dialRadius - size.width / 2, y: placement.y * dialRadius - size.height / 2, width: size.width, height: size.height))
    }

    /// A clock cut out of its photograph, hung on the wall: a close shadow where it touches, a wide one below.
    private func hung() -> CGImage? {
        draw { context in
            guard let picture = art?.picture.day else { return }
            for (drop, blur, alpha) in [(0.10, 0.22, 0.55), (0.030, 0.05, 0.55)] as [(CGFloat, CGFloat, CGFloat)] {
                context.scoped {
                    context.setShadow(offset: CGSize(width: 0.35 * drop * radius * scale, height: -drop * radius * scale), blur: blur * radius * scale, color: CGColor(gray: 0, alpha: alpha))
                    context.beginTransparencyLayer(auxiliaryInfo: nil)
                    place(context, picture)
                    context.endTransparencyLayer()
                }
            }
        }
    }

    // MARK: The dial

    private func dial(_ context: CGContext) {
        let tones = colour.dial
        context.scoped {
            context.beginPath()
            context.disc(dialRadius + 0.002)
            context.clip()
            context.fillRadial([(0, tones.centre.cg()), (0.42, tones.centre.mixed(with: tones.edge, 0.28).cg()), (1, tones.edge.cg())], radius: dialRadius)
            guard style == .wall else { return }
            // The sunray brushing: fine rays, and two soft beams where the light falls.
            var grain = Grain(7)
            var rays: [(CGFloat, CGColor)] = []
            for index in 0..<220 {
                let value = grain.next()
                rays.append((CGFloat(index) / 220, CGColor(colorSpace: Canvas.space, components: value > 0.5 ? [1, 1, 1, (value - 0.5) * 0.13] : [0, 0, 0, (0.5 - value) * 0.17])!))
            }
            rays.append((1, rays[0].1))
            context.fillConic(rays)
            let beam = colour.isLight ? 0.36 : 0.17
            context.fillConic([(0, 0), (0.06, 0), (0.135, beam * 0.6), (0.22, 0), (0.56, 0), (0.64, beam * 0.35), (0.72, 0), (0.80, 0), (0.885, beam), (0.96, 0), (1, 0)]
                .map { ($0.0, CGColor(colorSpace: Canvas.space, components: [1, 1, 1, $0.1])!) })
        }
    }

    /// The middle of the dial, engraved by a rose engine: circles turned around the centre, each a fine cut with its
    /// lit edge, closed by a polished thread.
    private func engraving(_ context: CGContext) {
        let reach: CGFloat = 0.475
        context.scoped {
            context.beginPath()
            context.disc(reach)
            context.clip()
            let cuts = 72
            for (shift, gray, alpha) in [(CGFloat(0.0016), CGFloat(1), colour.isLight ? CGFloat(0.42) : 0.13), (0, 0, colour.isLight ? 0.16 : 0.34)] {
                context.setLineWidth(0.0021)
                context.setStrokeColor(CGColor(gray: gray, alpha: alpha))
                for cut in 0..<cuts {
                    let centre = CGPoint.polar(reach / 2, CGFloat(cut) / CGFloat(cuts) * 2 * .pi)
                    context.beginPath()
                    context.disc(reach / 2, at: CGPoint(x: centre.x, y: centre.y - shift))
                    context.strokePath()
                }
            }
        }
        Steel.polish(context, reach + 0.006, reach)
    }

    private func minuteTrack(_ context: CGContext) {
        context.setFillColor(colour.print.cg(0.9))
        for minute in 0..<60 {
            mark(context, turn(minute, of: 60), from: 0.787, to: minute % 5 == 0 ? 0.824 : 0.812, width: minute % 5 == 0 ? 0.009 : 0.0045)
        }
    }

    /// The dial sits deeper than its case: the case shades its rim, more above than below.
    private func depth(_ context: CGContext) {
        context.scoped {
            context.beginPath()
            context.disc(dialRadius)
            context.clip()
            context.beginPath()
            context.addRect(CGRect(x: -2, y: -2, width: 4, height: 4))
            context.disc(dialRadius)
            context.setShadow(offset: CGSize(width: 0, height: -0.022 * radius * scale), blur: 0.05 * radius * scale, color: CGColor(gray: 0, alpha: 0.75))
            context.setFillColor(CGColor(gray: 0, alpha: 1))
            context.fillPath(using: .evenOdd)
        }
    }

    // MARK: Markers

    private func turn(_ index: Int, of count: Int) -> CGFloat { CGFloat(index) / CGFloat(count) * 2 * .pi }

    private func mark(_ context: CGContext, _ turn: CGFloat, from inner: CGFloat, to outer: CGFloat, width: CGFloat) {
        context.scoped {
            context.rotate(by: -turn)
            context.fill(CGRect(x: -width / 2, y: inner, width: width, height: outer - inner))
        }
    }

    private func bar(x: CGFloat = 0, from inner: CGFloat, to outer: CGFloat, width: CGFloat) -> CGPath {
        CGPath(roundedRect: CGRect(x: x - width / 2, y: inner, width: width, height: outer - inner),
               cornerWidth: width * 0.18, cornerHeight: width * 0.18, transform: nil)
    }

    /// The bars of an hour: two at twelve, one elsewhere, each with its paint.
    private func bars(_ hour: Int) -> [(steel: CGPath, paint: CGPath)] {
        (hour == 0 ? [-0.029, 0.029] : [0]).map { x in
            (bar(x: x, from: 0.555, to: 0.752, width: 0.042), bar(x: x, from: 0.573, to: 0.734, width: 0.0195))
        }
    }

    private func marker(_ context: CGContext, _ hour: Int) {
        context.scoped {
            context.rotate(by: -turn(hour, of: 12))
            for bar in bars(hour) {
                context.scoped {
                    context.setShadow(offset: CGSize(width: 0, height: -0.012 * radius * scale), blur: 0.018 * radius * scale, color: CGColor(gray: 0, alpha: 0.7))
                    context.setFillColor(CGColor(gray: 0.4, alpha: 1))
                    context.addPath(bar.steel)
                    context.fillPath()
                }
                Steel.bar(context, bar.steel)
                context.setFillColor(lumeByDay.cg())
                context.addPath(bar.paint)
                context.fillPath()
            }
        }
    }

    private func dateWindow(_ context: CGContext, at distance: CGFloat, small: Bool = false) {
        let size = small ? CGSize(width: 0.115, height: 0.088) : CGSize(width: 0.142, height: 0.108)
        let frame = CGRect(x: distance - size.width / 2, y: -size.height / 2, width: size.width, height: size.height)
        if !small {
            let border = CGPath(roundedRect: frame.insetBy(dx: -0.013, dy: -0.013), cornerWidth: 0.012, cornerHeight: 0.012, transform: nil)
            context.scoped {
                context.setShadow(offset: CGSize(width: 0, height: -0.008 * radius * scale), blur: 0.014 * radius * scale, color: CGColor(gray: 0, alpha: 0.6))
                context.setFillColor(CGColor(gray: 0.5, alpha: 1))
                context.addPath(border)
                context.fillPath()
            }
            Steel.bar(context, border)
        }
        let paper = colour.dial.edge.mixed(with: colour.dial.centre, colour.isLight ? 0.9 : 0.15)
        context.setFillColor(paper.cg())
        context.fill(frame)
        let day = Calendar.current.component(.day, from: date)
        context.draw(String(day), font: .systemFont(ofSize: 100, weight: .semibold), size: size.height * 0.80, colour: colour.print.cg(),
                     at: CGPoint(x: frame.midX, y: frame.midY))
    }

    // MARK: What glows on the dial

    /// The pilot's figures and five minute bars, with the triangle and its two dots at twelve.
    private func pilotLume() -> (CGContext) -> Void {
        { context in
            for hour in 1..<12 {
                context.draw(String(hour), font: Self.figures, size: 0.205, colour: CGColor(gray: 1, alpha: 1), at: .polar(0.60, turn(hour, of: 12)))
            }
            context.setFillColor(CGColor(gray: 1, alpha: 1))
            for hour in 0..<12 { mark(context, turn(hour, of: 12), from: 0.765, to: 0.855, width: 0.021) }
            let triangle = CGMutablePath()
            triangle.addLines(between: [CGPoint(x: 0, y: 0.715), CGPoint(x: -0.072, y: 0.588), CGPoint(x: 0.072, y: 0.588)])
            triangle.closeSubpath()
            context.addPath(triangle)
            context.fillPath()
            for x in [-0.112, 0.112] {
                context.beginPath()
                context.disc(0.0185, at: CGPoint(x: x, y: 0.688))
                context.fillPath()
            }
        }
    }

    private static var figures: NSFont { NSFont(name: "DINAlternate-Bold", size: 100) ?? .systemFont(ofSize: 100, weight: .bold) }

    private func dialLume() -> (CGContext) -> Void {
        switch style {
        case .pilot:
            return pilotLume()
        case .wall:
            return { context in
                context.setFillColor(CGColor(gray: 1, alpha: 1))
                for hour in 0..<12 where !(showsDate && hour == 3) {
                    context.scoped {
                        context.rotate(by: -turn(hour, of: 12))
                        for bar in bars(hour) { context.addPath(bar.paint) }
                        context.fillPath()
                    }
                }
            }
        case .picture:
            // The picture's own markers stay in the dark: a dot at each hour, two at twelve, tells the time there.
            return { context in
                context.setFillColor(CGColor(gray: 1, alpha: 1))
                for hour in 0..<12 {
                    context.beginPath()
                    let place = placement.shape == .free ? 0.94 * reach : dialRadius * 0.90
                    if hour == 0 {
                        for x in [-0.028, 0.028] { context.disc(0.016, at: CGPoint(x: x, y: place)) }
                    } else {
                        context.disc(hour % 3 == 0 ? 0.018 : 0.013, at: .polar(place, turn(hour, of: 12)))
                    }
                    context.fillPath()
                }
            }
        }
    }

    /// The shapes of `shape`, in one colour.
    private func paint(_ context: CGContext, _ shape: (CGContext) -> Void, tone: Tone, alpha: CGFloat = 1) {
        context.scoped {
            context.beginTransparencyLayer(auxiliaryInfo: nil)
            shape(context)
            context.setBlendMode(.sourceIn)
            context.setFillColor(tone.cg(alpha))
            context.fill(CGRect(x: -2, y: -2, width: 4, height: 4))
            context.endTransparencyLayer()
        }
    }

    /// Paint that gives its light back: a pale heart, and a halo that reaches what is around it.
    private func shine(_ context: CGContext, _ shape: (CGContext) -> Void) {
        for (blur, alpha) in [(0.085, 0.55), (0.028, 0.8)] as [(CGFloat, CGFloat)] {
            context.scoped {
                context.setShadow(offset: .zero, blur: blur * radius * scale, color: glow.tone.cg(alpha))
                paint(context, shape, tone: glow.tone)
            }
        }
        paint(context, shape, tone: glow.tone.lit(0.30))
    }

    func dialGlow() -> CGImage? {
        draw { context in shine(context, dialLume()) }
    }

    // MARK: Hands

    enum Hand: CaseIterable { case hour, minute, second }

    /// A hand pointing at twelve: its metal, its paint.
    private func shapes(_ hand: Hand) -> (metal: [CGPath], paint: [CGPath]) {
        if style == .pilot {
            func sword(_ length: CGFloat, _ width: CGFloat, waist: CGFloat) -> CGPath {
                let path = CGMutablePath()
                path.addLines(between: [
                    CGPoint(x: 0, y: length), CGPoint(x: width / 2, y: length - width * 1.35), CGPoint(x: waist / 2, y: 0.085),
                    CGPoint(x: waist / 2, y: -0.14), CGPoint(x: -waist / 2, y: -0.14), CGPoint(x: -waist / 2, y: 0.085),
                    CGPoint(x: -width / 2, y: length - width * 1.35),
                ])
                path.closeSubpath()
                return path
            }
            func blade(_ length: CGFloat, _ width: CGFloat, waist: CGFloat) -> CGPath {
                let path = CGMutablePath()
                path.addLines(between: [
                    CGPoint(x: 0, y: length - 0.030), CGPoint(x: width / 2 - 0.013, y: length - width * 1.35), CGPoint(x: waist / 2, y: 0.14),
                    CGPoint(x: -waist / 2, y: 0.14), CGPoint(x: -width / 2 + 0.013, y: length - width * 1.35),
                ])
                path.closeSubpath()
                return path
            }
            switch hand {
            case .hour: return ([sword(0.475, 0.105, waist: 0.036)], [blade(0.475, 0.105, waist: 0.016)])
            case .minute: return ([sword(0.765, 0.078, waist: 0.030)], [blade(0.765, 0.078, waist: 0.012)])
            case .second: break
            }
        }
        switch hand {
        case .hour:
            return ([bar(from: -0.135, to: 0.465, width: 0.052)], [bar(from: 0.115, to: 0.444, width: 0.0245)])
        case .minute:
            return ([bar(from: -0.135, to: 0.790, width: 0.040)], [bar(from: 0.115, to: 0.771, width: 0.0185)])
        case .second:
            let needle = CGMutablePath()
            needle.addLines(between: [CGPoint(x: -0.0036, y: 0.815), CGPoint(x: 0.0036, y: 0.815), CGPoint(x: 0.0078, y: -0.21), CGPoint(x: -0.0078, y: -0.21)])
            needle.closeSubpath()
            let weight = CGPath(ellipseIn: CGRect(x: -0.026, y: -0.236, width: 0.052, height: 0.052), transform: nil)
            return ([needle, weight], [CGPath(ellipseIn: CGRect(x: -0.0145, y: -0.2245, width: 0.029, height: 0.029), transform: nil)])
        }
    }

    private var finish: Steel.Finish {
        if style == .picture { return placement.hands == .black ? .black : .bright }
        return colour.isLight ? .blued : .bright
    }

    var handCanvas: CGSize { CGSize(width: radius * 0.5, height: radius * 1.9) }

    func hand(_ hand: Hand) -> CGImage? {
        let shapes = shapes(hand)
        return draw(handCanvas, reach: reach) { context in
            for path in shapes.metal { Steel.bar(context, path, finish: finish) }
            context.setFillColor(lumeByDay.cg())
            for path in shapes.paint { context.addPath(path) }
            context.fillPath()
            // Each hand turns on its own collar; the last one wears the cap.
            let collar: CGFloat = switch hand { case .hour: 0.056; case .minute: 0.046; case .second: 0.031 }
            Steel.polish(context, collar, 0)
            Steel.brush(context, collar * 0.80, 0)
        }
    }

    func handGlow(_ hand: Hand) -> CGImage? {
        let shapes = shapes(hand)
        return draw(handCanvas, reach: reach) { context in
            shine(context) { context in
                context.setFillColor(CGColor(gray: 1, alpha: 1))
                for path in shapes.paint { context.addPath(path) }
                context.fillPath()
            }
        }
    }

    /// The shadow of a hand, soft, which the clock lays a little below the hand whatever way it points.
    func handShadow(_ hand: Hand) -> CGImage? {
        let shapes = shapes(hand)
        return draw(handCanvas, reach: reach) { context in
            // Only the shadow: what throws it is drawn out of sight.
            let away: CGFloat = 8
            context.setShadow(offset: CGSize(width: away * radius * reach * scale, height: 0), blur: 0.022 * radius * scale, color: CGColor(gray: 0, alpha: 0.55))
            context.translateBy(x: -away, y: 0)
            context.setFillColor(CGColor(gray: 0, alpha: 1))
            for path in shapes.metal { context.addPath(path) }
            context.disc(0.05)
            context.fillPath()
        }
    }
}
