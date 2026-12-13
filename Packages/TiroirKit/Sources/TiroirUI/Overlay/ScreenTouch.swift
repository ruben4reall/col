import AppKit

extension NSScreen {
    /// A screen of this Mac takes touch: a panel then also closes as it loses the keyboard, since a finger elsewhere
    /// reaches no event monitor. The property came with macOS 27: built with an older Xcode, no screen takes touch.
    public static var anyTakesTouch: Bool {
        #if compiler(>=6.4)
        guard #available(macOS 27, *) else { return false }
        return screens.contains { !$0.touchCapabilities.isEmpty }
        #else
        return false
        #endif
    }
}
