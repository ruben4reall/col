import Foundation
import ColCore
import WheelEngine
import WheelUI

/// How fast the island moves.
enum MotionStyle: String, CaseIterable, Identifiable {
    case snappy, standard, relaxed
    var id: String { rawValue }
    /// Multiplies every perceptual duration.
    var factor: Double {
        switch self {
        case .snappy: 0.78
        case .standard: 1
        case .relaxed: 1.3
        }
    }
}

/// How the open island meets the desktop, as macOS lets you choose for Liquid Glass.
enum IslandGlass: String, CaseIterable, Identifiable {
    /// Clear glass that bends what is behind it like a thick lens, and catches the light at its edges.
    case liquid
    /// A light blur of what is behind the island, a little dimmed: the most see-through.
    case transparent
    /// Apple's Liquid Glass, frosted.
    case tinted
    /// The all-black island.
    case off
    var id: String { rawValue }
}

/// User settings, stored in the standard defaults.
enum Preferences {
    private static var defaults: UserDefaults { .standard }

    /// Posted after any setting changes.
    static let didChange = Notification.Name("ColPreferencesDidChange")

    private static func bool(_ key: String, default fallback: Bool) -> Bool {
        defaults.object(forKey: key) == nil ? fallback : defaults.bool(forKey: key)
    }

    /// Col opens with its intro: light around the notch, the island swelling out of it, waves, and a chime.
    static var playsIntro: Bool {
        get { bool("playsIntro", default: true) }
        set { defaults.set(newValue, forKey: "playsIntro"); changed() }
    }

    /// The intro's chime, with its picture. Off unless chosen: a sound nobody asked for, each time Col opens, is noise.
    static var playsIntroSound: Bool {
        get { bool("playsIntroSound", default: false) }
        set { defaults.set(newValue, forKey: "playsIntroSound"); changed() }
    }

    /// Replace the volume and brightness displays of macOS with Col's. Needs the Accessibility permission.
    static var replacesSystemHUD: Bool {
        get { bool("replacesSystemHUD", default: true) }
        set { defaults.set(newValue, forKey: "replacesSystemHUD"); changed() }
    }

    static var showsMicrophoneAndCamera: Bool {
        get { bool("showsMicrophoneAndCamera", default: true) }
        set { defaults.set(newValue, forKey: "showsMicrophoneAndCamera"); changed() }
    }

    /// The microphone and camera stay in the island as long as they are in use. Off (the default), the island says
    /// which app started for a few seconds, and macOS's own indicator in the menu bar carries on.
    static var keepsPrivacyIndicator: Bool {
        get { bool("keepsPrivacyIndicator", default: false) }
        set { defaults.set(newValue, forKey: "keepsPrivacyIndicator"); changed() }
    }

    static var showsBattery: Bool {
        get { bool("showsBattery", default: true) }
        set { defaults.set(newValue, forKey: "showsBattery"); changed() }
    }

    static var showsAudioDevices: Bool {
        get { bool("showsAudioDevices", default: true) }
        set { defaults.set(newValue, forKey: "showsAudioDevices"); changed() }
    }

    /// Keep recent text copies, in memory only.
    static var keepsClipboardHistory: Bool {
        get { bool("keepsClipboardHistory", default: true) }
        set { defaults.set(newValue, forKey: "keepsClipboardHistory"); changed() }
    }

    /// Keep the island, and widgets under the clock, on the Lock Screen. Experimental: it relies on private APIs.
    static var showsOnLockScreen: Bool {
        get { bool("showsOnLockScreen", default: false) }
        set { defaults.set(newValue, forKey: "showsOnLockScreen"); changed() }
    }

    static var opensOnHover: Bool {
        get { bool("opensOnHover", default: true) }
        set { defaults.set(newValue, forKey: "opensOnHover"); changed() }
    }

    private static func changed() {
        NotificationCenter.default.post(name: didChange, object: nil)
    }

    // MARK: Island

    static var islandSize: IslandSize {
        get { IslandSize(rawValue: defaults.string(forKey: "islandSize") ?? "") ?? .small }
        set { defaults.set(newValue.rawValue, forKey: "islandSize"); changed() }
    }

