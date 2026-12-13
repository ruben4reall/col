import AppKit
import QuartzCore

/// What a petal shows.
public struct WheelItem: Equatable, Sendable {
    public let id: String
    public let title: String
    public let symbol: String?

    public init(id: String, title: String, symbol: String?) {
        self.id = id
        self.title = title
        self.symbol = symbol
    }
}

/// The wheel: a ring of petals on frosted glass, with a hole for the dragged file. Core Animation moves everything.
@MainActor
public final class WheelView: NSView {
    private final class PetalLayers {
        let holder = CALayer()
        let shape = CAShapeLayer()
        let lit = CAGradientLayer()
        let litMask = CAShapeLayer()
        let label = CALayer()
        let labelMask = CALayer()
    }

    private let frost = NSVisualEffectView()
    private let canvas = NSView()
    private let shade = CALayer()
    private let veil = CAShapeLayer()
    private let capsuleFrost = NSVisualEffectView()
    private let capsule = CALayer()
    private let capsuleText = CATextLayer()
    private var petals: [PetalLayers] = []

    public private(set) var items: [WheelItem] = []
    public private(set) var layout = WheelLayout(count: 0)
    /// What the middle says while no petal is chosen: the file's size.
    private var detail = ""
    public var style: WheelStyle = .glass { didSet { if style != oldValue { paint() } } }
    public var accent: NSColor = .controlAccentColor { didSet { paint() } }
    private var look = WheelLook.of(.glass, dark: false, accent: .controlAccentColor)
    private var scale: CGFloat { window?.backingScaleFactor ?? 2 }

    public private(set) var highlighted: Int?

    public override init(frame: NSRect) {
        super.init(frame: frame)
        wantsLayer = true
        layer?.masksToBounds = false
        frost.blendingMode = .behindWindow
        frost.state = .active
        capsuleFrost.blendingMode = .behindWindow
        capsuleFrost.state = .active
        canvas.wantsLayer = true
        canvas.layer?.masksToBounds = false
        layer?.addSublayer(shade)
        addSubview(frost)
        addSubview(capsuleFrost)
        addSubview(canvas)
        canvas.layer?.addSublayer(veil)
        canvas.layer?.addSublayer(capsule)
        capsuleText.alignmentMode = .center
        capsuleText.truncationMode = .end
        capsuleText.isWrapped = true
        capsule.addSublayer(capsuleText)
        setAccessibilityElement(false)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError() }

    /// In Settings the wheel sits on a picture of a desktop drawn in the same window.
    public var blendsWithinWindow = false {
        didSet {
            frost.blendingMode = blendsWithinWindow ? .withinWindow : .behindWindow
            capsuleFrost.blendingMode = frost.blendingMode
        }
    }

    public override func viewDidChangeEffectiveAppearance() {
        super.viewDidChangeEffectiveAppearance()
        paint()
    }

    public override func viewDidChangeBackingProperties() {
        super.viewDidChangeBackingProperties()
        rebuild()
    }

    // MARK: Contents

    /// Puts petals on the wheel. The view takes the size it needs.
    public func show(_ items: [WheelItem], detail: String) {
        self.items = items
        self.detail = detail
        layout = WheelLayout(count: max(items.count, 1))
        highlighted = nil
        setFrameSize(CGSize(width: layout.side, height: layout.side))
        rebuild()
    }

