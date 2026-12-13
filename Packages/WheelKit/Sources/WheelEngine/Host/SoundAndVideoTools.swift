import AppKit
import CryptoKit

// Sound and video go through ffmpeg. A Mac that has its own (Homebrew's, say) keeps using it. On any other, Col fetches
// its own build the first time a petal needs it, with the island showing the download: an LGPL build made by
// scripts/build-media-tools.sh and published on Col's GitHub releases, checked against the size and SHA-256 written
// here before anything is unpacked, then kept in ~/Library/Application Support/Col/Tools. Nothing is fetched before a
// petal needs it or Settings is asked to.

/// Which ffmpeg runs: the person's own first, then Col's copy.
enum FFmpegLookup {
    enum Source: Equatable {
        case user
        case helper(version: String)
    }

    struct Found: Equatable {
        var ffmpeg: URL
        var source: Source
    }

    /// Where command-line tools are looked for, in order (cwebp and img2webp too).
    static func userFolders() -> [URL] {
        let home = FileManager.default.homeDirectoryForCurrentUser
        return [home.appendingPathComponent(".local/bin"),
                URL(fileURLWithPath: "/opt/homebrew/bin"),
                URL(fileURLWithPath: "/usr/local/bin")]
    }

    static func currentCandidates() -> [Found] {
        var found: [Found] = []
        if !SoundAndVideoTools.ignoresUserTools {
            for dir in userFolders() {
                let ffmpeg = dir.appendingPathComponent("ffmpeg")
                if FileManager.default.isExecutableFile(atPath: ffmpeg.path) { found.append(Found(ffmpeg: ffmpeg, source: .user)) }
            }
        }
        let own = SoundAndVideoTools.folder.appendingPathComponent("ffmpeg")
        if FileManager.default.isExecutableFile(atPath: own.path) {
            found.append(Found(ffmpeg: own, source: .helper(version: SoundAndVideoTools.version)))
        }
        return found
    }
}

enum ToolsError: LocalizedError {
    case offline, damaged, noSpace, cannotSave

    var errorDescription: String? {
        switch self {
        case .offline: tr("The sound and video tools could not be downloaded. Check your connection and try again.")
        case .damaged: tr("The sound and video tools arrived damaged. Try again later.")
        case .noSpace: tr("There is not enough space on this Mac for the sound and video tools.")
        case .cannotSave: tr("Col could not save the sound and video tools in its folder.")
        }
    }
}

/// Col's own copy of ffmpeg. Its state lives on the main thread; the work runs elsewhere.
final class SoundAndVideoTools {
    nonisolated(unsafe) static let shared = SoundAndVideoTools()

    static let version = "9.0.2-1"
    static let archive = "Col-ffmpeg-9.0.2-1-arm64.zip"
    /// The archive's exact size and SHA-256, as scripts/build-media-tools.sh prints them.
    static let length = 11_489_834
    static let sha256 = "fa5df88a237bf7c005f94273917a932b916d7b33b776b223fbd00dc7ea417e8d"

    static let didChange = Notification.Name("ColMediaToolsDidChange")

    enum Phase: Equatable {
        case idle, downloading(Double?), installing, failed(String)
    }

    private(set) var phase: Phase = .idle {
        didSet { if phase != oldValue { NotificationCenter.default.post(name: Self.didChange, object: nil) } }
    }

    private struct Waiter {
        let ready: () -> Void
        let otherwise: (String) -> Void
    }
    private var waiters: [Waiter] = []
    private var transfer: ToolsTransfer?

    // MARK: Where

    private static let environment = ProcessInfo.processInfo.environment

    static var root: URL {
        #if DEBUG
        if let path = environment["COL_MEDIA_TOOLS_ROOT"], path.hasPrefix("/") { return URL(fileURLWithPath: path, isDirectory: true) }
        #endif
        return URL.applicationSupportDirectory.appendingPathComponent("Col/Tools", isDirectory: true)
    }

