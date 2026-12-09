import AppKit
import SwiftUI

struct GeneralPane: View {
    @State private var launchesAtLogin = LoginItem.isEnabled
    /// The intro in one choice: with its chime, without sound, or never.
    @State private var intro = Preferences.playsIntro ? (Preferences.playsIntroSound ? "chime" : "silent") : "never"
    @State private var fullScreen = Preferences.hidesInFullScreen
    @State private var display = Preferences.displayChoice
    @State private var keepsClipboard = Preferences.keepsClipboardHistory
    @State private var hidden = Preferences.hiddenFromScreenCapture
    @State private var automatic = Updates.checker?.automaticallyChecksForUpdates ?? false
    @State private var language = AppLanguage.chosen ?? ""

    var body: some View {
        PaneScaffold(pane: .general) {
            Section {
                if LoginItem.isDevelopmentCopy {
                    IconToggle(symbol: "power", tint: .green, title: "Open Col at login",
                               detail: "A development build never opens at login: the Col in Applications does.", isOn: .constant(false))
                        .disabled(true)
                } else {
                    IconToggle(symbol: "power", tint: .green, title: "Open Col at login", isOn: $launchesAtLogin)
                        .onChange(of: launchesAtLogin) {
                            do {
                                try LoginItem.set(launchesAtLogin)
                            } catch {
                                launchesAtLogin = LoginItem.isEnabled
                            }
                        }
                }
                Picker(selection: $display) {
                    Text("The screen with the notch", bundle: .module).tag("notch")
                    Text("The screen you are working on", bundle: .module).tag("main")
                } label: {
                    HStack(spacing: 12) {
                        IconTile(symbol: "display", tint: .blue)
                        Text("Show the island on", bundle: .module)
                    }
                }
                .onChange(of: display) { Preferences.displayChoice = display }
                IconToggle(symbol: "arrow.up.left.and.arrow.down.right", tint: .gray, title: "Step aside in full screen",
                           detail: "Volume, alerts and requests still show.", isOn: $fullScreen)
                    .onChange(of: fullScreen) { Preferences.hidesInFullScreen = fullScreen }
                // The intro last: it plays once after an update, where the island and full screen matter every day.
                Picker(selection: $intro) {
                    Text("With its chime", bundle: .module).tag("chime")
                    Text("Without sound", bundle: .module).tag("silent")
                    Text("Never", bundle: .module).tag("never")
                } label: {
                    HStack(spacing: 12) {
                        IconTile(symbol: "sparkles", tint: .purple)
                        VStack(alignment: .leading, spacing: 1) {
                            Text("Intro after an update", bundle: .module)
                            Text("Light runs around the notch, the island swells and sends out a few waves.", bundle: .module)
                                .font(.callout)
                                .foregroundStyle(.secondary)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                    }
                }
                .onChange(of: intro) {
                    Preferences.playsIntro = intro != "never"
                    Preferences.playsIntroSound = intro == "chime"
                }
                IconRow(symbol: "play.fill", tint: .indigo, title: Text("See the intro again", bundle: .module)) {
                    Button { IslandController.shared?.playIntro() } label: { Text("Play", bundle: .module) }
                }
            } header: {
                Text("Behaviour", bundle: .module)
            }
            HiddenAppsSection()
            Section {
                Picker(selection: $language) {
                    Text("Same as the Mac (\(AppLanguage.name(for: AppLanguage.system)))", bundle: .module).tag("")
                    Divider()
                    ForEach(AppLanguage.available, id: \.self) { identifier in
                        Text(verbatim: AppLanguage.name(for: identifier)).tag(identifier)
                    }
                } label: {
                    HStack(spacing: 12) {
                        IconTile(symbol: "globe", tint: .blue)
                        Text("Language", bundle: .module)
                    }
                }
                .onChange(of: language) { AppLanguage.choose(language.isEmpty ? nil : language) }
                Link(destination: URL(string: "https://github.com/ruben4reall/col/blob/main/CONTRIBUTING.md#translations")!) {
                    Text("Improve a Translation…", bundle: .module)
                }
                if languagePending {
                    IconRow(symbol: "arrow.clockwise", tint: Theme.accent, title: Text("Col speaks the new language after a restart.", bundle: .module)) {
                        Button { AppLanguage.relaunch() } label: { Text("Restart Col", bundle: .module) }
                    }
                }
            } footer: {
                Text("Col follows the language of your Mac. If a word sounds wrong, you can fix it.", bundle: .module)
            }
            Section {
                IconToggle(symbol: "doc.on.clipboard.fill", tint: .orange, title: "Keep recent copies",
                           detail: "Kept in memory only, except the copies you pin, which are saved in Col’s settings. Copies from password managers are skipped.", isOn: $keepsClipboard)
                    .onChange(of: keepsClipboard) { Preferences.keepsClipboardHistory = keepsClipboard }
                IconToggle(symbol: "eye.slash.fill", tint: .indigo, title: "Hide the island from screenshots and recordings",
                           detail: "Useful when you share your screen.", isOn: $hidden)
                    .onChange(of: hidden) { Preferences.hiddenFromScreenCapture = hidden }
            } header: {
                Text("Privacy", bundle: .module)
            }
            if ClockSaver.isAvailable {
                ClockSaverSection()
            }
            if let checker = Updates.checker {
                Section {
                    if let pending = checker.pendingUpdateVersion {
                        IconRow(symbol: "arrow.down.circle.fill", tint: Theme.accent, title: Text("Col \(pending) is available", bundle: .module)) {
                            Button { checker.checkForUpdates() } label: { Text("Install…", bundle: .module) }
                        }
                    }
                    IconToggle(symbol: "arrow.triangle.2.circlepath", tint: .green, title: "Check for updates automatically", isOn: $automatic)
                        .onChange(of: automatic) { checker.automaticallyChecksForUpdates = automatic }
                    LabeledContent {
                        Button { checker.checkForUpdates() } label: { Text("Check Now", bundle: .module) }
                            .disabled(!checker.canCheckForUpdates)
                    } label: {
                        Text("Version \(AboutPane.version)", bundle: .module)
                    }
                } header: {
                    Text("Updates", bundle: .module)
                } footer: {
                    Text("Updates are signed and come from the Col website.", bundle: .module)
                }
            }
            Section {
                Button { WelcomeWindow.shared.show() } label: { Text("Show the Welcome Again…", bundle: .module) }
            }
        }
    }

    /// A language was picked that differs from the one on screen.
    private var languagePending: Bool {
        (language.isEmpty ? AppLanguage.system : language) != AppLanguage.current
    }
}

/// The apps in front of which the island steps aside, as it does in full screen.
private struct HiddenAppsSection: View {
    @State private var apps = Preferences.hiddenInApps

