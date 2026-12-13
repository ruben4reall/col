import AppKit
import ColCore
import Observation
import SwiftUI

/// The settings window. It opens below the open island, never under it, centred on the notch, and gives Col a Dock
/// icon while it is open so it can be found with ⌘Tab like any other window. Settings are rarely open: the window is
/// released when it closes, and remembers only its size.
@MainActor
final class SettingsWindow: NSObject, NSWindowDelegate {
    static let shared = SettingsWindow()
    private var window: NSWindow?
    private let model = SettingsModel()
    var extensions: ExtensionRunner?
    var widgets: WidgetCenter?

    static let preferredSize = NSSize(width: 960, height: 680)
    static let minimumSize = NSSize(width: 820, height: 560)

    func show(_ pane: SettingsPane? = nil) {
        if let pane { model.pane = pane }
        let window = self.window ?? makeWindow()
        WindowPresence.shared.add(window)
        // The app becomes a regular one a moment after it asks to: show the window once it has.
        DispatchQueue.main.async { [window] in
            NSApp.activate()
            window.makeKeyAndOrderFront(nil)
            // Shown even when macOS keeps another app in front, as after a launch from Terminal.
            window.orderFrontRegardless()
            // Nothing selected at first: typing does not land in the search field by surprise.
            window.makeFirstResponder(nil)
            // `-ColSettingsScroll 300` scrolls the pane, for screenshots of its header over scrolled content.
            let scroll = UserDefaults.standard.double(forKey: "ColSettingsScroll")
            if scroll > 0 {
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) { Self.scrollPane(in: window, by: scroll) }
            }
            // `-ColSettingsClose 5` closes the window after five seconds, as its close button would, for measuring
            // what the settings leave behind.
            let close = UserDefaults.standard.double(forKey: "ColSettingsClose")
            if close > 0 {
                DispatchQueue.main.asyncAfter(deadline: .now() + close) { [weak window] in window?.performClose(nil) }
            }
        }
    }

    private func makeWindow() -> NSWindow {
        let hosting = NSHostingController(rootView: SettingsView(model: model, extensions: extensions, widgets: widgets))
        let window = NSWindow(contentViewController: hosting)
        window.title = String(localized: "Col Settings", bundle: .module)
        window.styleMask = [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView]
        window.titlebarAppearsTransparent = true
        window.titleVisibility = .hidden
        // Opened from the island, which is on every Space: the window comes to the Space in use.
        window.collectionBehavior.formUnion([.fullScreenNone, .moveToActiveSpace])
        window.isReleasedWhenClosed = false
        window.minSize = Self.minimumSize
        window.delegate = self
        place(window)
        self.window = window
        return window
    }

    private func place(_ window: NSWindow) {
        // `-ColSettingsHeight 900` opens it taller, for screenshots that show a whole pane.
        let forced = UserDefaults.standard.double(forKey: "ColSettingsHeight")
        WindowPlacement.belowIsland(window, preferred: Self.preferredSize, minimum: Self.minimumSize, sizeKey: "settingsWindowSize",
                                    forcedHeight: forced > 0 ? forced : nil)
    }

    private static func scrollPane(in window: NSWindow, by distance: CGFloat) {
        func scrollViews(in view: NSView) -> [NSScrollView] {
            (view as? NSScrollView).map { [$0] } ?? view.subviews.flatMap(scrollViews)
        }
        // The widest scroll view is the pane's form; the sidebar's list is narrower.
        guard let form = window.contentView.flatMap(scrollViews)?.max(by: { $0.frame.width < $1.frame.width }) else { return }
        form.contentView.scroll(to: NSPoint(x: 0, y: form.contentView.bounds.minY + distance))
        form.reflectScrolledClipView(form.contentView)
    }

    func windowWillClose(_ notification: Notification) {
        if let window {
            UserDefaults.standard.set(NSStringFromSize(window.frame.size), forKey: "settingsWindowSize")
            WindowPresence.shared.remove(window)
            window.emptyWhenClosed()
        }
        window = nil
    }
}

