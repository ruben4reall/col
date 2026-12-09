import AppKit

/// A borderless panel above the menu bar that never takes focus from the app the user is working in.
final class IslandPanel: NSPanel {
    init() {
        super.init(
            contentRect: .zero,
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )
        isOpaque = false
        backgroundColor = .clear
        hasShadow = false
        isMovable = false
        hidesOnDeactivate = false
        isReleasedWhenClosed = false
        animationBehavior = .none
        // Above the menu bar, on every Space, and over full screen apps.
        level = NSWindow.Level(rawValue: NSWindow.Level.mainMenu.rawValue + 3)
        collectionBehavior = [.canJoinAllSpaces, .stationary, .fullScreenAuxiliary, .ignoresCycle]
    }

    /// True while the island takes the keyboard: a field types in it, such as the question to an AI, or a click or the
    /// shortcut opened it for the arrows. The panel then becomes key without activating Col, as Spotlight does, and
    /// gives the keyboard back when the island closes.
    var acceptsKeyboard = false

    override var canBecomeKey: Bool { acceptsKeyboard }

    /// Called whenever the panel stops being key: Escape, the island closing, or a click in another app.
    var onResignKey: (() -> Void)?

    override func resignKey() {
        super.resignKey()
        onResignKey?()
    }
    override var canBecomeMain: Bool { false }

    /// Keys the island answers itself while it has the keyboard and no field is typing: true when handled.
    var onKeyDown: ((NSEvent) -> Bool)?
    /// A click in the island, before what was clicked has it: a button that opens a window, such as Settings, then
    /// takes the keyboard from the island rather than the other way round.
    var onMouseDown: (() -> Void)?

    override func sendEvent(_ event: NSEvent) {
        if event.type == .keyDown, !(firstResponder is NSText), onKeyDown?(event) == true { return }
        if event.type == .leftMouseDown { onMouseDown?() }
        super.sendEvent(event)
    }

    /// AppKit pushes windows below the menu bar; the island lives in it.
    override func constrainFrameRect(_ frameRect: NSRect, to screen: NSScreen?) -> NSRect { frameRect }
}
