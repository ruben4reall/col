import AppKit
import QuartzCore
import ScreenSaver

/// Col's screen saver: the time, large and quiet on black, the date above it the way the lock screen sets it. The
/// minute changes with a slow cross-fade, and the clock drifts a few points every minute so no pixel holds it for
/// hours. It wakes once a second and draws nothing in between.
@objc(ColClockView)
final class ColClockView: ScreenSaverView {
    private let clock = CALayer()
    private let time = CATextLayer()
    private let date = CATextLayer()
    private var shownMinute = -1
    private var drift = CGPoint.zero
    nonisolated(unsafe) private var stopObserver: NSObjectProtocol?

    override init?(frame: NSRect, isPreview: Bool) {
        super.init(frame: frame, isPreview: isPreview)
        animationTimeInterval = 1
        let root = CALayer()
        root.backgroundColor = NSColor.black.cgColor
        layer = root
        wantsLayer = true
        for text in [time, date] {
            text.alignmentMode = .center
            text.truncationMode = .none
            text.isWrapped = false
            clock.addSublayer(text)
        }
        root.addSublayer(clock)
        // The system keeps a screen saver's process alive after it ends on recent macOS, and starts a new view each
        // time; without this, every past clock would keep ticking in the background.
        stopObserver = DistributedNotificationCenter.default().addObserver(
            forName: Notification.Name("com.apple.screensaver.willstop"), object: nil, queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated {
                guard let self, !self.isPreview else { return }
                self.stopAnimation()
            }
        }
    }

    required init?(coder: NSCoder) {
        super.init(coder: coder)
    }

    deinit {
        if let stopObserver { DistributedNotificationCenter.default().removeObserver(stopObserver) }
    }

    override func viewDidChangeBackingProperties() {
        super.viewDidChangeBackingProperties()
        let scale = window?.backingScaleFactor ?? 2
        for text in [time, date] { text.contentsScale = scale }
    }

    override func startAnimation() {
        super.startAnimation()
        shownMinute = -1
        update(animated: false)
    }

    override func animateOneFrame() {
        update(animated: true)
    }

    override func resize(withOldSuperviewSize oldSize: NSSize) {
        super.resize(withOldSuperviewSize: oldSize)
        shownMinute = -1
        update(animated: false)
    }

    // MARK: Drawing

    private func update(animated: Bool) {
        let now = Date()
        let minute = Calendar.current.component(.minute, from: now)
        guard minute != shownMinute else { return }
        let first = shownMinute == -1
        shownMinute = minute

        let side = min(bounds.width, bounds.height * 1.6)
        let timeSize = (side * 0.2).rounded()
        let dateSize = max(9, (timeSize * 0.14).rounded())
        let timeFont = Self.font(size: timeSize, weight: .semibold, rounded: true)
        let dateFont = Self.font(size: dateSize, weight: .semibold, rounded: false)

        let timeText = NSAttributedString(string: Self.timeFormatter.string(from: now), attributes: [
            .font: timeFont,
            .foregroundColor: NSColor(white: 1, alpha: 0.92),
            .kern: -timeSize * 0.02,
        ])
        let dateText = NSAttributedString(string: Self.dateFormatter.string(from: now).capitalizedFirst, attributes: [
            .font: dateFont,
            .foregroundColor: NSColor(white: 1, alpha: 0.55),
        ])

        // The new minute fades in over the old one; the first one simply appears.
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        if animated && !first {
            let fade = CATransition()
            fade.type = .fade
            fade.duration = 0.8
            fade.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
            time.add(fade, forKey: "minute")
        }
        time.string = timeText
        date.string = dateText

        let timeHeight = ceil(timeFont.ascender - timeFont.descender)
        let dateHeight = ceil(dateFont.ascender - dateFont.descender)
        let width = bounds.width
        let gap = (dateSize * 0.2).rounded()
        let height = timeHeight + gap + dateHeight
        clock.bounds = CGRect(x: 0, y: 0, width: width, height: height)
        time.frame = CGRect(x: 0, y: 0, width: width, height: timeHeight)
        date.frame = CGRect(x: 0, y: timeHeight + gap, width: width, height: dateHeight)
        CATransaction.commit()

        // A small step aside every minute, slow enough that nobody sees it move.
        let reach = isPreview ? 0 : min(bounds.width, bounds.height) * 0.03
        drift = CGPoint(x: CGFloat.random(in: -reach...reach), y: CGFloat.random(in: -reach...reach))
        let target = CGPoint(x: bounds.midX + drift.x, y: bounds.midY + drift.y + timeHeight * 0.04)
        if animated && !first {
            CATransaction.begin()
            CATransaction.setAnimationDuration(6)
            CATransaction.setAnimationTimingFunction(CAMediaTimingFunction(name: .easeInEaseOut))
            clock.position = target
            CATransaction.commit()
        } else {
            CATransaction.begin()
            CATransaction.setDisableActions(true)
            clock.position = target
            CATransaction.commit()
        }
    }

    private static func font(size: CGFloat, weight: NSFont.Weight, rounded: Bool) -> NSFont {
        let base = NSFont.monospacedDigitSystemFont(ofSize: size, weight: weight)
        guard rounded, let descriptor = base.fontDescriptor.withDesign(.rounded) else { return base }
        return NSFont(descriptor: descriptor, size: size) ?? base
    }

    /// Hours and minutes in the Mac's own 12 or 24 hour style, without AM or PM, as the lock screen shows them.
    private static let timeFormatter: DateFormatter = {
        let formatter = DateFormatter()
        let pattern = DateFormatter.dateFormat(fromTemplate: "jmm", options: 0, locale: .current) ?? "H:mm"
        // Quoted parts are literal text: French writes "HH 'h' mm", whose h is not a 12 hour clock.
        let fields = pattern.split(separator: "'", omittingEmptySubsequences: false).enumerated()
            .filter { $0.offset.isMultiple(of: 2) }.map(\.element).joined()
        formatter.dateFormat = fields.contains(where: { "hK".contains($0) }) ? "h:mm" : "H:mm"
        return formatter
    }()

    /// The weekday, the day and the month, in the Mac's language.
    private static let dateFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.setLocalizedDateFormatFromTemplate("EEEEdMMMM")
        return formatter
    }()
}

private extension String {
    /// "mercredi 9 décembre" reads as a title on its own line: "Mercredi 9 décembre".
    var capitalizedFirst: String {
        guard let first else { return self }
        return first.uppercased() + dropFirst()
    }
}