    static var folder: URL { root.appendingPathComponent("ffmpeg-\(version)", isDirectory: true) }

    private static var address: URL {
        #if DEBUG
        // A folder on this Mac stands in for the release while a build is being tried.
        if let path = environment["COL_MEDIA_TOOLS_ARCHIVE"], path.hasPrefix("/") { return URL(fileURLWithPath: path) }
        #endif
        return URL(string: "https://github.com/ruben4reall/col/releases/download/media-tools-\(version)/\(archive)")!
    }

    static var ignoresUserTools: Bool {
        #if DEBUG
        environment["COL_MEDIA_TOOLS_ONLY_OWN"] == "1"
        #else
        false
        #endif
    }

    /// Col's build is for Apple silicon.
    var canFetch: Bool {
        #if arch(arm64)
        Self.length > 0
        #else
        false
        #endif
    }

    // MARK: Asking

    /// A missing tool the download would bring. Any thread.
    static func canProvide(_ error: Error) -> Bool {
        guard case .missingTool(let tool)? = error as? ConversionError, tool == "ffmpeg" || tool == "cwebp" else { return false }
        return shared.canFetch && Capabilities.shared.liveFFmpegFound == nil
    }

    /// An editor or a question about sound or video needs the tools before it opens.
    static func mustWaitBefore(_ command: WheelCommand, files: [URL]) -> Bool {
        guard command.wheel != .actions, command.present != nil || command.ask != nil,
              files.contains(where: { [.video, .audio].contains(MoreFormats.kind($0)) }) else { return false }
        return shared.canFetch && Capabilities.shared.liveFFmpegFound == nil
    }

    /// The encoders Col's build has beside ffmpeg's own and macOS's.
    private static let encoders: Set<String> = ["libmp3lame", "libwebp", "libwebp_anim", "libvpx-vp9", "libopus", "libvorbis"]
    static func buildIncludes(encoder: String) -> Bool { !encoder.hasPrefix("lib") || encoders.contains(encoder) }

    /// Runs `body` once ffmpeg is here: at once, or after the download. Main thread.
    func whenAvailable(_ body: @escaping () -> Void, otherwise: @escaping (String) -> Void) {
        guard canFetch, Capabilities.shared.liveFFmpegFound == nil else { return body() }
        waiters.append(Waiter(ready: body, otherwise: otherwise))
        tell()
        fetch()
    }

    /// Starts the download, unless one is under way. Main thread.
    func fetch() {
        guard canFetch else { return }
        switch phase {
        case .downloading, .installing: return
        case .idle, .failed: break
        }
        phase = .downloading(nil)
        let transfer = ToolsTransfer { [weak self] fraction in
            DispatchQueue.main.async {
                guard let self, case .downloading = self.phase else { return }
                self.phase = .downloading(fraction)
                self.tell()
            }
        }
        self.transfer = transfer
        DispatchQueue.global(qos: .userInitiated).async {
            let result = Result {
                let zip = try transfer.run(Self.address)
                defer { try? FileManager.default.removeItem(at: zip) }
                DispatchQueue.main.async { self.phase = .installing }
                try Self.install(zip)
                Capabilities.shared.refreshFFmpeg()
            }
            DispatchQueue.main.async { self.finished(result) }
        }
    }

    /// Main thread.
    func cancel() { transfer?.cancel() }

    /// Takes Col's copy away (Settings). The person's own ffmpeg is never touched.
    func remove() throws {
        // Only what Col put there.
        let fm = FileManager.default
        for old in (try? fm.contentsOfDirectory(at: Self.root, includingPropertiesForKeys: nil)) ?? [] where old.lastPathComponent.hasPrefix("ffmpeg-") {
            try fm.removeItem(at: old)
        }
        DispatchQueue.global(qos: .userInitiated).async {
            Capabilities.shared.refreshFFmpeg()
            DispatchQueue.main.async { NotificationCenter.default.post(name: Self.didChange, object: nil) }
        }
    }

