import AppKit
import QuartzCore

/// The hours and the minutes on two cards that flip: the upper half falls, and shows the next card behind it and the
/// next figures on its back.
@MainActor
final class FlipFace: Face {
    let layer = CALayer()
    private let settings: ClockSettings
    private let cards: [Card]
    private let date = CALayer()
    private var place: (size: CGSize, scale: CGFloat) = (.zero, 2)
    private var shownDate = ""

    init(settings: ClockSettings) {
        self.settings = settings
        cards = (0..<(settings.showsSeconds ? 3 : 2)).map { _ in Card() }
        cards.forEach { layer.addSublayer($0.layer) }
        layer.addSublayer(date)
    }

    /// The side of the cards and the gap between them: the seconds, when shown, take a smaller card at the end.
    private var measure: (side: CGFloat, gap: CGFloat, small: CGFloat) {
        let width = place.size.width * 0.86, height = place.size.height * 0.62
        let small: CGFloat = settings.showsSeconds ? 0.42 : 0
        let gap: CGFloat = 0.065
        let units = 2 + gap + (settings.showsSeconds ? small + gap : 0)
        let side = min(width / units, height).rounded()
        return (side, side * gap, side * small)
    }

    func build(size: CGSize, scale: CGFloat, time: ClockTime) {
        place = (size, scale)
        shownDate = ""
        let measure = measure
        var x = -(measure.side * 2 + measure.gap + (settings.showsSeconds ? measure.small + measure.gap : 0)) / 2
        CALayer.still {
            for (index, card) in cards.enumerated() {
                let side = index == 2 ? measure.small : measure.side
                card.prepare(side: side, scale: scale, colour: settings.colour)
                // The seconds stand on the same line as the others' feet.
                card.layer.position = CGPoint(x: x + side / 2, y: index == 2 ? -(measure.side - side) / 2 : 0)
                x += side + measure.gap
            }
        }
        show(time, animated: false)
    }

    func show(_ now: ClockTime, animated: Bool) {
        let text = [ClockText.hour(now, padded: true), ClockText.twoDigits(now.minute), ClockText.twoDigits(Int(now.second))]
        for (card, figures) in zip(cards, text) { card.show(figures, animated: animated) }
        let words = settings.showsDate ? ClockText.longDate(now.date) : ""
        guard words != shownDate else { return }
        shownDate = words
        let side = measure.side
        let image = Words.image(words, font: .systemFont(ofSize: 100, weight: .medium), size: max(8, side * 0.062), tone: Tone(white: 0.5), scale: place.scale)
        CALayer.still {
            date.carry(image.image, size: image.size, scale: place.scale)
            date.position = CGPoint(x: 0, y: -side * 0.5 - side * 0.14)
        }
    }

    func setNight(_ night: Bool, duration: TimeInterval) {
        layer.fade(to: night ? 0.30 : 1, duration: duration)
    }

    /// One card: two halves that stay, and the leaf that falls between them.
    @MainActor
    private final class Card {
        let layer = CALayer()
        /// The halves and the leaf, seen in depth; the axle stays flat, in front of them.
        private let depth = CALayer()
        private let top = CALayer(), bottom = CALayer()
        private let leaf = CATransformLayer()
        private let front = CALayer(), back = CALayer()
        private let frontShade = CALayer(), backShade = CALayer(), bottomShade = CALayer()
        private let axle = CALayer()
        private var side: CGFloat = 0
        private var scale: CGFloat = 2
        private var colour: ClockColour = .black
        private var shown = ""
        private var pictures: (top: CGImage?, bottom: CGImage?) = (nil, nil)

        init() {
            [top, bottom, leaf].forEach(depth.addSublayer)
            [depth, axle].forEach(layer.addSublayer)
            leaf.addSublayer(front)
            leaf.addSublayer(back)
            for (half, shade) in [(front, frontShade), (back, backShade), (bottom, bottomShade)] {
                half.addSublayer(shade)
                shade.backgroundColor = CGColor(gray: 0, alpha: 1)
                shade.opacity = 0
            }
            front.isDoubleSided = false
            back.isDoubleSided = false
            leaf.isHidden = true
        }