@MainActor
@Observable
final class SettingsModel {
    var pane: SettingsPane = .general
    var query = ""
}

/// The panes, in the order of the sidebar.
enum SettingsPane: String, CaseIterable, Identifiable {
    case general, appearance, pages, activities
    case music, prompter, aiApps, glance, wheel, battery, oneIcon, menuBar, pli
    case permissions, shortcuts, developers, about
    case connect
    var id: String { rawValue }

    enum Group: CaseIterable {
        case island, modules, app

        var title: LocalizedStringResource {
            switch self {
            case .island: LocalizedStringResource("The island", bundle: .settings)
            case .modules: LocalizedStringResource("Modules", bundle: .settings)
            case .app: LocalizedStringResource("Col", bundle: .settings)
            }
        }

        var panes: [SettingsPane] {
            // Connect sits between Shortcuts and Developers.
            let panes = SettingsPane.allCases.filter { $0.group == self && $0 != .connect }
            guard self == .app, let index = panes.firstIndex(of: .developers) else { return panes }
            return Array(panes[..<index]) + [.connect] + Array(panes[index...])
        }
    }

    var group: Group {
        switch self {
        case .general, .appearance, .pages, .activities: .island
        case .music, .prompter, .aiApps, .glance, .wheel, .battery, .oneIcon, .menuBar, .pli: .modules
        case .permissions, .shortcuts, .developers, .about, .connect: .app
        }
    }

    var title: LocalizedStringResource {
        switch self {
        case .general: LocalizedStringResource("General", bundle: .settings)
        case .appearance: LocalizedStringResource("Appearance", bundle: .settings)
        case .pages: LocalizedStringResource("Pages", bundle: .settings)
        case .activities: LocalizedStringResource("Live activities", bundle: .settings)
        case .music: LocalizedStringResource("Music and lyrics", bundle: .settings)
        case .prompter: LocalizedStringResource("Prompter", bundle: .settings)
        case .aiApps: LocalizedStringResource("AI apps", bundle: .settings)
        case .glance: LocalizedStringResource("Weather and tools", bundle: .settings)
        case .oneIcon: LocalizedStringResource("One icon", bundle: .settings)
        case .menuBar: LocalizedStringResource("Menu Bar", bundle: .settings)
        case .battery: LocalizedStringResource("Battery", bundle: .settings)
        case .pli: LocalizedStringResource("Pli", bundle: .settings)
        case .wheel: LocalizedStringResource("File wheel", bundle: .settings)
        case .permissions: LocalizedStringResource("Permissions", bundle: .settings)
        case .shortcuts: LocalizedStringResource("Shortcuts and gestures", bundle: .settings)
        case .developers: LocalizedStringResource("Developers", bundle: .settings)
        case .about: LocalizedStringResource("About Col", bundle: .settings)
        case .connect: LocalizedStringResource("Connect", bundle: .settings)
        }
    }

