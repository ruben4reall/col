import AppKit

/// Col's extension for Zen (docs/browser.md): the browser's downloads in the island, with their name, their progress
/// and the time left. The extension reaches Col through `colctl`, which the browser starts as its native messaging host
/// once a manifest names it. Connecting writes that manifest where Zen and Firefox look for it, then hands the extension
/// to Zen, which asks before installing it.
@MainActor
enum BrowserBridge {
    static let hostName = "ch.rubencatalao.col"
    static let extensionID = "col@rubencatalao.ch"
    static let zenBundleIdentifier = "app.zen-browser.zen"
    /// The prefix `colctl` gives the extension's activities, then the extension's own: `browser-download-12`.
    static let downloadPrefix = "browser-download-"

    static var zen: URL? { NSWorkspace.shared.urlForApplication(withBundleIdentifier: zenBundleIdentifier) }

    /// The extension, packed when Col is built.
    static var package: URL? { Bundle.main.url(forResource: "Col", withExtension: "xpi") }

    /// The command the browser starts.
    static var command: URL { Bundle.main.bundleURL.appendingPathComponent("Contents/Helpers/colctl") }

    /// Firefox reads its hosts in Application Support, Mozilla; Zen in the same place or in its own folder: both get
    /// the manifest, Zen's only where Zen keeps its profiles.
    static func manifestFolders(home: URL = FileManager.default.homeDirectoryForCurrentUser) -> [URL] {
        let support = home.appendingPathComponent("Library/Application Support")
        var folders = [support.appendingPathComponent("Mozilla/NativeMessagingHosts")]
        let zen = support.appendingPathComponent("zen")
        if FileManager.default.fileExists(atPath: zen.path) {
            folders.append(zen.appendingPathComponent("NativeMessagingHosts"))
        }
        return folders
    }

    static func manifest(command: URL) -> Data {
        let manifest: [String: Any] = [
            "name": hostName,
            "description": "Col",
            "path": command.path,
            "type": "stdio",
            "allowed_extensions": [extensionID],
        ]
        return (try? JSONSerialization.data(withJSONObject: manifest, options: [.prettyPrinted, .sortedKeys])) ?? Data()
    }

    /// True when a manifest names this copy of Col's command.
    static func isConnected(home: URL = FileManager.default.homeDirectoryForCurrentUser, command: URL = command) -> Bool {
        manifestFolders(home: home).contains { folder in
            let file = folder.appendingPathComponent("\(hostName).json")
            guard let data = try? Data(contentsOf: file),
                  let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else { return false }
            return object["path"] as? String == command.path
        }
    }

    static func writeManifests(home: URL = FileManager.default.homeDirectoryForCurrentUser, command: URL = command) throws {
        for folder in manifestFolders(home: home) {
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            try manifest(command: command).write(to: folder.appendingPathComponent("\(hostName).json"), options: .atomic)
        }
    }

    static func removeManifests(home: URL = FileManager.default.homeDirectoryForCurrentUser) {
        for folder in manifestFolders(home: home) {
            try? FileManager.default.removeItem(at: folder.appendingPathComponent("\(hostName).json"))
        }
    }

    /// Settings, Live Activities, Connect Zen: the manifest, then the extension opened in Zen.
    static func connect() throws {
        try writeManifests()
        guard let package, let zen else { return }
        NSWorkspace.shared.open([package], withApplicationAt: zen, configuration: NSWorkspace.OpenConfiguration())
    }

    /// At launch: a Col that moved, or was renamed, points the manifests at its own command again.
    static func refreshIfConnected() {
        let home = FileManager.default.homeDirectoryForCurrentUser
        let named = manifestFolders(home: home).contains {
            FileManager.default.fileExists(atPath: $0.appendingPathComponent("\(hostName).json").path)
        }
        guard named, !isConnected(home: home) else { return }
        try? writeManifests(home: home)
    }
}
