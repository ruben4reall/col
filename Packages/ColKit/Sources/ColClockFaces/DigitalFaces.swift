import AppKit
import QuartzCore

/// The time, large and quiet, the date above it the way the lock screen sets it. The minute changes with a slow
/// cross-fade.
@MainActor
final class QuietFace: Face {
    let layer = CALayer()
    private let settings: ClockSettings
    private let time = CALayer()
    private let date = CALayer()
    private var place: (size: CGSize, scale: CGFloat) = (.zero, 2)
    private var shown: (time: String, date: String) = ("", "")

    init(settings: ClockSettings) {
        self.settings = settings
        layer.addSublayer(time)
        layer.addSublayer(date)
    }

    func build(size: CGSize, scale: CGFloat, time: ClockTime) {
        place = (size, scale)
        shown = ("", "")
        show(time, animated: false)
    }

    func show(_ now: ClockTime, animated: Bool) {
        let text = (ClockText.short(now), settings.showsDate ? ClockText.longDate(now.date) : "")
        guard text != shown else { return }
        shown = text
        let height = min(place.size.width, place.size.height * 1.6) * 0.2
        let numbers = Words.image(text.0, font: .rounded(.semibold), size: height, tone: Tone(white: 0.92), scale: place.scale)
        let words = Words.image(text.1, font: .systemFont(ofSize: 100, weight: .semibold), size: max(9, height * 0.14), tone: Tone(white: 0.55), scale: place.scale)
        CALayer.still {
            if animated {
                let fade = CATransition()
                fade.type = .fade
                fade.duration = 0.8
                fade.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
                time.add(fade, forKey: "minute")
            }
            time.carry(numbers.image, size: numbers.size, scale: place.scale)
            date.carry(words.image, size: words.size, scale: place.scale)
            time.position = CGPoint(x: 0, y: settings.showsDate ? -height * 0.12 : 0)
            date.position = CGPoint(x: 0, y: height * 0.56)
        }
    }

    func setNight(_ night: Bool, duration: TimeInterval) {
        layer.fade(to: night ? 0.42 : 1, duration: duration)
    }
}

/// The hours over the minutes, filling the height of the screen.
@MainActor
final class GiantFace: Face {
    let layer = CALayer()
    private let settings: ClockSettings
    private let hours = CALayer()
    private let minutes = CALayer()
    private let date = CALayer()
    private var place: (size: CGSize, scale: CGFloat) = (.zero, 2)
    private var shown: [String] = []

    init(settings: ClockSettings) {
        self.settings = settings
        [hours, minutes, date].forEach(layer.addSublayer)
    }

    func build(size: CGSize, scale: CGFloat, time: ClockTime) {
        place = (size, scale)
        shown = []
        show(time, animated: false)
    }

    func show(_ now: ClockTime, animated: Bool) {
        let text = [ClockText.hour(now, padded: true), ClockText.twoDigits(now.minute), settings.showsDate ? ClockText.longDate(now.date) : ""]
        guard text != shown else { return }
        let before = shown
        shown = text
        let side = min(place.size.height, place.size.width * 0.78)
        // Figures are seven tenths of their font's size high: two rows and their gap fill eight tenths of the side, with
        // the date above them when it shows.
        let size = side * (settings.showsDate ? 0.5 : 0.56)
        let rows = settings.showsDate ? (0.152, -0.238) : (0.205, -0.220)
        let figures = settings.colour.figures
        let middle = figures.top.mixed(with: figures.foot, 0.48)
        let words = Words.image(text[2], font: .systemFont(ofSize: 100, weight: .semibold), size: max(7, side * 0.024), tone: figures.top.mixed(with: figures.foot, 0.35), scale: place.scale)
        CALayer.still {
            for (index, (row, foot)) in [(hours, figures.top), (minutes, middle)].enumerated() where before.isEmpty || before[index] != text[index] {
                let numbers = Words.image(text[index], font: .rounded(.heavy), size: size, tone: foot, to: index == 0 ? middle : figures.foot, scale: place.scale)
                if animated, !before.isEmpty {
                    let fade = CATransition()
                    fade.type = .fade
                    fade.duration = 0.9
                    fade.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
                    row.add(fade, forKey: "change")
                }
                row.carry(numbers.image, size: numbers.size, scale: place.scale)
                row.position = CGPoint(x: 0, y: side * (index == 0 ? rows.0 : rows.1))
            }
            date.carry(words.image, size: words.size, scale: place.scale)
            date.position = CGPoint(x: 0, y: side * 0.392)
            date.isHidden = !settings.showsDate
        }
    }

    func setNight(_ night: Bool, duration: TimeInterval) {
        layer.fade(to: night ? 0.36 : 1, duration: duration)
    }
}

extension NSFont {
    /// SF Pro Rounded, its figures all as wide, at the 100 points the drawing scales from.
    static func rounded(_ weight: NSFont.Weight) -> NSFont {
        let base = NSFont.monospacedDigitSystemFont(ofSize: 100, weight: weight)
        guard let descriptor = base.fontDescriptor.withDesign(.rounded) else { return base }
        return NSFont(descriptor: descriptor, size: 100) ?? base
    }
}

/// A line of text as a picture.
@MainActor
enum Words {
    static func image(_ text: String, font: NSFont, size: CGFloat, tone: Tone, to foot: Tone? = nil, scale: CGFloat) -> (image: CGImage?, size: CGSize) {
        guard !text.isEmpty else { return (nil, .zero) }
        let width = (text as NSString).size(withAttributes: [.font: font]).width * size / 100
        let canvas = CGSize(width: (width + size * 0.3).rounded(.up), height: (size * 1.3).rounded(.up))
        let image = Canvas.image(size: canvas, scale: scale) { context in
            guard let foot else {
                context.draw(text, font: font, size: size, colour: tone.cg(), at: .zero)
                return
            }
            context.beginTransparencyLayer(auxiliaryInfo: nil)
            context.draw(text, font: font, size: size, colour: CGColor(gray: 1, alpha: 1), at: .zero)
            context.setBlendMode(.sourceIn)
            context.fillLinear([(0, tone.cg()), (1, foot.cg())], from: CGPoint(x: 0, y: size * 0.36), to: CGPoint(x: 0, y: -size * 0.36))
            context.endTransparencyLayer()
        }
        return (image, canvas)
    }
}