    /// The open island melts from black into glass toward its lower edge (macOS 26 and later).
    static var islandGlass: IslandGlass {
        get { IslandGlass(rawValue: defaults.string(forKey: "islandGlass") ?? "") ?? .liquid }
        set { defaults.set(newValue.rawValue, forKey: "islandGlass"); changed() }
    }

    static var motionStyle: MotionStyle {
        get { MotionStyle(rawValue: defaults.string(forKey: "motionStyle") ?? "") ?? .standard }
        set { defaults.set(newValue.rawValue, forKey: "motionStyle"); changed() }
    }

    /// Seconds the pointer rests on the notch before the island opens by itself.
    static var hoverDelay: Double {
        get { defaults.object(forKey: "hoverDelay") == nil ? 0.18 : min(max(defaults.double(forKey: "hoverDelay"), 0), 1.5) }
        set { defaults.set(newValue, forKey: "hoverDelay"); changed() }
    }

    /// The model servers the user added, on this Mac or another machine. Their tokens live in the Keychain.
    static var aiServers: [ModelServer] {
        get { defaults.data(forKey: "aiServers").flatMap { try? JSONDecoder().decode([ModelServer].self, from: $0) } ?? [] }
        set { defaults.set(try? JSONEncoder().encode(newValue), forKey: "aiServers"); changed() }
    }

    /// Which running things the closed island shows first, when several run at once. Alerts and brief displays always
    /// come before them.
    static var activityRanking: [ActivitySource] {
        get {
            let saved = (defaults.stringArray(forKey: "activityRanking") ?? []).compactMap(ActivitySource.init(rawValue:))
            return ActivitySource.completed(saved)
        }
        set { defaults.set(newValue.map(\.rawValue), forKey: "activityRanking"); changed() }
    }

    /// The pages of the open island, in tab order. Islet 1 kept a list of its optional pages instead: the first launch
    /// of 2.0 makes it the first deck, with the prompter and the AI apps added (NameChange), so an update keeps the
    /// island as it was. Until a deck is saved, the list reads the same way.
    static var pageDeck: PageDeck {
        get {
            if let data = defaults.data(forKey: "pageDeck"), let deck = try? JSONDecoder().decode(PageDeck.self, from: data) {
                return deck.validated()
            }
            if let legacy = defaults.stringArray(forKey: "enabledPages") {
                return PageDeck.migrating(enabledPages: legacy)
            }
            return .standard
        }
        set {
            defaults.set(try? JSONEncoder().encode(newValue.validated()), forKey: "pageDeck")
            changed()
        }
    }

    /// The battery's page was added to the deck once, on a Mac with a battery (3.3): removed by the user, it stays
    /// removed.
    static var batteryPageOffered: Bool {
        get { bool("batteryPageOffered", default: false) }
        set { defaults.set(newValue, forKey: "batteryPageOffered") }
    }

    /// Keep the island out of screenshots and screen recordings.
    static var hiddenFromScreenCapture: Bool {
        get { bool("hiddenFromScreenCapture", default: false) }
        set { defaults.set(newValue, forKey: "hiddenFromScreenCapture"); changed() }
    }

    static var showsMediaActivity: Bool {
        get { bool("showsMediaActivity", default: true) }
        set { defaults.set(newValue, forKey: "showsMediaActivity"); changed() }
    }

    /// Off unless chosen: across an album the island would widen every three minutes or so.
    static var showsTrackChanges: Bool {
        get { bool("showsTrackChanges", default: false) }
        set { defaults.set(newValue, forKey: "showsTrackChanges"); changed() }
    }

    static var showsAgents: Bool {
        get { bool("showsAgents", default: true) }
        set { defaults.set(newValue, forKey: "showsAgents"); changed() }
    }

    /// Synced lyrics for what plays, looked up on LRCLIB.
    static var showsLyrics: Bool {
        get { bool("showsLyrics", default: true) }
        set { defaults.set(newValue, forKey: "showsLyrics"); changed() }
    }

    /// The line being sung, in the closed island's right wing.
    static var showsLyricsInClosedIsland: Bool {
        get { bool("showsLyricsInClosedIsland", default: false) }
        set { defaults.set(newValue, forKey: "showsLyricsInClosedIsland"); changed() }
    }

