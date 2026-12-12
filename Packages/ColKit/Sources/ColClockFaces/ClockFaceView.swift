import AppKit
import QuartzCore

/// A clock that fills its view: the screen saver shows it over the whole screen, Col's settings in a small one.
@MainActor
public final class ClockFaceView: NSView {
    /// The lights: as the settings say for the hour it is, or held on or off to show one or the other.
    public enum Lighting: Equatable { case automatic, day, night }

    public private(set) var settings: ClockSettings
    /// What the picture face is drawn from.
    public private(set) var art: ClockArt?
    public var lighting: Lighting = .automatic { didSet { if lighting != oldValue { light(duration: 1.6) } } }
    /// A time held still, for a small picture of a face.
    public var heldTime: Date? { didSet { if heldTime != oldValue { show(animated: false); run() } } }
    /// Whether the clock steps aside a little every minute, so no pixel holds it for hours.
    public var drifts = false
    /// At night, the clock first shows in the light, then the lights go out.
    public var startsLit = false

    private let wall = CAGradientLayer()
    private let stage = CALayer()
    private var face: (any Face)?
    private var shownMinute = -1
    private var isNight = false
    private var running = false
    private var built = CGSize.zero
    private var litUntil: CFTimeInterval = 0

    public init(frame: NSRect, settings: ClockSettings, art: ClockArt? = nil) {
        self.settings = settings
        self.art = art
        super.init(frame: frame)
        let root = CALayer()
        root.backgroundColor = CGColor(gray: 0, alpha: 1)
        root.masksToBounds = true
        layer = root
        wantsLayer = true
        wall.type = .radial
        wall.startPoint = CGPoint(x: 0.5, y: 0.62)
        wall.endPoint = CGPoint(x: 1.18, y: 1.5)
        // A dark plaster wall, lit from above.
        wall.colors = [0.225, 0.150, 0.065].map { Tone($0 * 1.03, $0, $0 * 0.965).cg() }
        wall.locations = [0, 0.45, 1]
        root.addSublayer(wall)
        root.addSublayer(stage)
        rebuild()
    }

    /// Other settings, or another picture.
    public func show(_ settings: ClockSettings, art: ClockArt?) {
        guard settings != self.settings || art?.picture.day !== self.art?.picture.day else { return }
        self.settings = settings
        self.art = art
        rebuild()
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError() }

    private var scale: CGFloat { window?.backingScaleFactor ?? NSScreen.main?.backingScaleFactor ?? 2 }
    private var now: ClockTime { ClockTime(heldTime ?? Date()) }

    public override func viewDidChangeBackingProperties() {
        super.viewDidChangeBackingProperties()
        rebuild()
    }

    public override func layout() {
        super.layout()
        if bounds.size != built { rebuild() }
    }

    public override func setFrameSize(_ newSize: NSSize) {
        super.setFrameSize(newSize)
        if newSize != built { rebuild() }
    }

    /// A photograph over the whole screen: it brings its own wall.
    private var isPhoto: Bool { settings.face == .picture && settings.picture?.shape == .full && art != nil }

    /// Draws the face again, for new settings or a new size.
    private func rebuild() {
        guard bounds.width > 1, bounds.height > 1 else { return }
        built = bounds.size
        let next: any Face = switch settings.face {
        case .quiet: QuietFace(settings: settings)
        case .giant: GiantFace(settings: settings)
        case .flip: FlipFace(settings: settings)
        case .picture where isPhoto: PhotoFace(picture: settings.picture ?? ClockPicture(id: ""), art: art!, glow: settings.glow)
        case .wall, .pilot, .picture: AnalogFace(settings: settings, art: art)
        }
        next.build(size: bounds.size, scale: scale, time: now)
        next.show(now, animated: false)
        CALayer.still {
            face?.layer.removeFromSuperlayer()
            stage.addSublayer(next.layer)
            stage.position = CGPoint(x: bounds.midX, y: bounds.midY)
            wall.frame = bounds
            wall.isHidden = !settings.face.isAnalog || isPhoto
        }
        face = next
        shownMinute = now.minute
        isNight = false
        light(duration: 0)
        run()
    }

    // MARK: Running

    public func start() {
        running = true
        if startsLit { litUntil = CACurrentMediaTime() + 2.5 }
        rebuild()
    }

    public func stop() {
        running = false
        run()
    }

    private func run() {
        face?.run(running && heldTime == nil, at: now)
    }

    /// Once a second: the hands and the figures, and once a minute the place and the light.
    public func tick() {
        show(animated: true)
        light(duration: 3)
        guard now.minute != shownMinute else { return }
        shownMinute = now.minute
        // Once a minute, the second hand is set right again.
        run()
        guard drifts else { return }
        let reach = min(bounds.width, bounds.height) * (settings.face == .giant ? 0.012 : 0.025)
        CATransaction.begin()
        CATransaction.setAnimationDuration(6)
        CATransaction.setAnimationTimingFunction(CAMediaTimingFunction(name: .easeInEaseOut))
        stage.position = CGPoint(x: bounds.midX + .random(in: -reach...reach), y: bounds.midY + .random(in: -reach...reach))
        CATransaction.commit()
    }

    private func show(animated: Bool) {
        face?.show(now, animated: animated && heldTime == nil)
    }

    private func light(duration: TimeInterval) {
        let night = switch lighting {
        case .day: false
        case .night: true
        case .automatic: settings.night.isNight(at: now.date) && CACurrentMediaTime() >= litUntil
        }
        guard night != isNight else { return }
        isNight = night
        wall.fade(to: night ? 0 : 1, duration: duration)
        face?.setNight(night, duration: duration)
    }

    public override func isAccessibilityElement() -> Bool { true }
    public override func accessibilityRole() -> NSAccessibility.Role? { .image }
    public override func accessibilityLabel() -> String? { "\(ClockText.short(now)), \(ClockText.longDate(now.date))" }
}

extension ClockFaceView {
    /// The view as it looks now, drawn away from the screen: for tests and pictures.
    public func picture(scale: CGFloat) -> CGImage? {
        guard let layer else { return nil }
        return Canvas.image(size: bounds.size, scale: scale) { context in
            context.translateBy(x: -bounds.width / 2, y: -bounds.height / 2)
            layer.render(in: context)
        }
    }
}
