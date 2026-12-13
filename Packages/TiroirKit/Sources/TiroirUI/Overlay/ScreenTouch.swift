import AppKit

extension NSScreen {
    /// A screen of this Mac takes touch: a panel then also closes as it loses the keyboard, since a finger elsewhere
    /// reaches no event monitor. Asked by name, as the property is new in macOS 27.
    public static var anyTakesTouch: Bool {
        screens.contains { screen in
            screen.responds(to: NSSelectorFromString("touchCapabilities")) && (screen.value(forKey: "touchCapabilities") as? NSNumber)?.intValue ?? 0 != 0
        }
    }
}