    var summary: LocalizedStringResource {
        switch self {
        case .general: LocalizedStringResource("Startup, screen, privacy and updates.", bundle: .settings)
        case .appearance: LocalizedStringResource("Size, glass and motion, shown on your own screen.", bundle: .settings)
        case .pages: LocalizedStringResource("What the open island shows, page by page.", bundle: .settings)
        case .activities: LocalizedStringResource("What the closed island shows beside the camera.", bundle: .settings)
        case .music: LocalizedStringResource("Synced lyrics beside the player, whatever plays.", bundle: .settings)
        case .prompter: LocalizedStringResource("Your script under the camera, at the pace of your voice.", bundle: .settings)
        case .aiApps: LocalizedStringResource("Your AI apps in the notch: their sessions, their requests, their state.", bundle: .settings)
        case .glance: LocalizedStringResource("The weather, Pomodoro, and what the shelf, clipboard and System pages can do.", bundle: .settings)
        case .oneIcon: LocalizedStringResource("Battery, Wi-Fi, volume and more, folded into a single icon.", bundle: .settings)
        case .menuBar: LocalizedStringResource("The icons of your menu bar, tidied into drawers.", bundle: .settings)
        case .battery: LocalizedStringResource("The charge limit, the battery’s health, and what keeps it young.", bundle: .settings)
        case .pli: LocalizedStringResource("Close the lid: the desktop folds like a sheet of glass.", bundle: .settings)
        case .wheel: LocalizedStringResource("Drag a file, tap a key: convert it, edit it or send it on.", bundle: .settings)
        case .permissions: LocalizedStringResource("What Col may use, and for what.", bundle: .settings)
        case .shortcuts: LocalizedStringResource("Every way to open and drive the island.", bundle: .settings)
        case .developers: LocalizedStringResource("The colctl command, the local API and extensions.", bundle: .settings)
        case .about: LocalizedStringResource("Version, privacy and credits.", bundle: .settings)
        case .connect: LocalizedStringResource("Your phone, a home server or a build machine, pushing to the island; widgets from the web.", bundle: .settings)
        }
    }

    var symbol: String {
        switch self {
        case .general: "gearshape.fill"
        case .appearance: "paintbrush.pointed.fill"
        case .pages: "rectangle.split.3x1.fill"
        case .activities: "dot.radiowaves.left.and.right"
        case .music: "music.note"
        case .prompter: "text.aligncenter"
        case .aiApps: "sparkles"
        case .glance: "cloud.sun.fill"
        case .oneIcon: "circle.dotted.circle"
        case .menuBar: "menubar.rectangle"
        case .battery: "battery.75percent"
        case .pli: "laptopcomputer"
        case .wheel: "circle.hexagongrid.fill"
        case .permissions: "hand.raised.fill"
        case .shortcuts: "command"
        case .developers: "chevron.left.forwardslash.chevron.right"
        case .about: "info.circle.fill"
        case .connect: "antenna.radiowaves.left.and.right"
        }
    }

    var tint: Color {
        switch self {
        case .general: .gray
        case .appearance: .indigo
        case .pages: .orange
        case .activities: .purple
        case .music: Color(red: 0.98, green: 0.24, blue: 0.4)
        case .prompter: .orange
        case .aiApps: Color(red: 0.36, green: 0.42, blue: 1)
        case .glance: .cyan
        case .oneIcon: .mint
        case .menuBar: .teal
        case .battery: .green
        case .pli: .cyan
        case .wheel: Color(red: 0.2, green: 0.5, blue: 0.95)
        case .permissions: .blue
        case .shortcuts: Color(red: 0.42, green: 0.45, blue: 0.5)
        case .developers: Color(red: 0.42, green: 0.45, blue: 0.5)
        case .about: .gray
        case .connect: .blue
        }
    }

