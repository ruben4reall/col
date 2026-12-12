import AppKit
import ColCore
import Observation
import QuickLookThumbnailing
import SwiftUI
import WheelEngine
import WheelUI

/// The wheel as one of Col's options: what its petals are, what they are doing, and what they made. Off, nothing of it
/// runs. On, a monitor of mouse presses wakes it, and only a file being dragged with a key tapped opens it.
@MainActor
@Observable
final class FileWheel {
    static let shared = FileWheel()

    /// A job under way.
    struct Work: Identifiable {
        let job: WheelJob
        var fraction: Double = 0
        var id: UUID { job.id }
    }

    /// What the last petal made, or why it could not.
    struct Outcome: Identifiable {
        let id = UUID()
        var title: String
        var files: [URL] = []
        var pictures: [URL: NSImage] = [:]
        /// How heavy the files were, and are now, when one was made from each.
        var before: Int64?
        var after: Int64?
        var problem: String?
        /// In the Trash since, at the person's word.
        var isUndone = false
    }

    private(set) var work: [Work] = []
    private(set) var outcome: Outcome?
    /// The sound and video tools on their way: nil when they are not, below zero while the size is unknown.
    private(set) var toolsFraction: Double?

    @ObservationIgnored var post: ((Activity) -> Void)?
    @ObservationIgnored var remove: ((String) -> Void)?
    /// The island opens on the wheel's card.
    @ObservationIgnored var showCard: (() -> Void)?
    @ObservationIgnored var addToShelf: (([URL]) -> Void)?
    @ObservationIgnored private var controller: WheelController?
    @ObservationIgnored private var lateStart: Task<Void, Never>?
    @ObservationIgnored private var postedFraction = -1.0

    static let activityID = "wheel"
    static let glanceID = "wheel.done"

    // MARK: On and off

    /// Follows the settings: starts, stops, and hands the wheel its keys and its looks.
    func update() {
        guard Preferences.wheelEnabled else {
            controller?.stop()
            controller = nil
            return
        }
        let controller = controller ?? made()
        var options = WheelController.Options()
        options.keys = Preferences.wheelKeys
        options.style = Preferences.wheelStyle
        options.accent = .controlAccentColor
        options.sounds = Preferences.wheelSounds
        options.haptics = Preferences.wheelHaptics
        controller.options = options
        controller.start()
    }

    func stop() {
        controller?.stop()
        controller = nil
    }

    /// Col is quitting: the work under way stops with it.
    func quit() {
        stop()
        WheelEngine.cancelAll()
    }

    private func made() -> WheelController {
        WheelEngine.report(to: self)
        WheelEngine.prepare()
        let controller = WheelController()
        controller.petals = { [weak self] mode, files in self?.petals(mode, for: files) ?? [] }
        controller.onNothing = { [weak self] mode, _ in self?.nothing(for: mode) }
        self.controller = controller
        return controller
    }

