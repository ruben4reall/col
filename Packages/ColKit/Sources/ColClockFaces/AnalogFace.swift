import AppKit
import QuartzCore

/// A clock with hands, on its wall. The parts are pictures; the hands turn, and by night the metal goes dark while the
/// paint glows.
@MainActor
final class AnalogFace: Face {
    let layer = CALayer()
    private let settings: ClockSettings
    private let art: ClockArt?
    private let body = CALayer()
    private let bodyGlow = CALayer()
    private var hands: [DialArtist.Hand: Parts] = [:]
    private var day = 0
    private var place: (size: CGSize, scale: CGFloat)?

    /// The three pictures of a hand. They turn together; the shadow stays below the hand.
    private struct Parts {
        let shadow = CALayer(), metal = CALayer(), glow = CALayer()
        var all: [CALayer] { [shadow, metal, glow] }
    }

    /// What is left of the metal in the dark, as eyes used to it see it.
    private static let moonlight: Float = 0.085

    init(settings: ClockSettings, art: ClockArt?) {
        self.settings = settings
        self.art = art
        layer.addSublayer(body)
        layer.addSublayer(bodyGlow)
        for hand in DialArtist.Hand.allCases where hand != .second || settings.showsSeconds {
            let parts = Parts()
            hands[hand] = parts
            parts.all.forEach(layer.addSublayer)
        }
        bodyGlow.opacity = 0
        hands.values.forEach { $0.glow.opacity = 0 }
    }

    private func artist(size: CGSize, scale: CGFloat, date: Date) -> DialArtist {
        let style: DialArtist.Style = switch settings.face { case .pilot: .pilot; case .picture: .picture; default: .wall }
        return DialArtist(style: style, radius: (min(size.width, size.height) * 0.425).rounded(), scale: scale,
                          colour: settings.colour, glow: settings.glow, showsDate: settings.showsDate, date: date,
                          art: art, placement: settings.picture ?? ClockPicture(id: ""))
    }

    func build(size: CGSize, scale: CGFloat, time: ClockTime) {
        place = (size, scale)
        day = Calendar.current.component(.day, from: time.date)
        let artist = artist(size: size, scale: scale, date: time.date)
        CALayer.still {
            body.carry(artist.clock(), size: artist.canvas, scale: scale)
            bodyGlow.carry(artist.dialGlow(), size: artist.canvas, scale: scale)
            for (hand, parts) in hands {
                let canvas = artist.handCanvas
                parts.shadow.carry(artist.handShadow(hand), size: canvas, scale: scale)
                parts.metal.carry(artist.hand(hand), size: canvas, scale: scale)
                parts.glow.carry(artist.handGlow(hand), size: canvas, scale: scale)
                // The higher the hand, the further its shadow.
                let height: CGFloat = switch hand { case .hour: 0.012; case .minute: 0.018; case .second: 0.024 }
                parts.shadow.position = CGPoint(x: 0, y: -artist.radius * height)
            }
        }
    }

    func show(_ time: ClockTime, animated: Bool) {
        if settings.showsDate, let place, day != 0, Calendar.current.component(.day, from: time.date) != day {
            day = Calendar.current.component(.day, from: time.date)
            let clock = artist(size: place.size, scale: place.scale, date: time.date).clock()
            CALayer.still { body.contents = clock }
        }
        CALayer.still {
            hands[.hour]?.all.forEach { $0.transform = Self.turned(time.hourAngle) }
            hands[.minute]?.all.forEach { $0.transform = Self.turned(time.minuteAngle) }
            // While it runs, the animation holds the second hand, not this.
            hands[.second]?.all.forEach { $0.transform = Self.turned(time.secondAngle) }
        }
    }

    private static func turned(_ angle: Double) -> CATransform3D { CATransform3DMakeRotation(-angle, 0, 0, 1) }

    func setNight(_ night: Bool, duration: TimeInterval) {
        // The metal goes first; the paint, which was glowing all along, comes out as the eye gets used to the dark.
        body.fade(to: night ? Self.moonlight : 1, duration: duration)
        bodyGlow.fade(to: night ? 1 : 0, duration: duration, delay: night ? duration * 0.25 : 0)
        for parts in hands.values {
            parts.metal.fade(to: night ? Self.moonlight : 1, duration: duration)
            parts.shadow.fade(to: night ? 0 : 1, duration: duration)
            parts.glow.fade(to: night ? 1 : 0, duration: duration, delay: night ? duration * 0.25 : 0)
        }
    }

    /// The second hand advances eight times a second, as a mechanical movement does: it looks alive, and the screen is
    /// drawn again eight times a second rather than at every frame.
    func run(_ running: Bool, at time: ClockTime) {
        guard let parts = hands[.second] else { return }
        for layer in parts.all {
            layer.removeAnimation(forKey: "seconds")
            guard running else { continue }
            let beats = 8 * 60
            let turn = CAKeyframeAnimation(keyPath: "transform.rotation.z")
            turn.values = (0..<beats).map { -Double($0) / Double(beats) * 2 * .pi }
            turn.keyTimes = (0...beats).map { NSNumber(value: Double($0) / Double(beats)) }
            turn.calculationMode = .discrete
            turn.duration = 60
            turn.repeatCount = .infinity
            turn.timeOffset = time.second
            turn.isRemovedOnCompletion = false
            layer.add(turn, forKey: "seconds")
        }
    }
}