        func prepare(side: CGFloat, scale: CGFloat, colour: ClockColour) {
            self.side = side
            self.scale = scale
            self.colour = colour
            shown = ""
            let half = CGRect(x: 0, y: 0, width: side, height: side / 2)
            for layer in [top, bottom, front, back] {
                layer.bounds = half
                layer.contentsScale = scale
            }
            let corner = side * 0.085
            let upper: CACornerMask = [.layerMinXMaxYCorner, .layerMaxXMaxYCorner]
            let lower: CACornerMask = [.layerMinXMinYCorner, .layerMaxXMinYCorner]
            for (shade, corners) in [(frontShade, upper), (backShade, lower), (bottomShade, lower)] {
                shade.frame = half
                shade.cornerRadius = corner
                shade.maskedCorners = corners
            }
            // Everything hangs from the axle, in the middle.
            for (layer, up) in [(top, true), (front, true), (bottom, false), (back, false)] {
                layer.anchorPoint = CGPoint(x: 0.5, y: up ? 0 : 1)
                layer.position = .zero
            }
            back.transform = CATransform3DMakeRotation(.pi, 1, 0, 0)
            var perspective = CATransform3DIdentity
            perspective.m34 = -1 / (side * 3.2)
            depth.sublayerTransform = perspective
            axle.carry(Self.axle(side: side, scale: scale), size: CGSize(width: side * 1.04, height: side * 0.16), scale: scale)
        }

        func show(_ figures: String, animated: Bool) {
            guard figures != shown, side > 0 else { return }
            let old = pictures, hadOld = !shown.isEmpty
            shown = figures
            pictures = Self.halves(figures, side: side, scale: scale, colour: colour)
            guard animated, hadOld else {
                CALayer.still {
                    top.contents = pictures.top
                    bottom.contents = pictures.bottom
                    leaf.isHidden = true
                }
                return
            }
            CALayer.still {
                top.contents = pictures.top
                bottom.contents = old.bottom
                front.contents = old.top
                back.contents = pictures.bottom
                leaf.isHidden = false
                leaf.transform = CATransform3DMakeRotation(.pi, 1, 0, 0)
            }
            let time: CFTimeInterval = 0.62
            CATransaction.begin()
            CATransaction.setCompletionBlock { [weak self] in
                MainActor.assumeIsolated {
                    guard let self, self.shown == figures else { return }
                    CALayer.still {
                        self.bottom.contents = self.pictures.bottom
                        self.leaf.isHidden = true
                    }
                }
            }
            // It falls as a card does: slowly off its stop, faster, then a small rebound at the foot.
            let fall = CAKeyframeAnimation(keyPath: "transform.rotation.x")
            fall.values = [0, Double.pi, Double.pi * 0.965, Double.pi]
            fall.keyTimes = [0, 0.74, 0.86, 1]
            fall.timingFunctions = [CAMediaTimingFunction(controlPoints: 0.55, 0.02, 0.95, 0.62), CAMediaTimingFunction(name: .easeOut), CAMediaTimingFunction(name: .easeIn)]
            fall.duration = time
            leaf.add(fall, forKey: "fall")
            func shade(_ layer: CALayer, _ values: [Double], _ times: [NSNumber]) {
                let change = CAKeyframeAnimation(keyPath: "opacity")
                change.values = values
                change.keyTimes = times
                change.duration = time
                layer.add(change, forKey: "shade")
            }
            shade(frontShade, [0, 0.55, 0.55], [0, 0.5, 1])
            shade(backShade, [0.55, 0.55, 0, 0], [0, 0.5, 0.74, 1])
            shade(bottomShade, [0, 0, 0.45, 0.45], [0, 0.2, 0.74, 1])
            CATransaction.commit()
        }

        // MARK: Drawing

