import AppKit
import os

// What Col puts around the engine. The engine is YummyOrange's conversions, tools and editors (see Package.swift);
// this folder holds Col's own side of it: the jobs, what they report, the media tools' download, and the petals as the
// wheel asks for them.

/// The three wheels.
public enum WheelMode: String, CaseIterable, Sendable, Codable {
    case convert, tools, actions
}

/// One piece of work, as the island shows it.
public struct WheelJob: Identifiable, Sendable {
    public let id: UUID
    /// The petal: "PDF", "Compress".
    public let title: String
    public let mode: WheelMode
    public let symbol: String?
    public let files: [URL]

    public init(id: UUID = UUID(), title: String, mode: WheelMode, symbol: String?, files: [URL]) {
        self.id = id
        self.title = title
        self.mode = mode
        self.symbol = symbol
        self.files = files
    }

    /// "holiday.heic", or "3 files" in the reader's language.
    public var subject: String {
        files.count == 1 ? files[0].lastPathComponent : tr("\(files.count) files")
    }
}

/// How a job ended.
public struct WheelResult: Sendable {
    public let job: WheelJob?
    public let saved: [URL]
    public let errors: [String]
    public let wasCancelled: Bool
}

/// Who hears about jobs: the island. Always called on the main thread.
public protocol WheelReporter: AnyObject {
    func wheelJobBegan(_ job: WheelJob)
    func wheelJobProgressed(_ job: WheelJob, fraction: Double)
    func wheelJobEnded(_ result: WheelResult)
    /// The sound and video tools are on their way (nil until the size is known).
    func wheelToolsDownloading(_ fraction: Double?)
    func wheelToolsReady()
    /// A short word: "Copied 3 files", "holiday.jpg is already JPG".
    func wheelNotice(_ text: String, isError: Bool)
}

enum WheelLog {
    static let jobs = Logger(subsystem: "app.col", category: "wheel")
    static let tools = Logger(subsystem: "app.col", category: "wheel-tools")
}

/// The engine's few stored values (the signature drawn in Edit PDF, an editor's last colour).
enum Settings {
    nonisolated(unsafe) static var defaults: UserDefaults = .standard
}

/// The engine's word to the person, whoever shows it.
final class HUD {
    static let shared = HUD()
    weak var reporter: WheelReporter?

    private func onMain(_ body: @escaping () -> Void) {
        Thread.isMainThread ? body() : DispatchQueue.main.async(execute: body)
    }

    func flash(_ text: String, isError: Bool = false, seconds: Double = 3) {
        onMain { self.reporter?.wheelNotice(text, isError: isError) }
    }
}