    /// For screenshots and films: a wheel around a point of the screen, the files landing on a petal if one is named.
    func demo(_ mode: WheelMode, for files: [URL], at point: CGPoint?, petal: String?) {
        controller?.open(mode, for: files, at: point)
        guard let petal else { return }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.9) { [weak self] in
            MainActor.assumeIsolated { self?.controller?.play(petal, with: files) }
        }
    }

    // MARK: Petals

    /// Col's own actions, beside the engine's.
    static let ownPetals: [PetalChoice] = [
        PetalChoice(id: "actions.shelf", mode: .actions, title: String(localized: "Shelf", bundle: .module), symbol: "tray.and.arrow.down", group: .files),
        PetalChoice(id: "actions.float", mode: .actions, title: String(localized: "Float", bundle: .module), symbol: "pin", group: .files),
    ]

    /// Every petal there is, as Settings lists them.
    static let catalogue: [PetalChoice] = {
        var all = WheelEngine.catalogue
        let place = all.firstIndex { $0.id == "actions.moveTo" }.map { $0 + 1 } ?? all.count
        all.insert(contentsOf: ownPetals, at: place)
        return all
    }()

    func petals(_ mode: WheelMode, for files: [URL]) -> [Petal] {
        let petals = WheelEngine.petals(mode, for: files, isOn: Preferences.wheelHas)
        guard mode == .actions else { return petals }
        let own = Self.ownPetals.filter { Preferences.wheelHas($0.id) }.map { choice in
            Petal(id: choice.id, mode: choice.mode, title: choice.title, symbol: choice.symbol) { [weak self] files in
                MainActor.assumeIsolated {
                    if choice.id == "actions.float" {
                        FloatingFiles.shared.show(files)
                    } else {
                        self?.addToShelf?(files)
                        self?.glance(String(localized: "Added to the shelf", bundle: .module), symbol: "tray.and.arrow.down.fill")
                    }
                }
            }
        }
        let order = Dictionary(uniqueKeysWithValues: Self.catalogue.enumerated().map { ($1.id, $0) })
        return (petals + own).sorted { order[$0.id, default: .max] < order[$1.id, default: .max] }
    }

    private func nothing(for mode: WheelMode) {
        let text = switch mode {
        case .convert: String(localized: "No other format for this file", bundle: .module)
        case .tools: String(localized: "No tool for this file", bundle: .module)
        case .actions: String(localized: "No action for this file", bundle: .module)
        }
        glance(text, symbol: "circle.slash", tint: .orange)
    }

    // MARK: The island

    /// The closed island while a petal works: its picture on one side, how far it is on the other.
    private func showProgress() {
        guard toolsFraction != nil || !work.isEmpty else {
            lateStart?.cancel()
            remove?(Self.activityID)
            return
        }
        // Download and job show as one: first the tools come, then they work.
        let fraction = toolsFraction ?? work[0].fraction
        let symbol = toolsFraction != nil ? "arrow.down.circle" : work[0].job.symbol ?? "arrow.triangle.2.circlepath"
        guard abs(fraction - postedFraction) >= 0.01 || fraction <= 0 else { return }
        postedFraction = fraction
        let tint = Theme.accentRGBA
        post?(Activity(id: Self.activityID, priority: .standard,
                       compact: CompactPresentation(leading: .symbol(symbol, tint: tint),
                                                    trailing: fraction > 0.01 ? .ring(progress: fraction, tint: tint) : .spinner(tint: tint)),
                       updated: Date()))
    }

    private func glance(_ text: String, symbol: String, tint: RGBA? = nil) {
        post?(Activity(id: Self.glanceID, priority: .transient,
                       compact: CompactPresentation(leading: .symbol(symbol, tint: tint ?? Theme.accentRGBA), trailing: .text(text)),
                       expires: Date().addingTimeInterval(2.6), updated: Date()))
    }

    // MARK: What the card does

    func cancel() {
        // The job first: told to stop, it does not count the download's end as a problem.
        if let current = work.first { WheelEngine.cancel(current.job) }
        if toolsFraction != nil { WheelEngine.cancelMediaTools() }
    }

    /// What was made goes to the Trash; the original was never touched.
    func undo() {
        guard let outcome, !outcome.files.isEmpty else { return }
        let id = outcome.id
        NSWorkspace.shared.recycle(outcome.files) { [weak self] _, error in
            let failed = error != nil
            DispatchQueue.main.async {
                MainActor.assumeIsolated {
                    guard let self, self.outcome?.id == id, !failed else { return }
                    withAnimation(.spring(duration: 0.35)) { self.outcome?.isUndone = true }
                }
            }
        }
    }

    func reveal() {
        guard let outcome, !outcome.isUndone else { return }
        NSWorkspace.shared.activateFileViewerSelecting(outcome.files)
    }

    func shelve() {
        guard let outcome, !outcome.isUndone else { return }
        addToShelf?(outcome.files)
    }

    /// For screenshots: a result, or a job half way, without any file being touched.
    func showDemo(_ files: [URL], fraction: Double? = nil) {
        if let fraction {
            let job = WheelJob(title: "MP4", mode: .convert, symbol: nil, files: files)
            work = [Work(job: job, fraction: fraction)]
            showProgress()
        } else {
            present(Outcome(title: "PDF", files: files, before: 2_210_000, after: 640_000))
        }
    }

    // MARK: Results

    private func present(_ outcome: Outcome) {
        self.outcome = outcome
        outcome.files.prefix(3).forEach { loadPicture(of: $0, for: outcome.id) }
    }

    private func loadPicture(of url: URL, for id: UUID) {
        outcome?.pictures[url] = NSWorkspace.shared.icon(forFile: url.path)
        let request = QLThumbnailGenerator.Request(fileAt: url, size: CGSize(width: 140, height: 140), scale: 2, representationTypes: .thumbnail)
        QLThumbnailGenerator.shared.generateBestRepresentation(for: request) { [weak self] representation, _ in
            guard let image = representation?.nsImage else { return }
            DispatchQueue.main.async {
                MainActor.assumeIsolated {
                    guard let self, self.outcome?.id == id else { return }
                    self.outcome?.pictures[url] = image
                }
            }
        }
    }

    private static func weight(_ files: [URL]) -> Int64? {
        var total: Int64 = 0
        for file in files {
            guard let values = try? file.resourceValues(forKeys: [.fileSizeKey, .isDirectoryKey]), values.isDirectory != true,
                  let size = values.fileSize else { return nil }
            total += Int64(size)
        }
        return total
    }

    private func ended(_ result: WheelResult) {
        if let job = result.job { work.removeAll { $0.id == job.id } }
        postedFraction = -1
        showProgress()
        guard !result.wasCancelled || !result.saved.isEmpty else { return }

        if !result.saved.isEmpty, Preferences.wheelFillsShelf { addToShelf?(result.saved) }
        let job = result.job
        var outcome = Outcome(title: job?.title ?? String(localized: "Saved", bundle: .module), files: result.saved)
        outcome.problem = result.errors.isEmpty ? nil : result.errors.joined(separator: "\n")
        // A weight to compare: what went in against what came out, one for one.
        if let job, job.files.count == result.saved.count { outcome.before = Self.weight(job.files) }
        outcome.after = Self.weight(result.saved)
        guard !outcome.files.isEmpty || outcome.problem != nil else { return }
        present(outcome)
        // What went wrong needs to be read: the island opens on it whatever the setting.
        if Preferences.wheelOpensIsland || outcome.problem != nil {
            showCard?()
        } else {
            glance(outcome.files.count == 1 ? outcome.files[0].lastPathComponent : String(localized: "\(outcome.files.count) files", bundle: .module),
                   symbol: "checkmark.circle.fill")
        }
    }
}

