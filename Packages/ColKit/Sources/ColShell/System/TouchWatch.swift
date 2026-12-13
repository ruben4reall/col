import AppKit

/// Notices fingers on a view of a screen that takes touch (macOS 27), without ever taking one from what is under them.
///
/// macOS turns a touch into the click, the scroll or the drag an existing view understands, so the island answers a
/// finger as it answers the pointer. What it lacks is the pointer's leaving: no hover ends when the finger lifts.
@MainActor
final class TouchWatch: NSObject, NSGestureRecognizerDelegate {
    private let onTouch: () -> Void

    init(_ view: NSView, onTouch: @escaping () -> Void) {
        self.onTouch = onTouch
        super.init()
        guard #available(macOS 27, *) else { return }
        let recognizer = NSClickGestureRecognizer()
        // Fingers only: no button of a mouse.
        recognizer.buttonMask = 0
        recognizer.allowedTouchTypes = .direct
        recognizer.delegate = self
        view.addGestureRecognizer(recognizer)
    }

    func gestureRecognizer(_ gestureRecognizer: NSGestureRecognizer, shouldReceive touch: NSTouch) -> Bool {
        onTouch()
        return false
    }
}
