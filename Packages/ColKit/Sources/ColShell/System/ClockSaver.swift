import AppKit

/// Col's clock screen saver. It ships inside Col and is copied to ~/Library/Screen Savers when asked, from Settings,
/// Col Clock; once there, Col keeps that copy at its own version.
@MainActor
public enum ClockSaver {
    static let name = "Col Clock"

    /// The copy inside Col.
    static var bundled: URL? { Bundle.main.url(forResource: name, withExtension: "saver") }

    /// Where the system looks for the screen savers of this user.
    static var installed: URL? {
        FileManager.default.urls(for: .libraryDirectory, in: .userDomainMask).first?
            .appendingPathComponent("Screen Savers", isDirectory: true)
            .appendingPathComponent("\(name).saver", isDirectory: true)
    }

    static var isAvailable: Bool { bundled != nil }

    static var isInstalled: Bool {
        installed.map { FileManager.default.fileExists(atPath: $0.path) } ?? false
    }

    /// Copies it into place, over an older copy. False when it could not.
    @discardableResult
    static func install() -> Bool {
        guard let bundled, let installed else { return false }
        let manager = FileManager.default
        do {
            try manager.createDirectory(at: installed.deletingLastPathComponent(), withIntermediateDirectories: true)
            if manager.fileExists(atPath: installed.path) { try manager.removeItem(at: installed) }
            try manager.copyItem(at: bundled, to: installed)
            return true
        } catch {
            return false
        }
    }

    /// Moves it to the Trash.
    static func remove() {
        guard let installed, FileManager.default.fileExists(atPath: installed.path) else { return }
        NSWorkspace.shared.recycle([installed])
    }

    /// As Col opens: an installed copy older than Col's own is replaced. A development build leaves it alone.
    public static func refreshIfInstalled() {
        guard !AppLocation.isDevelopmentBuild, isInstalled, let bundled, let installed,
              version(of: bundled) != version(of: installed) else { return }
        install()
    }

    /// System Settings, where the screen saver is chosen.
    static func openSettings() {
        guard let url = URL(string: "x-apple.systempreferences:com.apple.Wallpaper-Settings.extension") else { return }
        NSWorkspace.shared.open(url)
    }

    /// Read from the file itself: `Bundle` would remember the copy it saw first.
    private static func version(of saver: URL) -> String? {
        let info = saver.appendingPathComponent("Contents/Info.plist")
        return NSDictionary(contentsOf: info)?["CFBundleVersion"] as? String
    }
}
