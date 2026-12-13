import AppKit
import ColShell
import Sparkle

/// Col's only network code: Sparkle reads the update feed on the website and installs EdDSA-signed disk images from
/// GitHub Releases. Debug builds never start it, so a development copy is never replaced by a release.
@MainActor
final class SparkleUpdater: NSObject, UpdateChecking {
    private let reminders: UpdateReminders
    private let controller: SPUStandardUpdaterController

    override init() {
        let reminders = UpdateReminders()
        self.reminders = reminders
        controller = SPUStandardUpdaterController(startingUpdater: false, updaterDelegate: nil, userDriverDelegate: reminders)
        super.init()
        #if !DEBUG
        controller.startUpdater()
        #endif
    }

    var canCheckForUpdates: Bool { controller.updater.canCheckForUpdates }

    var automaticallyChecksForUpdates: Bool {
        get { controller.updater.automaticallyChecksForUpdates }
        set { controller.updater.automaticallyChecksForUpdates = newValue }
    }

    var pendingUpdateVersion: String? { reminders.pendingVersion }

    var onPendingUpdate: ((String) -> Void)? {
        get { reminders.onPending }
        set { reminders.onPending = newValue }
    }

    func checkForUpdates() {
        NSApp.activate()
        controller.checkForUpdates(nil)
    }
}

/// Sparkle's gentle reminders, for an app without a Dock icon: a version found by a scheduled check waits in the
/// settings, and the island says it is there, instead of an alert that would open behind the other windows, or take
/// focus from the app in use.
@MainActor
private final class UpdateReminders: NSObject, @preconcurrency SPUStandardUserDriverDelegate {
    private(set) var pendingVersion: String?
    var onPending: ((String) -> Void)?

    var supportsGentleScheduledUpdateReminders: Bool { true }

    /// Sparkle opens its window only when there is no island to speak for it.
    func standardUserDriverShouldHandleShowingScheduledUpdate(_ update: SUAppcastItem, andInImmediateFocus immediateFocus: Bool) -> Bool {
        onPending == nil
    }

    func standardUserDriverWillHandleShowingUpdate(_ handleShowingUpdate: Bool, forUpdate update: SUAppcastItem, state: SPUUserUpdateState) {
        guard !state.userInitiated else { return }
        pendingVersion = update.displayVersionString
        if !handleShowingUpdate { onPending?(update.displayVersionString) }
    }

    func standardUserDriverDidReceiveUserAttention(forUpdate update: SUAppcastItem) {
        pendingVersion = nil
    }

    func standardUserDriverWillFinishUpdateSession() {
        pendingVersion = nil
    }
}