    /// A card with the battery when headphones connect.
    /// Off unless chosen: headphones that connect show in the closed island, and the large card stays for those who
    /// want it.
    static var showsDeviceCard: Bool {
        get { bool("showsDeviceCard", default: false) }
        set { defaults.set(newValue, forKey: "showsDeviceCard"); changed() }
    }

    /// The last time the island announced a newer Col.
    static var updateNotice: UpdateNotice? {
        get { defaults.data(forKey: "updateNotice").flatMap { try? JSONDecoder().decode(UpdateNotice.self, from: $0) } }
        set { defaults.set(try? JSONEncoder().encode(newValue), forKey: "updateNotice") }
    }

    /// Step aside while an app is in full screen; brief displays such as the volume still show.
    static var hidesInFullScreen: Bool {
        get { bool("hidesInFullScreen", default: true) }
        set { defaults.set(newValue, forKey: "hidesInFullScreen"); changed() }
    }

    /// How the island looks on a screen without a notch: one that floats by default, at rest in the menu bar as the
    /// iPhone's sits in its status bar.
    static var floatingStyle: FloatingStyle {
        get { FloatingStyle(rawValue: defaults.string(forKey: "floatingStyle") ?? "") ?? .island }
        set { defaults.set(newValue.rawValue, forKey: "floatingStyle"); changed() }
    }

    /// Under a notch, the island hangs from it, or floats below the menu bar (`.below`), for a Mac whose notch area
    /// is taken by something else.
    static var notchStyle: FloatingStyle {
        get { defaults.string(forKey: "notchStyle") == FloatingStyle.below.rawValue ? .below : .notch }
        set { defaults.set(newValue == .below ? FloatingStyle.below.rawValue : FloatingStyle.notch.rawValue, forKey: "notchStyle"); changed() }
    }

    /// Without a notch to hide behind, the resting island still shows: a small black pill, or Col's notch. Off, it
    /// appears only when something happens.
    static var showsIslandAtRest: Bool {
        get { bool("showsIslandAtRest", default: true) }
        set { defaults.set(newValue, forKey: "showsIslandAtRest"); changed() }
    }

    /// How far the closed island may reach on each side of the camera, at most: it never covers a menu or an icon
    /// anyway. 64, 100 (the default) or 140 points.
    static var wingLimit: CGFloat {
        get {
            guard defaults.object(forKey: "wingLimit") != nil else { return IslandLayout.standardWing }
            // Col 3.0 offered 96, 132 and 160: each choice keeps its meaning among the slimmer widths of 3.1.
            let stored = CGFloat(defaults.double(forKey: "wingLimit"))
            if stored <= 96 { return IslandLayout.narrowWing }
            if stored < IslandLayout.wideWing { return IslandLayout.standardWing }
            return IslandLayout.wideWing
        }
        set { defaults.set(Double(newValue), forKey: "wingLimit"); changed() }
    }

    /// Activities always sit beneath the camera, even when the menu bar leaves room beside it. Off, they go beneath
    /// only when it leaves none or cannot be read.
    static var activitiesBeneath: Bool {
        get { bool("activitiesBeneath", default: false) }
        set { defaults.set(newValue, forKey: "activitiesBeneath"); changed() }
    }

    /// Apps in front of which the island steps aside, as in full screen: brief displays and alerts still show.
    static var hiddenInApps: [String] {
        get { defaults.stringArray(forKey: "hiddenInApps") ?? [] }
        set { defaults.set(newValue, forKey: "hiddenInApps"); changed() }
    }

    /// "notch": the screen with the notch, or the built-in one; "main": the screen with the active window.
    static var displayChoice: String {
        get { defaults.string(forKey: "displayChoice") ?? "notch" }
        set { defaults.set(newValue, forKey: "displayChoice"); changed() }
    }

    /// Follow downloads in progress. Off by default: reading Downloads asks for a permission.
    static var watchesDownloads: Bool {
        get { bool("watchesDownloads", default: false) }
        set { defaults.set(newValue, forKey: "watchesDownloads"); changed() }
    }

    /// Control, Option, Command and I open and close the island.
    static var hotKeyEnabled: Bool {
        get { bool("hotKeyEnabled", default: true) }
        set { defaults.set(newValue, forKey: "hotKeyEnabled"); changed() }
    }

