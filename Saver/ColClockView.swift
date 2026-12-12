import AppKit
import ScreenSaver

/// Col's screen saver: the clock chosen in Col's settings, over the whole screen. The clock drifts a few points every
/// minute so no pixel holds it for hours, and wakes once a second.
///
/// The system runs it in a process of its own, which may read the disk but knows nothing of Col: the settings and the
/// user's picture come from files Col writes, read again when they change.
@objc(ColClockView)
final class ColClockView: ScreenSaverView {
    private let store = ClockStore()
    private var clock: ClockFaceView?
    private var stamp: [Date?] = []
    nonisolated(unsafe) private var stopObserver: NSObjectProtocol?

    override init?(frame: NSRect, isPreview: Bool) {
        super.init(frame: frame, isPreview: isPreview)
        animationTimeInterval = 1
        stamp = store.stamp
        let settings = store.load()
        let clock = ClockFaceView(frame: bounds, settings: settings, art: Self.art(settings, in: store))
        clock.autoresizingMask = [.width, .height]
        clock.drifts = !isPreview
        // In the evening the clock is seen for a moment before the lights go out on it.
        clock.startsLit = !isPreview
        addSubview(clock)
        self.clock = clock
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

    private static func art(_ settings: ClockSettings, in store: ClockStore) -> ClockArt? {
        settings.face == .picture ? store.art(for: settings.picture) : nil
    }

    override func startAnimation() {
        super.startAnimation()
        clock?.start()
    }

    override func stopAnimation() {
        super.stopAnimation()
        clock?.stop()
    }

    override func animateOneFrame() {
        let now = store.stamp
        if now != stamp {
            stamp = now
            let settings = store.load()
            clock?.show(settings, art: Self.art(settings, in: store))
        }
        clock?.tick()
    }
}
