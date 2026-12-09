import AppKit
import PliApp
import PliUI
import SwiftUI

/// Pli as one of Col's options: as the lid closes, the desktop turns to a sheet of glass that folds on the hinge,
/// following the lid's real angle. Off, nothing of Pli runs, not even its renderer. On, it needs macOS 26 or later,
/// and it waits while the standalone Pli app runs, since two folds at once would draw over each other. Its settings
/// are its own, kept apart from the Pli app's.
@MainActor
@Observable
final class PliFold {
    static let shared = PliFold()

    enum Status: Equatable {
        case off
        /// macOS 26 or later is needed.
        case needsNewerMacOS
        /// The Pli app runs and folds the desktop itself.
        case yieldsToPli
        case running
    }

    static let enabledKey = "foldsDesktop"
    /// The standalone app.
    nonisolated static let pliBundleIdentifier = "ch.rubencatalao.pli"
    /// Where Pli keeps its settings inside Col.
    static let settingsSuite = "ch.rubencatalao.islet.pli"

    private(set) var status: Status = .off
    @ObservationIgnored private var runner: AnyObject?
    @ObservationIgnored private var observers: [NSObjectProtocol] = []
    @ObservationIgnored private let defaults: UserDefaults

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
    }

    var isEnabled: Bool { defaults.bool(forKey: Self.enabledKey) }

    static var isSupported: Bool {
        if #available(macOS 26, *) { true } else { false }
    }

    /// At launch: the fold starts if the switch is on.
    func start() {
        guard isEnabled else { return }
        activate()
        // `-ColPliSettings YES` opens Pli's settings as Col starts, for screenshots.
        if UserDefaults.standard.bool(forKey: "ColPliSettings") {
            DispatchQueue.main.asyncAfter(deadline: .now() + 1) { [weak self] in MainActor.assumeIsolated { self?.openSettings() } }
        }
    }

    /// The switch in Settings, Pli.
    func setEnabled(_ enabled: Bool) {
        defaults.set(enabled, forKey: Self.enabledKey)
        if enabled { activate() } else { deactivate() }
    }

    /// As Col quits.
    func stop() {
        stopRunner()
        observers.forEach { NSWorkspace.shared.notificationCenter.removeObserver($0) }
        observers = []
    }

    /// Pli's own settings: its look, its motion and what sets it off, in a window of their own.
    func openSettings() {
        guard #available(macOS 26, *), let runner = runner as? PliFoldRunner else { return }
        runner.openSettings()
    }

    private func activate() {
        guard Self.isSupported else {
            status = .needsNewerMacOS
            return
        }
        watchPliApp()
        if pliAppRuns() {
            stopRunner()
            status = .yieldsToPli
            return
        }
        guard runner == nil else { return }
        if #available(macOS 26, *) {
            runner = PliFoldRunner(settings: UserDefaults(suiteName: Self.settingsSuite) ?? .standard)
            status = .running
        }
    }

    private func deactivate() {
        stop()
        status = .off
    }

    private func stopRunner() {
        if #available(macOS 26, *), let runner = runner as? PliFoldRunner { runner.stop() }
        runner = nil
    }

    private func pliAppRuns(excluding quitting: pid_t? = nil) -> Bool {
        NSWorkspace.shared.runningApplications.contains {
            $0.bundleIdentifier == Self.pliBundleIdentifier && !$0.isTerminated && $0.processIdentifier != quitting
        }
    }

    /// The Pli app opening or quitting hands the fold over.
    private func watchPliApp() {
        guard observers.isEmpty else { return }
        let center = NSWorkspace.shared.notificationCenter
        for name in [NSWorkspace.didLaunchApplicationNotification, NSWorkspace.didTerminateApplicationNotification] {
            observers.append(center.addObserver(forName: name, object: nil, queue: .main) { [weak self] note in
                let app = note.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication
                guard app?.bundleIdentifier == Self.pliBundleIdentifier else { return }
                let quitting = name == NSWorkspace.didTerminateApplicationNotification ? app?.processIdentifier : nil
                MainActor.assumeIsolated { self?.pliAppChanged(quitting: quitting) }
            })
        }
    }

    private func pliAppChanged(quitting: pid_t?) {
        guard isEnabled else { return }
        if pliAppRuns(excluding: quitting) {
            stopRunner()
            status = .yieldsToPli
        } else if runner == nil, #available(macOS 26, *) {
            runner = PliFoldRunner(settings: UserDefaults(suiteName: Self.settingsSuite) ?? .standard)
            status = .running
        }
    }
}

/// Pli's composition root inside Col, hosted: Col keeps its Dock icon, its login item and its updates.
@available(macOS 26, *)
@MainActor
private final class PliFoldRunner {
    private let model: AppModel
    private var window: NSWindow?

    init(settings: UserDefaults) {
        model = AppModel(options: LaunchOptions(hosted: true), defaults: settings, updater: NoUpdates())
        model.start()
    }

    func stop() {
        window?.close()
        model.stop()
    }

    func openSettings() {
        if let window {
            window.makeKeyAndOrderFront(nil)
            NSApp.activate()
            return
        }
        let host = NSHostingController(rootView: PliUI.SettingsWindow(interface: model.interface))
        host.sizingOptions = [.preferredContentSize]
        // Pli draws under the title bar itself: no safe area, or the window keeps an empty band at the bottom.
        host.safeAreaRegions = []
        let window = NSWindow(contentViewController: host)
        window.title = "Pli"
        window.styleMask = [.titled, .closable, .fullSizeContentView]
        window.titlebarAppearsTransparent = true
        window.titleVisibility = .hidden
        window.isReleasedWhenClosed = false
        window.center()
        self.window = window
        WindowPresence.shared.add(window)
        let token = NotificationCenter.default.addObserver(forName: NSWindow.willCloseNotification, object: window, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated {
                guard let self, let window = self.window else { return }
                WindowPresence.shared.remove(window)
                self.window = nil
            }
        }
        closeObserver = token
        window.makeKeyAndOrderFront(nil)
        NSApp.activate()
    }

    private var closeObserver: NSObjectProtocol?
}
