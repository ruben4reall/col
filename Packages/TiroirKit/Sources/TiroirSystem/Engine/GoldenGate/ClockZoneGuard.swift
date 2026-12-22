import AppKit

/// Keeps Notification Center working on macOS 27 (spec 4.4, The clock).
///
/// While MenuBarAgent holds a restriction, a click on the clock does not open Notification Center, and MenuBarAgent
/// decides at the press, so lifting the restriction then is too late. The guard lifts it while the pointer rests on
/// the clock and puts it back half a second after the pointer leaves. It watches the pointer only while something is
/// hidden, through a global mouse-move monitor, which needs no permission. Technique from MenuBarHider (MIT),
/// rewritten.
///
/// A monitor hears every move, a hundred a second, and each one costs far more than reading where the pointer is: it
/// was most of what Col asked of the processor while the Mac was in use. So the monitor only wakes the guard. Once the
/// pointer moves it goes, and the guard looks for itself, as rarely as the distance to the clock allows; when the
/// pointer has rested a while the monitor comes back, and nothing runs.
@available(macOS 26, *)
@MainActor
public final class ClockZoneGuard {
    /// Called with true when the pointer arrives on the clock, false half a second after it leaves.
    public var onChange: (@MainActor (Bool) -> Void)?
    /// The clock and the room around it, in window server coordinates; nil means the trailing 240 points.
    public var clockFrame: CGRect?

    public private(set) var isOverClock = false
    /// Waits for the pointer to move; nil while the guard follows it.
    private var monitor: Any?
    /// The next look, while the pointer moves.
    private var look: Timer?
    private var lastPointer = CGPoint.zero
    private var movedAt: TimeInterval = 0
    private var leaving: Task<Void, Never>?

    static let defaultZoneWidth: CGFloat = 240
    static let margin: CGFloat = 24
    static let grace: Duration = .milliseconds(500)
    /// Faster than a hand flicks a pointer, in points per second.
    nonisolated static let pointerSpeed: CGFloat = 8000
    /// The longest and the shortest time between two looks.
    nonisolated static let slowest: TimeInterval = 0.12
    nonisolated static let quickest: TimeInterval = 1.0 / 60
    /// Still for this long, the pointer is no longer followed: the monitor waits for it to move again.
    nonisolated static let stillness: TimeInterval = 2

    public init() {}

    public private(set) var isActive = false
    /// True while the guard looks for itself, false while the monitor waits for the pointer to move.
    var isFollowing: Bool { look != nil }

    isolated deinit {
        if let monitor { NSEvent.removeMonitor(monitor) }
        look?.invalidate()
        leaving?.cancel()
    }

    public func start() {
        guard !isActive else { return }
        isActive = true
        waitForMove()
        update()
    }

    public func stop() {
        isActive = false
        if let monitor { NSEvent.removeMonitor(monitor) }
        monitor = nil
        look?.invalidate()
        look = nil
        leaving?.cancel()
        leaving = nil
        if isOverClock {
            isOverClock = false
            onChange?(false)
        }
    }

    private func waitForMove() {
        guard isActive, monitor == nil else { return }
        look?.invalidate()
        look = nil
        monitor = NSEvent.addGlobalMonitorForEvents(matching: [.mouseMoved, .leftMouseDragged]) { [weak self] _ in
            Task { @MainActor in self?.follow() }
        }
    }

    /// The pointer moves: the monitor has done its work.
    func follow() {
        guard isActive, look == nil else { return }
        if let monitor { NSEvent.removeMonitor(monitor) }
        monitor = nil
        lastPointer = NSEvent.mouseLocation
        movedAt = ProcessInfo.processInfo.systemUptime
        update()
        lookLater()
    }

    private func lookLater() {
        let pause = Self.pause(distance: Self.distance(from: lastPointer, clock: clockFrame))
        let timer = Timer(timeInterval: pause, repeats: false) { [weak self] _ in
            MainActor.assumeIsolated { self?.looked() }
        }
        timer.tolerance = pause / 4
        RunLoop.main.add(timer, forMode: .common)
        look = timer
    }

    private func looked() {
        guard isActive else { return }
        let pointer = NSEvent.mouseLocation, now = ProcessInfo.processInfo.systemUptime
        if pointer != lastPointer {
            lastPointer = pointer
            movedAt = now
            update()
        }
        if now - movedAt > Self.stillness {
            waitForMove()
        } else {
            lookLater()
        }
    }

    /// Time until the next look: no longer than the pointer needs to reach the clock.
    nonisolated static func pause(distance: CGFloat?) -> TimeInterval {
        guard let distance else { return slowest }
        return min(max(TimeInterval(distance / pointerSpeed), quickest), slowest)
    }

    /// How far a pointer (AppKit coordinates) is from the clock's part of the nearest menu bar; nil without a screen.
    static func distance(from pointer: CGPoint, clock: CGRect?) -> CGFloat? {
        NSScreen.screens.map { screen in
            let zone = zone(on: screen, clock: clock)
            return hypot(max(zone.minX - pointer.x, 0, pointer.x - zone.maxX), max(zone.minY - pointer.y, 0, pointer.y - zone.maxY))
        }.min()
    }

    func update() {
        let inside = Self.contains(pointer: NSEvent.mouseLocation, clock: clockFrame)
        if inside {
            leaving?.cancel()
            leaving = nil
            if !isOverClock {
                isOverClock = true
                onChange?(true)
            }
        } else if isOverClock, leaving == nil {
            leaving = Task { [weak self] in
                try? await Task.sleep(for: Self.grace)
                guard let self, !Task.isCancelled else { return }
                self.leaving = nil
                self.isOverClock = false
                self.onChange?(false)
            }
        }
    }

    /// Whether the pointer (AppKit coordinates) is on the clock's part of a menu bar.
    static func contains(pointer: CGPoint, clock: CGRect?) -> Bool {
        guard let screen = NSScreen.screens.first(where: { NSMouseInRect(pointer, $0.frame, false) }) else { return false }
        let zone = zone(on: screen, clock: clock)
        return pointer.y >= zone.minY && pointer.x >= zone.minX && pointer.x <= zone.maxX
    }

    /// The clock's part of a screen's menu bar, in AppKit coordinates.
    private static func zone(on screen: NSScreen, clock: CGRect?) -> CGRect {
        let bottom = screen.visibleFrame.maxY - 1, right = screen.frame.maxX
        let left = clock.map { ScreenCoordinates.appKitRect(fromWindowServer: $0).minX - margin } ?? right - defaultZoneWidth
        return CGRect(x: min(left, right), y: bottom, width: max(right - left, 0), height: max(screen.frame.maxY - bottom, 0))
    }
}