    var body: some View {
        Section {
            ForEach(apps, id: \.self) { identifier in
                HStack(spacing: 12) {
                    Image(nsImage: Self.icon(for: identifier))
                        .resizable()
                        .frame(width: 22, height: 22)
                    Text(verbatim: Self.name(for: identifier))
                    Spacer()
                    Button {
                        apps.removeAll { $0 == identifier }
                        Preferences.hiddenInApps = apps
                    } label: {
                        Image(systemName: "minus.circle.fill").foregroundStyle(.secondary)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(Text("Remove", bundle: .module))
                }
            }
            Button { add() } label: { Text("Add an App…", bundle: .module) }
        } header: {
            Text("Step aside for these apps", bundle: .module)
        } footer: {
            Text("While one of them is in front, the island hides, as in full screen. Volume, alerts and requests still show.", bundle: .module)
        }
    }

    private func add() {
        let panel = NSOpenPanel()
        panel.directoryURL = URL(fileURLWithPath: "/Applications")
        panel.allowedContentTypes = [.application]
        panel.allowsMultipleSelection = true
        guard panel.runModal() == .OK else { return }
        for url in panel.urls {
            guard let identifier = Bundle(url: url)?.bundleIdentifier, !apps.contains(identifier) else { continue }
            apps.append(identifier)
        }
        Preferences.hiddenInApps = apps
    }

    static func name(for identifier: String) -> String {
        guard let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: identifier) else { return identifier }
        return FileManager.default.displayName(atPath: url.path).replacingOccurrences(of: ".app", with: "")
    }

    static func icon(for identifier: String) -> NSImage {
        guard let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: identifier) else {
            return NSImage(systemSymbolName: "app.dashed", accessibilityDescription: nil) ?? NSImage()
        }
        return NSWorkspace.shared.icon(forFile: url.path)
    }
}

/// Col's clock as the Mac's screen saver: installed into the user's Screen Savers, then chosen in System Settings.
private struct ClockSaverSection: View {
    @State private var installed = ClockSaver.isInstalled
    @State private var failed = false

    var body: some View {
        Section {
            IconRow(symbol: "clock.fill", tint: .indigo, title: Text("Col Clock", bundle: .module),
                    detail: Text("The time, large and quiet on black, with the date above it. It moves a little every minute so the screen never keeps it.", bundle: .module)) {
                if installed {
                    Button { ClockSaver.openSettings() } label: { Text("Choose in System Settings…", bundle: .module) }
                } else {
                    Button {
                        failed = !ClockSaver.install()
                        installed = ClockSaver.isInstalled
                        if installed { ClockSaver.openSettings() }
                    } label: { Text("Install…", bundle: .module) }
                }
            }
            if installed {
                Button(role: .destructive) {
                    ClockSaver.remove()
                    installed = ClockSaver.isInstalled
                } label: { Text("Remove Col Clock", bundle: .module) }
            }
        } header: {
            Text("Screen Saver", bundle: .module)
        } footer: {
            if failed {
                Text("Col could not copy the screen saver into your Library.", bundle: .module)
            } else {
                Text("Col keeps it up to date with each new version. Pick it in System Settings, where you choose your screen saver.", bundle: .module)
            }
        }
    }
}