// The engine reports on the main thread.
extension FileWheel: WheelReporter {
    nonisolated func wheelJobBegan(_ job: WheelJob) {
        MainActor.assumeIsolated {
            work.append(Work(job: job))
            guard work.count == 1 else { return }
            postedFraction = -1
            // Most petals are done before the eye gets to the island: only the ones that last show there.
            lateStart?.cancel()
            lateStart = Task { @MainActor [weak self] in
                try? await Task.sleep(for: .milliseconds(350))
                guard !Task.isCancelled else { return }
                self?.showProgress()
            }
        }
    }

    nonisolated func wheelJobProgressed(_ job: WheelJob, fraction: Double) {
        MainActor.assumeIsolated {
            guard let index = work.firstIndex(where: { $0.id == job.id }) else { return }
            work[index].fraction = fraction
            if index == 0, postedFraction >= 0 { showProgress() }
        }
    }

    nonisolated func wheelJobEnded(_ result: WheelResult) {
        MainActor.assumeIsolated { ended(result) }
    }

    nonisolated func wheelToolsDownloading(_ fraction: Double?) {
        MainActor.assumeIsolated {
            toolsFraction = fraction ?? 0
            showProgress()
        }
    }

    nonisolated func wheelToolsReady() {
        MainActor.assumeIsolated {
            toolsFraction = nil
            postedFraction = -1
            showProgress()
        }
    }

    nonisolated func wheelNotice(_ text: String, isError: Bool) {
        MainActor.assumeIsolated {
            guard isError else { return glance(text, symbol: "checkmark.circle.fill") }
            present(Outcome(title: "", problem: text))
            showCard?()
        }
    }
}