    private func rebuild() {
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        defer { CATransaction.commit() }
        petals.forEach { $0.holder.removeFromSuperlayer() }
        petals = []
        let middle = CGPoint(x: bounds.midX, y: bounds.midY)
        canvas.frame = bounds
        frost.frame = bounds
        frost.maskImage = Self.mask(layout.glass, side: bounds.width)

        veil.frame = bounds
        veil.path = layout.glass.moved(to: middle)
        shade.frame = bounds
        shade.shadowPath = CGPath(ellipseIn: CGRect(x: middle.x - layout.radius, y: middle.y - layout.radius,
                                                     width: layout.radius * 2, height: layout.radius * 2), transform: nil)
        shade.shadowRadius = 16
        shade.shadowOffset = CGSize(width: 0, height: -6)
        // Only outside the disc: under the glass, a shadow would dirty the colours it takes from the desktop.
        let outside = CGMutablePath()
        outside.addRect(bounds.insetBy(dx: -40, dy: -40))
        outside.addEllipse(in: CGRect(x: middle.x - layout.radius, y: middle.y - layout.radius, width: layout.radius * 2, height: layout.radius * 2))
        let shadowMask = CAShapeLayer()
        shadowMask.path = outside
        shadowMask.fillRule = .evenOdd
        shade.mask = shadowMask

        for i in items.indices {
            let layers = PetalLayers()
            let path = layout.path(i).moved(to: middle)
            layers.holder.frame = bounds
            layers.shape.frame = bounds
            layers.shape.path = path
            layers.shape.lineWidth = 1
            layers.lit.frame = bounds
            layers.lit.type = .radial
            layers.lit.startPoint = CGPoint(x: 0.5, y: 0.5)
            layers.lit.endPoint = CGPoint(x: 1, y: 1)
            let reach = bounds.width / 2
            layers.lit.locations = [NSNumber(value: layout.petals[i].inner / reach), NSNumber(value: layout.petals[i].outer / reach)]
            layers.litMask.frame = bounds
            layers.litMask.path = path
            layers.lit.mask = layers.litMask
            layers.lit.opacity = 0

            let label = WheelLabel.draw(items[i], holds: { layout.holds($0, in: i) }, scale: scale)
            let c = layout.labelCentre(i)
            layers.label.frame = CGRect(x: (middle.x + c.x - label.size.width / 2).rounded(), y: (middle.y + c.y - label.size.height / 2).rounded(),
                                        width: label.size.width, height: label.size.height)
            layers.labelMask.frame = layers.label.bounds
            layers.labelMask.contents = label.image
            layers.labelMask.contentsScale = scale
            layers.label.mask = layers.labelMask

            layers.holder.addSublayer(layers.shape)
            layers.holder.addSublayer(layers.lit)
            layers.holder.addSublayer(layers.label)
            canvas.layer?.insertSublayer(layers.holder, below: capsule)
            petals.append(layers)
        }
        paint()
        layoutCapsule()
    }

    private func paint() {
        let dark = effectiveAppearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua
        look = WheelLook.of(style, dark: dark, accent: accent)
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        frost.material = look.material
        capsuleFrost.material = look.material
        veil.fillColor = look.veil
        shade.shadowOpacity = look.shadow
        capsule.backgroundColor = look.capsule
        capsuleText.foregroundColor = look.ink
        for (i, petal) in petals.enumerated() {
            petal.shape.fillColor = look.petal
            petal.shape.strokeColor = look.edge
            petal.lit.colors = look.accent
            petal.label.backgroundColor = i == highlighted ? look.accentInk : look.ink
        }
        CATransaction.commit()
    }

    private static func mask(_ path: CGPath, side: CGFloat) -> NSImage {
        NSImage(size: CGSize(width: side, height: side), flipped: false) { _ in
            guard let context = NSGraphicsContext.current?.cgContext else { return false }
            context.addPath(path.moved(to: CGPoint(x: side / 2, y: side / 2)))
            context.setFillColor(.black)
            context.fillPath()
            return true
        }
    }

    // MARK: The middle

    /// What is dragged, or the petal under the pointer: the file in hand hides the petal's own words.
    private func layoutCapsule() {
        let room = (WheelLayout.hole - WheelLayout.rim) * 2 - 8
        let (text, font) = WheelLabel.wrapped(highlighted.map { items[$0].title } ?? detail, width: room - 12)
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        defer { CATransaction.commit() }
        capsule.isHidden = text.isEmpty
        capsuleFrost.isHidden = text.isEmpty
        guard !text.isEmpty else { return }
        let words = NSAttributedString(string: text, attributes: [.font: font]).size()
        let width = min(words.width.rounded(.up) + 20, room)
        let height = max(24, words.height.rounded(.up) + 8), corner: CGFloat = 12
        let frame = CGRect(x: (bounds.midX - width / 2).rounded(), y: (bounds.midY - height / 2).rounded(), width: width.rounded(), height: height)
        capsule.frame = frame
        capsule.cornerRadius = corner
        capsuleFrost.frame = frame
        capsuleFrost.maskImage = NSImage(size: frame.size, flipped: false) { rect in
            NSBezierPath(roundedRect: rect, xRadius: corner, yRadius: corner).fill()
            return true
        }
        capsuleText.contentsScale = scale
        capsuleText.font = font
        capsuleText.fontSize = font.pointSize
        capsuleText.string = text
        let tall = words.height.rounded(.up)
        capsuleText.frame = CGRect(x: 5, y: (height - tall) / 2 - 0.5, width: frame.width - 10, height: tall + 1)
    }

    // MARK: Pointing

    /// Lights the petal under a point of this view. Returns true when the choice changed.
    @discardableResult
    public func point(at point: CGPoint?) -> Bool {
        let index = point.flatMap { layout.index(at: CGPoint(x: $0.x - bounds.midX, y: $0.y - bounds.midY)) }
            .flatMap { items.indices.contains($0) ? $0 : nil }
        guard index != highlighted else { return false }
        let before = highlighted
        highlighted = index
        if let before { light(before, false) }
        if let index { light(index, true) }
        layoutCapsule()
        return true
    }

