import AppKit
import QuartzCore

/// What a face must do for the view that carries it.
@MainActor
protocol Face: AnyObject {
    /// Holds everything the face draws, centred on its own origin.
    var layer: CALayer { get }
    /// Draws the parts for a place of `size` points.
    func build(size: CGSize, scale: CGFloat, time: ClockTime)
    /// Puts the time on the face. `animated`: the figures change the way the face changes them.
    func show(_ time: ClockTime, animated: Bool)
    /// The lights, on or off, over `duration` seconds.
    func setNight(_ night: Bool, duration: TimeInterval)
    /// The seconds run by themselves between two calls to `show`, or stand still.
    func run(_ running: Bool, at time: ClockTime)
}

extension Face {
    func run(_ running: Bool, at time: ClockTime) {}
}

extension CALayer {
    /// Changes layers without the half second of animation Core Animation adds to everything.
    static func still(_ change: () -> Void) {
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        change()
        CATransaction.commit()
    }

    /// Goes to an opacity over a time, from wherever it is.
    func fade(to value: Float, duration: TimeInterval, delay: TimeInterval = 0) {
        let from = presentation()?.opacity ?? opacity
        CALayer.still { opacity = value }
        guard duration > 0, from != value else { removeAnimation(forKey: "fade"); return }
        let fade = CABasicAnimation(keyPath: "opacity")
        fade.fromValue = from
        fade.toValue = value
        fade.duration = duration
        fade.beginTime = delay > 0 ? CACurrentMediaTime() + delay : 0
        fade.fillMode = .backwards
        fade.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
        add(fade, forKey: "fade")
    }

    /// Shows a picture drawn for a size, at that size, around the layer's position.
    func carry(_ image: CGImage?, size: CGSize, scale: CGFloat) {
        contents = image
        contentsScale = scale
        bounds = CGRect(origin: .zero, size: size)
    }
}
