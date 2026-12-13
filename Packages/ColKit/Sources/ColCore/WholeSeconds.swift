import Foundation

extension Double {
    /// A duration in whole seconds, to the nearest. `Int(_:)` stops the app on a number that has none (infinite, not a
    /// number, past 64 bits), and a player or a lyrics server can send any: those read as the nearest one that makes
    /// sense, zero for no number at all.
    public var wholeSeconds: Int {
        guard !isNaN else { return 0 }
        return Int(Swift.min(Swift.max(self, -1e12), 1e12).rounded())
    }
}