    private func tell() {
        guard !waiters.isEmpty else { return }
        if case .downloading(let fraction) = phase { HUD.shared.reporter?.wheelToolsDownloading(fraction) } else {
            HUD.shared.reporter?.wheelToolsDownloading(nil)
        }
    }

    private func finished(_ result: Result<Void, Error>) {
        let waiting = waiters
        waiters = []
        transfer = nil
        if !waiting.isEmpty { HUD.shared.reporter?.wheelToolsReady() }
        switch result {
        case .success:
            phase = .idle
            NotificationCenter.default.post(name: Self.didChange, object: nil)
            waiting.forEach { $0.ready() }
        case .failure(let error):
            WheelLog.tools.error("media tools: \(error.localizedDescription, privacy: .public)")
            let cancelled = (error as? URLError)?.code == .cancelled
            let message = (error as? ToolsError ?? .offline).localizedDescription
            phase = cancelled ? .idle : .failed(message)
            waiting.forEach { $0.otherwise(message) }
        }
    }

    // MARK: Putting it in place

    /// Checks the archive, unpacks it beside its final place and moves it there in one step. Nothing half installed is
    /// ever left.
    static func install(_ zip: URL) throws {
        try verify(zip)
        let fm = FileManager.default
        let staging = root.appendingPathComponent("incoming-\(UUID().uuidString)", isDirectory: true)
        do { try fm.createDirectory(at: staging, withIntermediateDirectories: true) } catch { throw ToolsError.cannotSave }
        defer { try? fm.removeItem(at: staging) }
        let unpacked = try ProcessRunner.run(URL(fileURLWithPath: "/usr/bin/ditto"), ["-x", "-k", "--noqtn", zip.path, staging.path])
        guard unpacked.status == 0 else {
            throw unpacked.stderr.localizedCaseInsensitiveContains("space") ? ToolsError.noSpace : ToolsError.damaged
        }
        let made = staging.appendingPathComponent("ffmpeg-helper", isDirectory: true)
        let program = made.appendingPathComponent("ffmpeg")
        guard let version = try? ProcessRunner.run(program, ["-hide_banner", "-version"]), version.status == 0,
              version.stdout.hasPrefix("ffmpeg version") else { throw ToolsError.damaged }
        do {
            // An older build, or a damaged one of this version, makes way.
            for old in (try? fm.contentsOfDirectory(at: root, includingPropertiesForKeys: nil)) ?? [] where old.lastPathComponent.hasPrefix("ffmpeg-") {
                try fm.removeItem(at: old)
            }
            try fm.moveItem(at: made, to: folder)
        } catch { throw ToolsError.cannotSave }
    }

    static func verify(_ zip: URL) throws {
        guard let data = try? Data(contentsOf: zip, options: .mappedIfSafe), data.count == length,
              SHA256.hash(data: data).map({ String(format: "%02x", $0) }).joined() == sha256 else { throw ToolsError.damaged }
    }
}

/// One download, told as it goes: HTTPS only, no cookies, never more than the size expected.
private final class ToolsTransfer: NSObject, URLSessionDownloadDelegate {
    private let progress: (Double) -> Void
    private let done = DispatchSemaphore(value: 0)
    private var result: Result<URL, Error> = .failure(ToolsError.offline)
    private var task: URLSessionDownloadTask?
    private let lock = NSLock()

    init(progress: @escaping (Double) -> Void) { self.progress = progress }

    func cancel() { lock.lock(); task?.cancel(); lock.unlock() }

