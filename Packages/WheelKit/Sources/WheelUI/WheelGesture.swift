import AppKit
import WheelEngine

/// The key that opens each wheel during a drag.
public struct WheelKeys: Equatable, Sendable {
    /// The keys a wheel can have. Each is one that typing does not use on its own.
    public enum Key: String, CaseIterable, Codable, Sendable {
        case shift, command, control, option

        public var flag: NSEvent.ModifierFlags {
            switch self {
            case .shift: .shift
            case .command: .command
            case .control: .control
            case .option: .option
            }
        }

        public var sign: String {
            switch self {
            case .shift: "⇧"
            case .command: "⌘"
            case .control: "⌃"
            case .option: "⌥"
            }
        }
    }

    public var keys: [WheelMode: Key]

    public init(_ keys: [WheelMode: Key]) { self.keys = keys }

    /// ⌃ for the actions: ⌥ in the middle of a drag already means "copy" in the Finder.
    public static let standard = WheelKeys([.convert: .shift, .tools: .command, .actions: .control])

    /// The wheel of the only key among these; two keys at once are someone else's shortcut.
    func mode(for flags: NSEvent.ModifierFlags) -> WheelMode? {
        let pressed = keys.filter { flags.contains($0.value.flag) }
        return pressed.count == 1 ? pressed.first?.key : nil
    }
}

/// Tells a file drag and the tap of a wheel's key from everything else a pressed button can be. It only decides: what
/// it is told at each step comes from `DragWatch`, or from a test.
struct WheelGesture {
    struct Input {
        var time: TimeInterval
        var buttonDown: Bool
        var location: CGPoint
        var flags: NSEvent.ModifierFlags = []
        var escape = false
        /// `changeCount` of the drag pasteboard: it moves when a drag begins.
        var count: Int
    }

    enum Event: Equatable {
        case open(WheelMode, [URL])
        case close
        /// The button is up: the watch can sleep.
        case ended
    }

    /// A press that hardly moves is a click.
    static let slop: CGFloat = 5
    /// The pasteboard's count moves before its files are on it: an empty one is asked again for this long.
    static let patience: TimeInterval = 0.4

    var keys = WheelKeys.standard
    /// The files on the drag pasteboard, read once per drag.
    var files: () -> [URL] = { [] }
    /// A drag that starts here is not one of files to work on (the Dock's icons are files too).
    var isIgnored: (CGPoint) -> Bool = { _ in false }

    private var origin: CGPoint = .zero
    private var count = 0
    private var ignored = false
    private var moved = false
    private var dragged: [URL]?
    private var countMoved: TimeInterval?
    private var flags: NSEvent.ModifierFlags = []
    private var escaped = false
    private var armed: WheelMode?
    private var shown: WheelMode?
    private(set) var isPressed = false

    /// The button went down. `count` is the pasteboard's count before any drag this press could start.
    mutating func press(at point: CGPoint, flags: NSEvent.ModifierFlags, count: Int) {
        origin = point
        self.count = count
        ignored = isIgnored(point)
        moved = false
        dragged = nil
        countMoved = nil
        self.flags = flags
        escaped = false
        // A key already held as the mouse goes down opens its wheel as soon as the drag starts. Not ⌃: pressing with it
        // is a right click.
        let held = keys.mode(for: flags)
        armed = flags.contains(.control) ? nil : held
        shown = nil
        isPressed = true
    }

    mutating func step(_ input: Input) -> Event? {
        guard isPressed else { return nil }
        guard input.buttonDown else {
            isPressed = false
            return .ended
        }
        if !moved, hypot(input.location.x - origin.x, input.location.y - origin.y) >= Self.slop { moved = true }
        if dragged == nil, !ignored, input.count != count {
            let found = files(), since = countMoved ?? input.time
            countMoved = since
            if !found.isEmpty || input.time - since >= Self.patience { dragged = found }
        }

        // The key that has just gone down decides, whatever else is held: pressing another wheel's key switches to it.
        let tapped = keys.mode(for: input.flags.subtracting(flags))
        flags = input.flags
        if let tapped { armed = tapped }

        let escape = input.escape && !escaped
        escaped = input.escape
        if escape {
            armed = nil
            guard shown != nil else { return nil }
            shown = nil
            return .close
        }
        guard moved, !ignored, let dragged, !dragged.isEmpty, let armed else { return nil }
        // The same key again puts the wheel away.
        if let tapped, tapped == shown {
            self.armed = nil
            shown = nil
            return .close
        }
        guard armed != shown else { return nil }
        shown = armed
        return .open(armed, dragged)
    }

    /// Nothing more to learn from this press: it is not a file drag.
    var isHopeless: Bool { ignored || dragged?.isEmpty == true }
}
