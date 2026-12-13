import ColCore
import Foundation

/// macOS's own battery, Wi-Fi, Bluetooth and sound icons, taken out of the menu bar while the one icon shows the same,
/// and put back as they were when it no longer does. Only when the person asks.
///
/// macOS keeps a number for each in the preferences of Control Centre, for this Mac only, and macOS 27 follows them as
/// they change. They are the ones its own settings write.
@MainActor
struct ReplacedIcons {
    struct Store {
        var read: (String) -> Int?
        var write: (String, Int?) -> Void
        /// What each icon Col took out was set to before, kept across launches: Col can end without putting them back.
        var former: () -> [String: Int]
        var remember: ([String: Int]) -> Void
    }

    /// Earlier versions of macOS wait for a restart before they follow: there, the person uses macOS's own switches.
    static var isOffered: Bool { if #available(macOS 27, *) { true } else { false } }

    static let names: [MacReading: String] = [.battery: "Battery", .wifi: "WiFi", .bluetooth: "Bluetooth", .volume: "Sound"]
    /// "Don't Show in Menu Bar".
    static let out = 24
    /// Stands for a setting that was never made.
    static let unset = -1

    var store = Store.controlCentre

    /// Takes out the icons of `readings`, and puts back the others Col had taken out.
    func replace(_ readings: Set<MacReading>) {
        let wanted = Set(readings.compactMap { Self.names[$0] })
        let before = store.former()
        var former = before
        for (name, value) in before where !wanted.contains(name) {
            // Changed since, in macOS's settings: the person's choice stands.
            if store.read(name) == Self.out { store.write(name, value == Self.unset ? nil : value) }
            former[name] = nil
        }
        for name in wanted where former[name] == nil {
            let value = store.read(name)
            // Out already, and not by Col: nothing to take out, nothing to put back.
            guard value != Self.out else { continue }
            former[name] = value ?? Self.unset
        }
        // Written down first: ended in between, Col still knows what to put back.
        if former != before { store.remember(former) }
        for name in wanted where before[name] == nil && former[name] != nil { store.write(name, Self.out) }
    }
}

extension ReplacedIcons.Store {
    static var controlCentre: Self {
        let domain = "com.apple.controlcenter" as CFString
        return Self(
            read: { name in
                CFPreferencesCopyValue(name as CFString, domain, kCFPreferencesCurrentUser, kCFPreferencesCurrentHost) as? Int
            },
            write: { name, value in
                CFPreferencesSetValue(name as CFString, value as CFNumber?, domain, kCFPreferencesCurrentUser, kCFPreferencesCurrentHost)
                CFPreferencesSynchronize(domain, kCFPreferencesCurrentUser, kCFPreferencesCurrentHost)
            },
            former: { Preferences.oneIconTakenOut },
            remember: { Preferences.oneIconTakenOut = $0 })
    }
}
