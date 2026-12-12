import AppKit
import QuartzCore

/// The photograph of a clock over the whole screen, with its hands put back in motion: those cut out of the same
/// photograph when it comes with them, Col's own otherwise. Its night is a photograph too, which replaces the day's.
@MainActor
final class PhotoFace: Face {
    let layer = CALayer()
    private let picture: ClockPicture
    private let art: ClockArt
    private let glow: ClockGlow
    private let body = Part()
    private var hands: [(name: String, part: Part)] = []

    private struct Part {
        let shadow = CALayer(), day = CALayer(), night = CALayer()
        var all: [CALayer] { [shadow, day, night] }
    }

    /// The picture goes a little past the screen, so it can drift without showing its edge.
    private static let margin: CGFloat = 1.07

    init(picture: ClockPicture, art: ClockArt, glow: ClockGlow) {
        self.picture = picture
        self.art = art
        self.glow = glow
        for name in picture.dials.map(\.shows.rawValue) where art.hands[name] != nil { hands.append((name, Part())) }
        hands += [("hour", Part()), ("minute", Part())]
        for part in [body] + hands.map(\.part) {
            part.all.forEach(layer.addSublayer)
            part.night.opacity = 0
            part.all.forEach { $0.minificationFilter = .trilinear }
        }
    }

    func build(size: CGSize, scale: CGFloat, time: ClockTime) {
        let width = CGFloat(art.picture.day.width), height = CGFloat(art.picture.day.height)
        // Points to a pixel of the picture: it covers the screen.
        let fill = max(size.width / width, size.height / height) * Self.margin * picture.zoom
        let place = CGPoint(x: picture.x * size.height / 2, y: picture.y * size.height / 2)
        CALayer.still {
            carry(body, art.picture, fill: fill)
            body.all.forEach { $0.position = place }
            for (name, part) in hands {
                if let hand = art.hands[name] {
                    carry(part, hand, fill: fill)
                    part.shadow.contents = Self.shadow(of: hand.day, blur: height * 0.0055)
                } else {
                    draw(part, name == "hour" ? .hour : .minute, size: size, scale: scale)
                }
                part.shadow.bounds = part.day.bounds
                var axis = place
                if let dial = picture.dials.first(where: { $0.shows.rawValue == name }) {
                    axis.x += dial.x * height / 2 * fill
                    axis.y += dial.y * height / 2 * fill
                }
                // The light comes from above, on the left; the long hands stand higher over the dial than the small.
                let lift = height * fill * (name == "hour" || name == "minute" ? 0.0042 : 0.0018)
                part.day.position = axis
                part.night.position = axis
                part.shadow.position = CGPoint(x: axis.x + lift * 0.75, y: axis.y - lift)
            }
        }
    }

    private func carry(_ part: Part, _ images: ClockArt.Part, fill: CGFloat) {
        for (layer, image) in [(part.day, images.day), (part.night, images.night)] {
            layer.contents = image
            layer.bounds = CGRect(x: 0, y: 0, width: CGFloat(images.day.width) * fill, height: CGFloat(images.day.height) * fill)
        }
    }

    /// A hand of Col's, for a photograph that has lost its own.
    private func draw(_ part: Part, _ hand: DialArtist.Hand, size: CGSize, scale: CGFloat) {
        let artist = DialArtist(style: .picture, radius: (min(size.width, size.height) * 0.48).rounded(), scale: scale, colour: .black, glow: glow, placement: picture)
        part.day.carry(artist.hand(hand), size: artist.handCanvas, scale: scale)
        part.night.carry(artist.handGlow(hand), size: artist.handCanvas, scale: scale)
        part.shadow.contents = artist.handShadow(hand)
    }

    private static func shadow(of hand: CGImage, blur: CGFloat) -> CGImage? {
        let width = CGFloat(hand.width), height = CGFloat(hand.height)
        return Canvas.image(size: CGSize(width: width, height: height), scale: 1) { context in
            context.setShadow(offset: CGSize(width: width * 2, height: 0), blur: blur, color: CGColor(gray: 0, alpha: 0.62))
            context.draw(hand, in: CGRect(x: -width * 2.5, y: -height / 2, width: width, height: height))
        }
    }

    func show(_ time: ClockTime, animated: Bool) {
        CALayer.still {
            for (name, part) in hands {
                let angle: Double = switch name {
                case "hour": time.hourAngle
                case "minute": time.minuteAngle
                default: (picture.dials.first { $0.shows.rawValue == name }?.turn(at: time.date) ?? 0) * 2 * .pi
                }
                part.all.forEach { $0.transform = CATransform3DMakeRotation(-angle, 0, 0, 1) }
            }
        }
    }

    func setNight(_ night: Bool, duration: TimeInterval) {
        body.night.fade(to: night ? 1 : 0, duration: duration)
        // Without a night of its own, the picture only dims.
        if art.picture.night == nil { body.day.fade(to: night ? 0.10 : 1, duration: duration) }
        for (name, part) in hands {
            let hasNight = art.hands[name].map { $0.night != nil } ?? false
            part.day.fade(to: night ? (hasNight ? 0 : 0.10) : 1, duration: duration)
            part.night.fade(to: night ? 1 : 0, duration: duration)
            part.shadow.fade(to: night ? 0 : 1, duration: duration)
        }
    }
}
