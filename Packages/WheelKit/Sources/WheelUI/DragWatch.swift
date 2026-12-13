import AppKit
import WheelEngine

/// Sees a file being dragged, in any app, and the key tapped meanwhile. It asks for no permission: a monitor of mouse
/// presses, which macOS grants to all, wakes it; then, only while the button is down, it looks sixty times a second at
/// the button, the keys and the drag pasteboard's count. At rest nothing runs.
@MainActor
final class DragWatch {
    var onEvent: ((WheelGesture.Event) -> Void)?
    var keys: WheelKeys {
        get { gesture.keys }
        set { gesture.keys = newValue }
    }

    private var gesture = WheelGesture()
    private let pasteboard = NSPasteboard(name: .drag)
    private var monitors: [Any] = []
    private var timer: Timer?
    /// The pasteboard's count as the last press ended.
    private var restingCount: Int?
    private static let escape: CGKeyCode = 53
    private static let flags: NSEvent.ModifierFlags = [.shift, .command, .control, .option]

    init() {
        let pasteboard = pasteboard
        gesture.files = {
            pasteboard.readObjects(forClasses: [NSURL.self], options: [.urlReadingFileURLsOnly: true]) as? [URL] ?? []
        }
        gesture.isIgnored = { point in MainActor.assumeIsolated { DockArea.contains(point) } }
    }

    var isRunning: Bool { !monitors.isEmpty }

    func start() {
        guard monitors.isEmpty else { return }
        // Other apps' presses, and Col's own (a file dragged out of the island).
        if let global = NSEvent.addGlobalMonitorForEvents(matching: .leftMouseDown, handler: { [weak self] event in
            MainActor.assumeIsolated { self?.pressed(event) }
        }) { monitors.append(global) }
        if let local = NSEvent.addLocalMonitorForEvents(matching: .leftMouseDown, handler: { [weak self] event in
            MainActor.assumeIsolated { self?.pressed(event) }
            return event
        }) { monitors.append(local) }
    }

    func stop() {
        monitors.forEach { NSEvent.removeMonitor($0) }
        monitors = []
        sleep()
    }

    private func pressed(_ event: NSEvent) {
        let now = pasteboard.changeCount
        // Told late, after a busy moment, the drag may have begun already: the count from before tells it has.
        let late = ProcessInfo.processInfo.systemUptime - event.timestamp > 0.05
        let count = late ? restingCount ?? now : now
        let point = event.window.map { $0.convertPoint(toScreen: event.locationInWindow) } ?? event.locationInWindow
        gesture.press(at: point, flags: event.modifierFlags.intersection(Self.flags), count: count)
        guard timer == nil else { return }
        let timer = Timer(timeInterval: 1.0 / 60, repeats: true) { [weak self] _ in MainActor.assumeIsolated { self?.look() } }
        timer.tolerance = 0.004
        // A drag keeps the run loop in a mode of its own.
        RunLoop.main.add(timer, forMode: .common)
        self.timer = timer
    }

    private func look() {
        let input = WheelGesture.Input(
            time: ProcessInfo.processInfo.systemUptime,
            buttonDown: NSEvent.pressedMouseButtons & 1 != 0,
            location: NSEvent.mouseLocation,
            flags: NSEvent.modifierFlags.intersection(Self.flags),
            escape: CGEventSource.keyState(.combinedSessionState, key: Self.escape),
            count: pasteboard.changeCount
        )
        let event = gesture.step(input)
        if event == .ended || gesture.isHopeless { sleep() }
        if let event { onEvent?(event) }
    }

    private func sleep() {
        timer?.invalidate()
        timer = nil
        restingCount = pasteboard.changeCount
    }
}

/// Where the Dock is: its icons drag as files, and none of them asks for a wheel.
@MainActor
enum DockArea {
    static func contains(_ point: CGPoint) -> Bool {
        guard let screen = NSScreen.screens.first(where: { $0.frame.insetBy(dx: -1, dy: -1).contains(point) }) else { return false }
        let edge = UserDefaults(suiteName: "com.apple.dock")?.string(forKey: "orientation")
        return contains(point, frame: screen.frame, visible: screen.visibleFrame, edge: edge)
    }

    /// The Dock takes its room off the visible frame; hidden, it takes a few points at most, and is out of reach.
    nonisolated static func contains(_ point: CGPoint, frame: CGRect, visible: CGRect, edge: String?) -> Bool {
        switch edge {
        case "left": point.x < visible.minX
        case "right": point.x > visible.maxX
        default: point.y < visible.minY
        }
    }
}