    /// Words a search should find this pane by: the names of its settings, in the user's language and in English.
    private var terms: [LocalizedStringResource] {
        let terms: [String.LocalizationValue] = switch self {
        case .general: ["Open Col at login", "Show the island on", "Step aside in full screen", "Keep recent copies",
                        "Hide the island from screenshots and recordings", "Updates", "Show the Welcome Again…"]
        case .appearance: ["Size when open", "Compact", "Standard", "Large", "Liquid Glass", "Liquid", "Transparent", "Tinted",
                           "Black", "Animation speed", "Open when the pointer rests on the notch", "Delay before opening"]
        case .pages: ["Home", "Shelf", "Clipboard", "Tools", "System", "Live"]
        case .activities: ["Music beside the camera", "Announce new tracks", "Replace the volume and brightness displays",
                           "Headphones and speakers", "Battery card for headphones", "Charging and low battery",
                           "Microphone and camera in use", "Downloads in progress", "Show on the Lock Screen",
                           "Keyboard backlight", "Caps Lock", "Mute the microphone from the island",
                           "Accessories’ batteries", "Next meeting"]
        case .music: ["Synced lyrics", "Lyrics", "Spotify", "Apple Music", "Deezer", "LRCLIB", "Your own lyrics", "Karaoke",
                      "Lyrics on the Lock Screen", "Lyrics on the desktop", "Songs with hidden lyrics", "Bars that follow the sound",
                      "Equalizer", "Spectrum"]
        case .prompter: ["Scripts", "Voice Pace", "Voice Follow", "Auto Scroll", "Manual", "Stage light", "Phone remote",
                         "Presentation remotes and foot pedals", "Hide from screen sharing and recordings", "Teleprompter"]
        case .aiApps: ["Claude Code", "Codex", "Gemini CLI", "Cursor", "GitHub Copilot (VS Code)", "Connect", "Allow", "Deny"]
        case .glance: ["Weather", "Open-Meteo", "Location", "Pomodoro", "Tools for files on the shelf", "Search your copies",
                       "Graphics processor on the System page", "Convert", "Resize", "Compress", "Text"]
        case .battery: ["Charge limit", "Charge to Full Now", "Optimized Battery Charging", "Maximum capacity", "Charge cycles",
                        "Temperature", "Power adapter", "Health"]
        case .oneIcon: ["Fold your readings into one icon", "Unfold under the pointer", "Show what just changed", "Ring", "Four dots", "Profiles",
                        "Ring colour", "Network activity", "Memory", "Processor", "Disk", "Bluetooth", "Volume", "Wi-Fi"]
        case .menuBar: ["Tidy the menu bar into drawers", "Drawers", "Smart Sort", "Hidden icons", "Search icons", "Focus",
                        "Profiles", "Triggers", "Tiroir"]
        case .pli: ["Fold the desktop when the lid closes", "Glass", "Lid", "Hinge", "Lock"]
        case .wheel: ["Open a wheel on the files you drag", "Convert", "Compress", "Tools", "Actions", "Drag and drop", "PDF", "JPG",
                      "Sound and video", "ffmpeg", "Archives"]
        case .permissions: ["Accessibility", "Device Control", "Calendars", "Reminders", "Bluetooth", "Camera", "Microphone", "Speech Recognition",
                            "Local Network", "Downloads", "System Audio Recording", "Location"]
        case .shortcuts: ["Keyboard", "Gestures", "Swipe", "Click", "Trackpad", "Right-click"]
        case .developers: ["The colctl command", "API reference", "Extensions", "Writing an extension"]
        case .about: ["Version", "Website", "Source code on GitHub", "Report a problem", "Quit Col", "Network"]
        case .connect: ["Col Connect", "Pair a Device", "Token", "Widgets", "Add a Widget from a URL", "Shortcuts", "Home Assistant",
                        "Local Network", "Bonjour"]
        }
        return terms.map { LocalizedStringResource($0, bundle: .settings) }
    }

    /// The pane a link names. Islet 1's names still lead somewhere: its Island pane is Appearance now.
    init?(link: String) {
        if let pane = SettingsPane(rawValue: link) {
            self = pane
        } else if link == "island" {
            self = .appearance
        } else {
            return nil
        }
    }

    /// True when the pane, or one of its settings, matches what was typed; accents and case do not count.
    func matches(_ query: String) -> Bool {
        let query = query.trimmingCharacters(in: .whitespaces)
        guard !query.isEmpty else { return true }
        let resources = [title, summary] + terms
        let words = resources.map { String(localized: $0) } + resources.map { String(describing: $0.key) }
        return words.contains { $0.range(of: query, options: [.caseInsensitive, .diacriticInsensitive]) != nil }
    }
}

extension LocalizedStringResource.BundleDescription {
    /// The settings' strings live in this package's catalog.
    static var settings: Self { .atURL(Bundle.module.bundleURL) }
}