    // MARK: Your Mac at a glance

    /// The weather, from Open-Meteo. Off by default: it goes online, and asks for the location unless a city is typed.
    static var showsWeather: Bool {
        get { bool("showsWeather", default: false) }
        set { defaults.set(newValue, forKey: "showsWeather"); changed() }
    }

    /// The city typed in the settings; nil follows the Mac's location.
    static var weatherPlace: WeatherPlace? {
        get { defaults.data(forKey: "weatherPlace").flatMap { try? JSONDecoder().decode(WeatherPlace.self, from: $0) } }
        set { defaults.set(newValue.flatMap { try? JSONEncoder().encode($0) }, forKey: "weatherPlace"); changed() }
    }

    /// The keyboard backlight keys show their level in the notch, as volume and brightness do.
    /// Until it is set, it follows Replace the volume and brightness displays, so a Mac that kept the system's displays
    /// does not see its keys taken over.
    static var showsKeyboardBacklight: Bool {
        get { bool("showsKeyboardBacklight", default: replacesSystemHUD) }
        set { defaults.set(newValue, forKey: "showsKeyboardBacklight"); changed() }
    }

    /// Caps Lock turning on or off shows in the notch. Off by default: it watches the modifier keys.
    static var showsCapsLock: Bool {
        get { bool("showsCapsLock", default: false) }
        set { defaults.set(newValue, forKey: "showsCapsLock"); changed() }
    }

    /// A button mutes the Mac's default microphone from the island, and the island turns red while it is muted.
    static var mutesMicrophone: Bool {
        get { bool("mutesMicrophone", default: true) }
        set { defaults.set(newValue, forKey: "mutesMicrophone"); changed() }
    }

    /// Control, Option, Command and M mute or unmute the microphone. Off by default: a shortcut in every app is the
    /// user's to give.
    static var microphoneHotKeyEnabled: Bool {
        get { bool("microphoneHotKeyEnabled", default: false) }
        set { defaults.set(newValue, forKey: "microphoneHotKeyEnabled"); changed() }
    }

    /// A countdown in the closed island before the next event of the calendar.
    static var showsNextMeeting: Bool {
        get { bool("showsNextMeeting", default: true) }
        set { defaults.set(newValue, forKey: "showsNextMeeting"); changed() }
    }

    /// How many minutes before an event its countdown starts.
    static var meetingLeadMinutes: Int {
        get {
            let saved = defaults.integer(forKey: "meetingLeadMinutes")
            return saved == 0 ? 5 : min(max(saved, MeetingCountdown.leadRange.lowerBound), MeetingCountdown.leadRange.upperBound)
        }
        set { defaults.set(newValue, forKey: "meetingLeadMinutes"); changed() }
    }

    /// The battery of Bluetooth mice, keyboards and trackpads, and a word when one runs low.
    static var showsAccessoryBatteries: Bool {
        get { bool("showsAccessoryBatteries", default: true) }
        set { defaults.set(newValue, forKey: "showsAccessoryBatteries"); changed() }
    }

    /// Pomodoro in the Tools page and as a widget.
    static var showsPomodoro: Bool {
        get { bool("showsPomodoro", default: true) }
        set { defaults.set(newValue, forKey: "showsPomodoro"); changed() }
    }

    static var pomodoroPlan: PomodoroPlan {
        get { defaults.data(forKey: "pomodoroPlan").flatMap { try? JSONDecoder().decode(PomodoroPlan.self, from: $0) } ?? .standard }
        set { defaults.set(try? JSONEncoder().encode(newValue), forKey: "pomodoroPlan"); changed() }
    }

    /// Convert, resize, compress and read the text of files on the shelf, from their menu.
    static var shelfTools: Bool {
        get { bool("shelfTools", default: true) }
        set { defaults.set(newValue, forKey: "shelfTools"); changed() }
    }

    /// A search field above the recent copies.
    static var searchesClipboard: Bool {
        get { bool("searchesClipboard", default: true) }
        set { defaults.set(newValue, forKey: "searchesClipboard"); changed() }
    }

    /// The graphics processor's load on the System page.
    static var showsGPU: Bool {
        get { bool("showsGPU", default: true) }
        set { defaults.set(newValue, forKey: "showsGPU"); changed() }
    }