    func run(_ address: URL) throws -> URL {
        let kept = FileManager.default.temporaryDirectory.appendingPathComponent("col-media-tools-\(UUID().uuidString).zip")
        if address.isFileURL {
            try FileManager.default.copyItem(at: address, to: kept)
            return kept
        }
        let settings = URLSessionConfiguration.ephemeral
        settings.httpCookieStorage = nil
        settings.timeoutIntervalForRequest = 30
        settings.timeoutIntervalForResource = 3600
        let session = URLSession(configuration: settings, delegate: self, delegateQueue: nil)
        defer { session.finishTasksAndInvalidate() }
        lock.lock()
        let task = session.downloadTask(with: address)
        self.task = task
        lock.unlock()
        task.resume()
        done.wait()
        let file = try result.get()
        try FileManager.default.moveItem(at: file, to: kept)
        return kept
    }

    func urlSession(_ session: URLSession, downloadTask: URLSessionDownloadTask, didFinishDownloadingTo location: URL) {
        guard (downloadTask.response as? HTTPURLResponse)?.statusCode == 200 else { return result = .failure(ToolsError.damaged) }
        let file = FileManager.default.temporaryDirectory.appendingPathComponent("col-media-tools-\(UUID().uuidString).part")
        result = Result { try FileManager.default.moveItem(at: location, to: file); return file }
    }

    func urlSession(_ session: URLSession, downloadTask: URLSessionDownloadTask, didWriteData bytesWritten: Int64,
                    totalBytesWritten: Int64, totalBytesExpectedToWrite: Int64) {
        if totalBytesWritten > Int64(SoundAndVideoTools.length) { return downloadTask.cancel() }
        progress(Double(totalBytesWritten) / Double(max(1, SoundAndVideoTools.length)))
    }

    func urlSession(_ session: URLSession, task: URLSessionTask, willPerformHTTPRedirection response: HTTPURLResponse,
                    newRequest request: URLRequest, completionHandler: @escaping (URLRequest?) -> Void) {
        completionHandler(request.url?.scheme == "https" ? request : nil)
    }

    func urlSession(_ session: URLSession, task: URLSessionTask, didCompleteWithError error: Error?) {
        if let error { result = .failure((error as? URLError)?.code == .cancelled ? error : ToolsError.offline) }
        done.signal()
    }
}

// MARK: - For Settings

/// The sound and video tools as Settings shows them.
public enum MediaToolsState: Equatable, Sendable {
    /// Nothing here yet: they come with the first petal that needs them.
    case absent
    /// Nil until the first bytes arrive.
    case downloading(Double?)
    case installing
    case failed(String)
    /// Col's own copy, and the room it takes.
    case own(bytes: Int64)
    /// An ffmpeg the person installed: Col uses it and fetches nothing.
    case theirs(path: String)
    /// Col's build does not run on this Mac.
    case unsupported
}

extension WheelEngine {
    /// Posted on the main thread whenever the state below may have changed.
    public static let mediaToolsDidChange = SoundAndVideoTools.didChange
    /// What the download weighs.
    public static let mediaToolsSize = Int64(SoundAndVideoTools.length)

    /// Main thread.
    public static var mediaTools: MediaToolsState {
        let tools = SoundAndVideoTools.shared
        switch tools.phase {
        case .downloading(let fraction): return .downloading(fraction)
        case .installing: return .installing
        case .idle, .failed: break
        }
        if let found = FFmpegLookup.currentCandidates().first {
            switch found.source {
            case .user: return .theirs(path: found.ffmpeg.path)
            case .helper:
                let size = (try? found.ffmpeg.resourceValues(forKeys: [.fileSizeKey]))?.fileSize ?? 0
                return .own(bytes: Int64(size))
            }
        }
        if case .failed(let message) = tools.phase { return .failed(message) }
        return tools.canFetch ? .absent : .unsupported
    }

    public static func fetchMediaTools() { SoundAndVideoTools.shared.fetch() }
    public static func cancelMediaTools() { SoundAndVideoTools.shared.cancel() }
    public static func removeMediaTools() throws { try SoundAndVideoTools.shared.remove() }
}