    public func highlight(_ index: Int?) {
        guard index != highlighted else { return }
        let before = highlighted
        highlighted = index.flatMap { items.indices.contains($0) ? $0 : nil }
        if let before { light(before, false) }
        if let now = highlighted { light(now, true) }
        layoutCapsule()
    }

    private func light(_ i: Int, _ on: Bool) {
        let petal = petals[i]
        CATransaction.begin()
        CATransaction.setAnimationDuration(reducesMotion ? 0 : on ? 0.11 : 0.2)
        CATransaction.setAnimationTimingFunction(CAMediaTimingFunction(name: .easeOut))
        petal.lit.opacity = on ? 1 : 0
        petal.label.backgroundColor = on ? look.accentInk : look.ink
        CATransaction.commit()
        petal.holder.zPosition = on ? 1 : 0
        guard !reducesMotion else { return }
        // The chosen petal steps out a little, towards the file.
        let away = on ? CATransform3DMakeScale(1.03, 1.03, 1) : CATransform3DIdentity
        petal.holder.spring(to: away, stiffness: on ? 520 : 320, damping: on ? 24 : 30)
    }

    // MARK: Coming and going

    private var reducesMotion: Bool { NSWorkspace.shared.accessibilityDisplayShouldReduceMotion }

    /// The wheel opens: the glass appears as the petals spread from the file to their place.
    public func bloom() {
        guard !reducesMotion else { return }
        let start = CACurrentMediaTime()
        for (i, petal) in petals.enumerated() {
            let delay = start + Double(i) * 0.008
            let from = CATransform3DRotate(CATransform3DMakeScale(0.52, 0.52, 1), 0.32, 0, 0, 1)
            let grow = CASpringAnimation(keyPath: "transform")
            grow.fromValue = from
            grow.toValue = CATransform3DIdentity
            grow.mass = 1
            grow.stiffness = 430
            grow.damping = 30
            grow.duration = grow.settlingDuration
            grow.beginTime = delay
            grow.fillMode = .backwards
            petal.holder.add(grow, forKey: "bloom")
            let appear = CABasicAnimation(keyPath: "opacity")
            appear.fromValue = 0
            appear.duration = 0.12
            appear.beginTime = delay
            appear.fillMode = .backwards
            petal.holder.add(appear, forKey: "appear")
        }
    }

    /// The wheel closes, as its window fades: the petals fold back towards the file, the chosen one steps forward.
    func fold(chosen: Int?, duration: TimeInterval) {
        guard !reducesMotion else { return }
        CATransaction.begin()
        CATransaction.setAnimationDuration(duration)
        CATransaction.setAnimationTimingFunction(CAMediaTimingFunction(name: .easeIn))
        for (i, petal) in petals.enumerated() {
            petal.holder.removeAllAnimations()
            petal.holder.transform = i == chosen ? CATransform3DMakeScale(1.1, 1.1, 1) : CATransform3DMakeScale(0.8, 0.8, 1)
            if i != chosen { petal.holder.opacity = 0 }
        }
        CATransaction.commit()
    }
}

extension CALayer {
    /// Springs to a transform from wherever the layer is now.
    func spring(to transform: CATransform3D, stiffness: CGFloat, damping: CGFloat) {
        let animation = CASpringAnimation(keyPath: "transform")
        animation.fromValue = presentation()?.transform ?? self.transform
        animation.toValue = transform
        animation.stiffness = stiffness
        animation.damping = damping
        animation.duration = animation.settlingDuration
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        self.transform = transform
        CATransaction.commit()
        add(animation, forKey: "transform")
    }
}

extension CGPath {
    func moved(to point: CGPoint) -> CGPath {
        var transform = CGAffineTransform(translationX: point.x, y: point.y)
        return copy(using: &transform) ?? self
    }
}

/// A petal's words, drawn once as a mask that takes the ink's colour.
enum WheelLabel {
    private struct Setting {
        var lines: [String]
        var font: NSFont
        var kern: CGFloat
        var widths: [CGFloat]
        var line: CGFloat { (font.ascender - font.descender).rounded(.up) }
    }