struct SettingsView: View {
    @Bindable var model: SettingsModel
    let extensions: ExtensionRunner?
    var widgets: WidgetCenter? = nil

    var body: some View {
        NavigationSplitView {
            VStack(spacing: 0) {
                SettingsSearchField(text: $model.query)
                    .padding(.horizontal, 10)
                    .padding(.top, 6)
                    .padding(.bottom, 4)
                sidebar
            }
            // A search field placed by `.searchable` would reset this width: the field is drawn here instead.
            .navigationSplitViewColumnWidth(min: 230, ideal: 240, max: 300)
            .onChange(of: model.query) {
                // The first match comes forward as the user types, as in System Settings.
                if !model.pane.matches(model.query), let first = SettingsPane.allCases.first(where: { $0.matches(model.query) }) {
                    model.pane = first
                }
            }
        } detail: {
            detail
                .id(model.pane)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        }
        .frame(minWidth: SettingsWindow.minimumSize.width, minHeight: SettingsWindow.minimumSize.height)
    }

    private var sidebar: some View {
        List(selection: $model.pane) {
            ForEach(SettingsPane.Group.allCases, id: \.self) { group in
                let panes = group.panes.filter { $0.matches(model.query) }
                if !panes.isEmpty {
                    Section {
                        ForEach(panes) { pane in
                            Label {
                                Text(pane.title)
                            } icon: {
                                IconTile(symbol: pane.symbol, tint: pane.tint, size: 22)
                            }
                            .tag(pane)
                        }
                    } header: {
                        Text(group.title)
                    }
                }
            }
        }
        .overlay {
            if SettingsPane.allCases.allSatisfy({ !$0.matches(model.query) }) {
                Text("No Results", bundle: .module)
                    .foregroundStyle(.secondary)
            }
        }
    }

    @ViewBuilder private var detail: some View {
        switch model.pane {
        case .general: GeneralPane()
        case .appearance: AppearancePane()
        case .pages: PagesPane()
        case .activities: LiveActivitiesPane()
        case .music: MusicPane()
        case .prompter: PrompterPane()
        case .aiApps: AIAppsPane()
        case .glance: GlancePane()
        case .oneIcon: OneIconPane()
        case .menuBar: MenuBarPane()
        case .battery: BatteryPane()
        case .pli: PliPane()
        case .wheel: WheelPane()
        case .permissions: PermissionsPane()
        case .shortcuts: ShortcutsPane()
        case .developers: DevelopersPane(extensions: extensions)
        case .connect: ConnectPane(widgets: widgets)
        case .about: AboutPane()
        }
    }
}

/// The search field at the top of the sidebar. ⌘F puts the cursor in it; Escape clears it.
private struct SettingsSearchField: View {
    @Binding var text: String
    @FocusState private var focused: Bool

    var body: some View {
        HStack(spacing: 6) {
            Image(systemName: "magnifyingglass")
                .foregroundStyle(.secondary)
            TextField(text: $text) { Text("Search", bundle: .module) }
                .textFieldStyle(.plain)
                .focused($focused)
                .onExitCommand { text = "" }
            if !text.isEmpty {
                Button { text = "" } label: {
                    Image(systemName: "xmark.circle.fill").foregroundStyle(.secondary)
                }
                .buttonStyle(.plain)
                .help(Text("Clear", bundle: .module))
            }
        }
        .font(.system(size: 13))
        .padding(.horizontal, 8)
        .frame(height: 28)
        .background(RoundedRectangle(cornerRadius: 8, style: .continuous).fill(Color.primary.opacity(0.07)))
        .overlay(RoundedRectangle(cornerRadius: 8, style: .continuous).strokeBorder(focused ? Color.accentColor.opacity(0.6) : .clear, lineWidth: 1.5))
        .background {
            Button(String()) { focused = true }
                .keyboardShortcut("f", modifiers: .command)
                .hidden()
        }
    }
}
