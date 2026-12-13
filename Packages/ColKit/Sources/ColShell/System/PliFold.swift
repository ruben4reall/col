import AppKit
import PliApp
import PliUI

/// Pli as one of Col's options: as the lid closes, the desktop turns to a sheet of glass that folds on the hinge,
/// following the lid's real angle; on a MacBook whose hinge has no sensor, it unfolds as the lid opens. Off, nothing
/// of Pli runs, not even its renderer. On, it needs macOS 26 or later, and it waits while the standalone Pli app runs,
/// since two folds at once would draw over each other. Its settings are its own, kept apart from the Pli app's.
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

    /// Pli's settings, presets and preview, for Settings, Pli; nil while nothing of Pli runs.
    var interface: InterfaceModel? {
        guard status == .running, #available(macOS 26, *) else { return nil }
        return (runner as? PliFoldRunner)?.interface
    }

    /// `-ColDemo lid`: the lid shuts and opens, without touching it.
    func rehearseLid() {
        if #available(macOS 26, *) { (runner as? PliFoldRunner)?.rehearseLid() }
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
    var interface: InterfaceModel { model.interface }

    init(settings: UserDefaults) {
        model = AppModel(options: LaunchOptions(ignoresLidSensor: LaunchOptions.current.ignoresLidSensor, hosted: true), defaults: settings, updater: NoUpdates()) { display in
            // Col's own reader: the picture macOS really shows, never one that would ask for a folder.
            NSScreen.screens
                .first { $0.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? CGDirectDisplayID == display }
                .map(DesktopPicture.candidates) ?? []
        }
        model.start()
        // Col's switch is the only one: Pli's own, turned off in the window it had in Col 3.3, would leave it on in vain.
        model.interface.editor.setQuietly(\.general.enabled, to: true)
    }

    func stop() {
        model.stop()
    }

    func rehearseLid() {
        model.rehearseLid()
    }
}