    static func draw(_ item: WheelItem, holds: ([CGRect]) -> Bool, scale: CGFloat) -> (image: CGImage?, size: CGSize) {
        let symbol = item.symbol.flatMap { NSImage(systemSymbolName: $0, accessibilityDescription: nil) }?
            .withSymbolConfiguration(NSImage.SymbolConfiguration(pointSize: 15, weight: .semibold))
        let text = item.title.uppercased(with: .current)
        // A format is a word on its own, larger; a tool's name sits under its picture.
        let sizes: [CGFloat] = symbol == nil ? [13, 12, 11, 10, 9] : [8.8, 8.4, 8, 7.6, 7.2]
        let gap: CGFloat = symbol == nil ? 0 : 4
        let picture = symbol.map { image -> CGSize in
            let fit = min(1, 17 / image.size.height)
            return CGSize(width: image.size.width * fit, height: image.size.height * fit)
        } ?? .zero

        func set(_ lines: [String], _ size: CGFloat) -> Setting {
            let font = NSFont.systemFont(ofSize: size, weight: symbol == nil ? .bold : .heavy)
            let kern: CGFloat = symbol == nil ? 0.2 : 0.3
            return Setting(lines: lines, font: font, kern: kern,
                           widths: lines.map { ($0 as NSString).size(withAttributes: [.font: font, .kern: kern]).width })
        }
        /// The boxes of the picture and of each line, from the label's centre.
        func boxes(_ s: Setting) -> [CGRect] {
            let height = picture.height + gap + s.line * CGFloat(s.lines.count)
            var all: [CGRect] = []
            if symbol != nil { all.append(CGRect(x: -picture.width / 2, y: height / 2 - picture.height, width: picture.width, height: picture.height)) }
            for (i, width) in s.widths.enumerated() {
                let top = height / 2 - picture.height - gap - s.line * CGFloat(i)
                // A line of capitals fills less than its height.
                all.append(CGRect(x: -width / 2, y: top - s.line, width: width, height: s.line).insetBy(dx: 0, dy: s.line * 0.14))
            }
            return all
        }
        let cuts = candidates(text)
        // Three lines read less well than two a little smaller: they come after.
        let settings = [cuts.filter { $0.count < 3 }, cuts.filter { $0.count == 3 }]
            .flatMap { cuts in sizes.flatMap { size in cuts.map { set($0, size) } } }
        // The largest that fits; else the smallest, which may lean on the petal's edge rather than lose its end.
        let chosen = settings.first { holds(boxes($0)) } ?? settings.last!

        let attributes: [NSAttributedString.Key: Any] = [.font: chosen.font, .kern: chosen.kern, .foregroundColor: NSColor.black]
        let size = CGSize(width: max(chosen.widths.max() ?? 0, picture.width).rounded(.up) + 2,
                          height: (picture.height + gap + chosen.line * CGFloat(chosen.lines.count)).rounded(.up))
        guard let context = CGContext(data: nil, width: Int((size.width * scale).rounded(.up)), height: Int((size.height * scale).rounded(.up)),
                                      bitsPerComponent: 8, bytesPerRow: 0, space: CGColorSpace(name: CGColorSpace.sRGB)!,
                                      bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return (nil, size) }
        context.scaleBy(x: scale, y: scale)
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = NSGraphicsContext(cgContext: context, flipped: false)
        symbol?.draw(in: CGRect(x: (size.width - picture.width) / 2, y: size.height - picture.height, width: picture.width, height: picture.height))
        for (i, words) in chosen.lines.enumerated() {
            (words as NSString).draw(at: CGPoint(x: (size.width - chosen.widths[i] + chosen.kern) / 2, y: chosen.line * CGFloat(chosen.lines.count - 1 - i)),
                                     withAttributes: attributes)
        }
        NSGraphicsContext.restoreGraphicsState()
        return (context.makeImage(), size)
    }

    /// The text for the middle of the wheel: as large as it fits `width`, on up to three lines.
    static func wrapped(_ text: String, width: CGFloat) -> (text: String, font: NSFont) {
        let fonts = [11.5, 10.5, 9.5, 8.5].map { NSFont.systemFont(ofSize: $0, weight: .semibold) }
        for font in fonts {
            for lines in candidates(text) where lines.allSatisfy({ ($0 as NSString).size(withAttributes: [.font: font]).width <= width }) {
                return (lines.joined(separator: "\n"), font)
            }
        }
        return ((candidates(text).last ?? [text]).joined(separator: "\n"), fonts[fonts.count - 1])
    }

    /// The text on one line, then on two and on three, cut at the spaces that leave the shortest lines.
    private static func candidates(_ text: String) -> [[String]] {
        let words = text.split(separator: " ").map(String.init)
        var all = [[text]]
        for lines in 2...3 where words.count >= lines {
            if let best = cuts(of: words, into: lines).min(by: { longest($0) < longest($1) }) { all.append(best) }
        }
        return all
    }

    private static func longest(_ lines: [String]) -> Int { lines.map(\.count).max() ?? 0 }

    private static func cuts(of words: [String], into lines: Int) -> [[String]] {
        guard lines > 1 else { return [[words.joined(separator: " ")]] }
        return (1...(words.count - lines + 1)).flatMap { first in
            cuts(of: Array(words[first...]), into: lines - 1).map { [words[..<first].joined(separator: " ")] + $0 }
        }
    }
}