    // MARK: Connect and widgets

    /// Col Connect: the devices of the local network may push activities and widgets. Off until the user turns it on.
    static var connectEnabled: Bool {
        get { bool("connectEnabled", default: false) }
        set { defaults.set(newValue, forKey: "connectEnabled"); changed() }
    }

    /// Connect also answers addresses outside the local network, for a Mac reached through a VPN or a forwarded port.
    static var connectAllowsOutside: Bool {
        get { bool("connectAllowsOutside", default: false) }
        set { defaults.set(newValue, forKey: "connectAllowsOutside"); changed() }
    }

    /// The devices paired with Connect, without their tokens, which live in the Keychain. Saved without telling the
    /// island: the time a device was last seen changes with its requests and lays nothing out again.
    static var connectDevices: [ConnectDevice] {
        get { defaults.data(forKey: "connectDevices").flatMap { try? JSONDecoder().decode([ConnectDevice].self, from: $0) } ?? [] }
        set { defaults.set(try? JSONEncoder().encode(newValue), forKey: "connectDevices") }
    }

    /// The widgets read from an address. The values of their headers live in the Keychain.
    static var apiWidgets: [APIWidget] {
        get { defaults.data(forKey: "apiWidgets").flatMap { try? JSONDecoder().decode([APIWidget].self, from: $0) } ?? [] }
        set { defaults.set(try? JSONEncoder().encode(newValue), forKey: "apiWidgets"); changed() }
    }

    /// The addresses widgets' buttons may call, each one said yes to once (method and address).
    static var confirmedWidgetCalls: Set<String> {
        get { Set(defaults.stringArray(forKey: "confirmedWidgetCalls") ?? []) }
        set { defaults.set(newValue.sorted(), forKey: "confirmedWidgetCalls") }
    }

    // MARK: One icon

    /// Battery, Wi-Fi, volume and more folded into a single icon of the menu bar. Off until asked for: the menu bar is
    /// the person's, and macOS already has its own icons there.
    static var oneIconEnabled: Bool {
        get { bool("oneIcon.enabled", default: false) }
        set { defaults.set(newValue, forKey: "oneIcon.enabled"); changed() }
    }
    static var oneIconSetup: OneIconSetup {
        get { defaults.data(forKey: "oneIcon.setup").flatMap { try? JSONDecoder().decode(OneIconSetup.self, from: $0) } ?? OneIconSetup() }
        set { defaults.set(try? JSONEncoder().encode(newValue), forKey: "oneIcon.setup"); changed() }
    }
    static var oneIconSize: OneIconSize {
        get { OneIconSize(rawValue: defaults.string(forKey: "oneIcon.size") ?? "") ?? .medium }
        set { defaults.set(newValue.rawValue, forKey: "oneIcon.size"); changed() }
    }
    /// Unfolds into one icon per reading under the pointer.
    static var oneIconUnfolds: Bool {
        get { bool("oneIcon.unfolds", default: true) }
        set { defaults.set(newValue, forKey: "oneIcon.unfolds"); changed() }
    }
    /// Shows for a moment what just changed: the volume, the charger, headphones.
    static var oneIconMoments: Bool {
        get { bool("oneIcon.moments", default: true) }
        set { defaults.set(newValue, forKey: "oneIcon.moments"); changed() }
    }
    /// Takes macOS's own icons out of the menu bar for the readings the one icon shows. Off until asked for: they are
    /// macOS's settings.
    static var oneIconReplaces: Bool {
        get { bool("oneIcon.replaces", default: false) }
        set { defaults.set(newValue, forKey: "oneIcon.replaces"); changed() }
    }
    /// What macOS's icons were set to before Col took them out, by their names in Control Centre's preferences.
    static var oneIconTakenOut: [String: Int] {
        get { defaults.dictionary(forKey: "oneIcon.takenOut") as? [String: Int] ?? [:] }
        set { if newValue.isEmpty { defaults.removeObject(forKey: "oneIcon.takenOut") } else { defaults.set(newValue, forKey: "oneIcon.takenOut") } }
    }
    static func oneIconPanelShows(_ reading: MacReading) -> Bool { bool("oneIcon.panel.\(reading.rawValue)", default: true) }
    static func setOneIconPanel(_ reading: MacReading, shown: Bool) {
        defaults.set(shown, forKey: "oneIcon.panel.\(reading.rawValue)")
        changed()
    }
    /// The person's own profiles; the ones that come with Col are not kept here.
    static var oneIconProfiles: [OneIconProfile] {
        get { defaults.data(forKey: "oneIcon.profiles").flatMap { try? JSONDecoder().decode([OneIconProfile].self, from: $0) } ?? [] }
        set { defaults.set(try? JSONEncoder().encode(newValue), forKey: "oneIcon.profiles"); changed() }
    }