        /// The two halves of a card with its figures across them.
        private static func halves(_ text: String, side: CGFloat, scale: CGFloat, colour: ClockColour) -> (CGImage?, CGImage?) {
            let tones = colour.card
            let card = Canvas.image(size: CGSize(width: side, height: side), scale: scale) { context in
                context.scaleBy(x: side, y: side)
                let gap: CGFloat = 0.0042
                for up in [true, false] {
                    context.scoped {
                        context.clip(to: CGRect(x: -0.5, y: up ? gap : -0.5, width: 1, height: 0.5 - gap))
                        let shape = CGPath(roundedRect: CGRect(x: -0.5, y: -0.5, width: 1, height: 1), cornerWidth: 0.085, cornerHeight: 0.085, transform: nil)
                        context.addPath(shape)
                        context.clip()
                        // Light falls from above: each half is lighter at its top, the upper one lighter still.
                        let light = colour.isLight ? CGFloat(0.4) : 0.085
                        context.fillLinear(up ? [(0, tones.face.lit(light).cg()), (1, tones.face.cg())] : [(0, tones.face.lit(light * 0.35).cg()), (1, tones.face.shaded(0.22).cg())],
                                           from: CGPoint(x: 0, y: up ? 0.5 : 0), to: CGPoint(x: 0, y: up ? 0 : -0.5))
                        context.draw(text, font: figures, size: 1.02, colour: tones.figure.cg(), at: .zero)
                        // The upper half of the figures leans away from the light.
                        if up { context.fillLinear([(0, CGColor(gray: 0, alpha: 0)), (1, CGColor(gray: 0, alpha: 0.20))], from: CGPoint(x: 0, y: 0.18), to: .zero) }
                        // The edge of the card catches the light.
                        context.setFillColor(CGColor(gray: 1, alpha: colour.isLight ? 0.55 : 0.13))
                        if up {
                            context.addPath(shape)
                            context.addPath(CGPath(roundedRect: CGRect(x: -0.5, y: -0.505, width: 1, height: 1), cornerWidth: 0.085, cornerHeight: 0.085, transform: nil))
                            context.fillPath(using: .evenOdd)
                        } else {
                            context.fill(CGRect(x: -0.5, y: -gap - 0.0030, width: 1, height: 0.0030))
                        }
                    }
                }
            }
            guard let card else { return (nil, nil) }
            let half = card.height / 2
            return (card.cropping(to: CGRect(x: 0, y: 0, width: card.width, height: half)),
                    card.cropping(to: CGRect(x: 0, y: card.height - half, width: card.width, height: half)))
        }

        private static let figures: NSFont = {
            // Narrow and strong, as the figures printed on real flaps.
            let base = NSFont.systemFont(ofSize: 100, weight: .semibold, width: .compressed)
            let fixed = base.fontDescriptor.addingAttributes([.featureSettings: [[
                NSFontDescriptor.FeatureKey.typeIdentifier: kNumberSpacingType, .selectorIdentifier: kMonospacedNumbersSelector,
            ]]])
            return NSFont(descriptor: fixed, size: 100) ?? base
        }()

        /// The two pins the cards turn on.
        private static func axle(side: CGFloat, scale: CGFloat) -> CGImage? {
            Canvas.image(size: CGSize(width: side * 1.04, height: side * 0.16), scale: scale) { context in
                context.scaleBy(x: side, y: side)
                for x in [-0.503, 0.503] as [CGFloat] {
                    let pin = CGRect(x: x - 0.0135, y: -0.058, width: 0.027, height: 0.116)
                    context.scoped {
                        context.addPath(CGPath(roundedRect: pin, cornerWidth: 0.008, cornerHeight: 0.008, transform: nil))
                        context.clip()
                        context.fillLinear([(0, CGColor(gray: 0.34, alpha: 1)), (0.45, CGColor(gray: 0.62, alpha: 1)), (1, CGColor(gray: 0.10, alpha: 1))],
                                           from: CGPoint(x: 0, y: 0.058), to: CGPoint(x: 0, y: -0.058))
                    }
                }
            }
        }
    }
}
