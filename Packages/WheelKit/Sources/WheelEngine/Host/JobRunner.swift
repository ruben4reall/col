import AppKit

/// Stops one job: the program it runs, and the files it has not started.
final class JobCancellation {
    private let lock = NSLock()
    private var cancelled = false
    private var processes: [ObjectIdentifier: Process] = [:]

    private static let key = "app.col.wheel.cancellation"
    /// The cancellation of the job running on this thread.
    static var current: JobCancellation? {
        get { Thread.current.threadDictionary[key] as? JobCancellation }
        set { Thread.current.threadDictionary[key] = newValue }
    }

    var isCancelled: Bool { lock.lock(); defer { lock.unlock() }; return cancelled }

    func cancel() {
        lock.lock()
        cancelled = true
        let running = Array(processes.values)
        lock.unlock()
        for process in running where process.isRunning { process.terminate() }
    }

    /// Follows a program the job has just started. One started after the cancel is stopped at once.
    func started(_ process: Process) {
        lock.lock()
        processes[ObjectIdentifier(process)] = process
        let stop = cancelled
        lock.unlock()
        if stop { process.terminate() }
    }

    func ended(_ process: Process) {
        lock.lock(); processes[ObjectIdentifier(process)] = nil; lock.unlock()
    }
}

/// Runs an operation over the dropped files, one job at a time, away from the main thread.
enum JobRunner {
    private static let queue = DispatchQueue(label: "app.col.wheel.jobs", qos: .userInitiated)
    /// Main thread: the jobs under way or waiting, and how to stop each.
    nonisolated(unsafe) private static var cancellations: [UUID: JobCancellation] = [:]

    /// Held while a job's thread runs, so a quit can wait for the files it takes back.
    static let atWork = DispatchGroup()

    static var runningCount: Int { MainThread.sync { cancellations.count } }

    /// Main thread.
    static func cancel(_ id: UUID) { cancellations[id]?.cancel() }
    static func cancelAll() { cancellations.values.forEach { $0.cancel() } }

    /// Main thread.
    static func run(_ op: Operation, title: String, mode: WheelMode, symbol: String?, on files: [URL]) {
        let job = WheelJob(id: UUID(), title: title, mode: mode, symbol: symbol, files: files)
        let cancellation = JobCancellation()
        cancellations[job.id] = cancellation
        HUD.shared.reporter?.wheelJobBegan(job)
        start(op, job, cancellation, files: files, earlier: nil)
    }

    /// A module's petal, once its options are known.
    static func run(_ command: WheelCommand, _ options: ToolOptions, on files: [URL]) {
        run(.command(command, options), title: PetalNames.title(of: command), mode: command.wheel, symbol: command.symbol, on: files)
    }

    /// What a first run saved and met before it waited for the media tools.
    private struct Earlier {
        var outputs: [URL] = []
        var errors: [String] = []
    }

    /// A file that meets a missing ffmpeg waits for Col's own copy (MediaTools) and runs again once it is there. Only
    /// once: the second run reports whatever it meets.
    private static func start(_ op: Operation, _ job: WheelJob, _ cancellation: JobCancellation, files: [URL], earlier: Earlier?) {
        let several = job.files.count > 1
        let mayWait = earlier == nil
        let report: (Double) -> Void = { fraction in
            DispatchQueue.main.async { HUD.shared.reporter?.wheelJobProgressed(job, fraction: min(1, max(0, fraction))) }
        }
        atWork.enter()
        queue.async {
            defer { atWork.leave() }
            onBigStack(cancellation) {
                var done = earlier ?? Earlier()
                var waiting: [URL] = []
                if op.combinesInputs {
                    if !cancellation.isCancelled {
                        do {
                            done.outputs += try Converter.performCombined(op, on: files, progress: report)
                        } catch where mayWait && SoundAndVideoTools.canProvide(error) {
                            waiting = files
                        } catch {
                            done.errors.append(error.localizedDescription)
                        }
                    }
                } else {
                    for (i, file) in files.enumerated() where !cancellation.isCancelled {
                        do {
                            done.outputs += try Converter.perform(op, on: file) { report((Double(i) + $0) / Double(files.count)) }
                        } catch where mayWait && SoundAndVideoTools.canProvide(error) {
                            waiting.append(file)
                        } catch {
                            done.errors.append(several ? "\(file.lastPathComponent): \(error.localizedDescription)" : error.localizedDescription)
                        }
                        report(Double(i + 1) / Double(files.count))
                    }
                }
                DispatchQueue.main.async {
                    guard !waiting.isEmpty, !cancellation.isCancelled else { return finish(job, done.outputs, done.errors) }
                    SoundAndVideoTools.shared.whenAvailable {
                        start(op, job, cancellation, files: waiting, earlier: done)
                    } otherwise: { message in
                        finish(job, done.outputs, done.errors + [message])
                    }
                }
            }
        }
    }

    /// Runs `body` on a fresh thread with a 16 MB stack (documents nest deep) and waits for it.
    private static func onBigStack(_ cancellation: JobCancellation, _ body: @escaping () -> Void) {
        let done = DispatchSemaphore(value: 0)
        let worker = Thread {
            JobCancellation.current = cancellation
            autoreleasepool(invoking: body)
            done.signal()
        }
        worker.stackSize = 16 << 20
        worker.qualityOfService = .userInitiated
        worker.name = "app.col.wheel.job"
        worker.start()
        done.wait()
    }

    /// A synced folder (the Desktop in iCloud) can mark a fresh file hidden when one of the same name had just been
    /// deleted: the result must never be invisible.
    static func unhide(_ outputs: [URL]) {
        for url in outputs where (try? url.resourceValues(forKeys: [.isHiddenKey]))?.isHidden == true && !url.lastPathComponent.hasPrefix(".") {
            var values = URLResourceValues()
            values.isHidden = false
            var target = url
            try? target.setResourceValues(values)
        }
    }

    /// For the editors, which save their own files.
    static func report(saved outputs: [URL], errors: [String] = []) {
        MainThread.sync { finish(nil, outputs, errors) }
    }

    private static func finish(_ job: WheelJob?, _ outputs: [URL], _ errors: [String]) {
        let cancelled = job.flatMap { cancellations.removeValue(forKey: $0.id) }?.isCancelled ?? false
        unhide(outputs)
        DispatchQueue.main.asyncAfter(deadline: .now() + 2) { unhide(outputs) }
        // A program stopped half way says so as an error: the person asked for it, so there is nothing to report.
        HUD.shared.reporter?.wheelJobEnded(WheelResult(job: job, saved: outputs, errors: cancelled ? [] : errors, wasCancelled: cancelled))
    }
}