    // MARK: Wheel

    /// Drag a file and tap a key: a wheel of formats, tools and actions opens under the pointer. Off until asked for,
    /// as it gives a meaning to keys the Finder also reads during a drag.
    static var wheelEnabled: Bool {
        get { bool("wheelEnabled", default: false) }
        set { defaults.set(newValue, forKey: "wheelEnabled"); changed() }
    }

    /// Each of the three wheels can be left out.
    static func wheelShows(_ mode: WheelMode) -> Bool { bool("wheel.\(mode.rawValue).on", default: true) }
    static func setWheel(_ mode: WheelMode, shown: Bool) {
        defaults.set(shown, forKey: "wheel.\(mode.rawValue).on")
        changed()
    }

    static func wheelKey(_ mode: WheelMode) -> WheelKeys.Key {
        defaults.string(forKey: "wheel.\(mode.rawValue).key").flatMap(WheelKeys.Key.init) ?? WheelKeys.standard.keys[mode]!
    }

    /// Gives a wheel a key. The wheel that had it takes this one's former key, so two never share one.
    static func setWheelKey(_ key: WheelKeys.Key, for mode: WheelMode) {
        let former = wheelKey(mode)
        for other in WheelMode.allCases where other != mode && wheelKey(other) == key {
            defaults.set(former.rawValue, forKey: "wheel.\(other.rawValue).key")
        }
        defaults.set(key.rawValue, forKey: "wheel.\(mode.rawValue).key")
        changed()
    }

    /// The keys of the wheels that are on.
    static var wheelKeys: WheelKeys {
        WheelKeys(Dictionary(uniqueKeysWithValues: WheelMode.allCases.filter(wheelShows).map { ($0, wheelKey($0)) }))
    }

    /// The petals someone turned on or off. The others follow the engine's own choice, which may change with it.
    private static var wheelPetals: [String: Bool] { defaults.dictionary(forKey: "wheelPetals") as? [String: Bool] ?? [:] }
    static func wheelHas(_ petal: String) -> Bool { wheelPetals[petal] ?? !WheelEngine.offAtFirst.contains(petal) }
    static func setWheelPetal(_ petal: String, on: Bool) { setWheelPetals([petal], on: on) }
    static func setWheelPetals(_ petals: [String], on: Bool) {
        var all = wheelPetals
        for petal in petals { all[petal] = on }
        defaults.set(all, forKey: "wheelPetals")
        changed()
    }
    static func resetWheelPetals() {
        defaults.removeObject(forKey: "wheelPetals")
        changed()
    }

    static var wheelStyle: WheelStyle {
        get { WheelStyle(rawValue: defaults.string(forKey: "wheelStyle") ?? "") ?? .glass }
        set { defaults.set(newValue.rawValue, forKey: "wheelStyle"); changed() }
    }

    static var wheelSounds: Bool {
        get { bool("wheelSounds", default: true) }
        set { defaults.set(newValue, forKey: "wheelSounds"); changed() }
    }

    static var wheelHaptics: Bool {
        get { bool("wheelHaptics", default: true) }
        set { defaults.set(newValue, forKey: "wheelHaptics"); changed() }
    }

    /// The island opens on what a petal made, ready to be dragged on; off, it only says it is done.
    static var wheelOpensIsland: Bool {
        get { bool("wheelOpensIsland", default: true) }
        set { defaults.set(newValue, forKey: "wheelOpensIsland"); changed() }
    }

    /// What a petal makes also waits on the shelf.
    static var wheelFillsShelf: Bool {
        get { bool("wheelFillsShelf", default: false) }
        set { defaults.set(newValue, forKey: "wheelFillsShelf"); changed() }
    }
}
