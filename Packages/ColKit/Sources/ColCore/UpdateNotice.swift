import Foundation

/// The island's last word about a newer version of the app: which one, and when. The same version is mentioned again
/// only after a few days, a newer one right away.
public struct UpdateNotice: Equatable, Codable, Sendable {
    public static let interval: TimeInterval = 3 * 86_400

    public var version: String
    public var shown: Date

    public init(version: String, shown: Date) {
        self.version = version
        self.shown = shown
    }

    /// How long until `version` may be mentioned; zero when it may be now. A clock set back does not silence it.
    public static func delay(for version: String, after last: UpdateNotice?, now: Date) -> TimeInterval {
        guard let last, last.version == version, last.shown <= now else { return 0 }
        return max(0, interval - now.timeIntervalSince(last.shown))
    }
}
