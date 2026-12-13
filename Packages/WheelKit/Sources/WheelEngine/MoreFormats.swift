import AppKit

/// WMA, AVI and WMV; subtitles (SRT, VTT, TXT); archives (ZIP, TAR, GZIP, extract, RAR read-only); compress to a target size.
/// The media conversions live here; Subtitles.swift, Archives.swift and TargetSize.swift hold the rest.
enum MoreFormats: FeatureModule {
    static var commands: [WheelCommand] {
        mediaCommands + Subtitles.commands + Archives.commands + TargetSize.commands
    }

    // MARK: WMA, AVI, WMV

    private static var mediaCommands: [WheelCommand] {
        [
            WheelCommand(wheel: .convert, id: "wma", title: "WMA",
                         applies: { offers($0, kinds: [.audio, .video], ext: "wma", encoders: ["wmav2"]) },
                         run: { files, _, progress in try files.map { try toWMA($0, progress: progress) } }),
            WheelCommand(wheel: .convert, id: "avi", title: "AVI",
                         applies: { offers($0, kinds: [.video], ext: "avi", encoders: ["mpeg4"]) },
                         run: { files, _, progress in try files.map { try toAVI($0, progress: progress) } }),
            WheelCommand(wheel: .convert, id: "wmv", title: "WMV",
                         applies: { offers($0, kinds: [.video], ext: "wmv", encoders: ["wmv2", "wmav2"]) },
                         run: { files, _, progress in try files.map { try toWMV($0, progress: progress) } }),
        ]
    }

    /// Every file is one of `kinds`, not all of them are already `ext`, and ffmpeg has the encoders (or Col’s own copy, while there is none).
    private static func offers(_ files: [URL], kinds: Set<FileKind>, ext: String, encoders: [String]) -> Bool {
        guard Capabilities.shared.mediaAvailable, encoders.allSatisfy(Capabilities.shared.offers) else { return false }
        return !files.isEmpty && files.allSatisfy { kinds.contains(kind($0)) }
            && !files.allSatisfy { Ext.of($0) == ext }
    }

    static func toWMA(_ url: URL, progress: @escaping (Double) -> Void) throws -> URL {
        let (ff, info) = try probe(url)
        try info.requireReadable(url)
        guard info.hasAudio else { throw ConversionError.unsupported(tr("\(url.lastPathComponent) has no audio track.")) }
        let out = outputURL(for: url, ext: "wma")
        let args = ["-vn", "-map", "0:a:0", "-c:a", "wmav2", "-b:a", info.channels == 1 ? "128k" : "192k"]
            + info.audioFit(maxRate: 48_000, maxChannels: 2)
        try ff.run(input: url, output: out, args: args, duration: info.duration, progress: progress)
        return out
    }

    /// MPEG-4 Part 2 video (tagged XVID, which every AVI player knows) with MP3 audio, at a high fixed quality
    /// (q 4: SSIM 0.990 against the source on a detailed test clip; q 3 was 30% bigger for 0.002 more).
    static func toAVI(_ url: URL, progress: @escaping (Double) -> Void) throws -> URL {
        let (ff, info) = try probe(url)
        try info.requireReadable(url)
        guard info.hasVideo else { throw ConversionError.unsupported(tr("\(url.lastPathComponent) has no video track.")) }
        let out = outputURL(for: url, ext: "avi")
        // AVI has no variable frame rate and MPEG-4 Part 2 caps the time base, so pin a constant rate.
        var args = ["-map", "0:v:0", "-map", "0:a:0?", "-c:v", "mpeg4", "-vtag", "XVID", "-q:v", "4", "-g", "250",
                    "-pix_fmt", "yuv420p", "-vf", MediaProbe.evenSize, "-r", info.constantRate]
        if info.hasAudio {
            args += Capabilities.shared.has("libmp3lame") ? ["-c:a", "libmp3lame", "-b:a", "192k"] : ["-c:a", "mp2", "-b:a", "224k"]
            args += info.audioFit(maxRate: 48_000, maxChannels: 2)
        }
        try ff.run(input: url, output: out, args: args, duration: info.duration, progress: progress)
        return out
    }

    /// Windows Media Video 8 with Windows Media Audio 2 in an ASF container.
    static func toWMV(_ url: URL, progress: @escaping (Double) -> Void) throws -> URL {
        let (ff, info) = try probe(url)
        try info.requireReadable(url)
        guard info.hasVideo else { throw ConversionError.unsupported(tr("\(url.lastPathComponent) has no video track.")) }
        let out = outputURL(for: url, ext: "wmv")
        var args = ["-map", "0:v:0", "-map", "0:a:0?", "-c:v", "wmv2", "-q:v", "4", "-g", "250",
                    "-pix_fmt", "yuv420p", "-vf", MediaProbe.evenSize]
        if info.hasAudio {
            args += ["-c:a", "wmav2", "-b:a", info.channels == 1 ? "128k" : "192k"] + info.audioFit(maxRate: 48_000, maxChannels: 2)
        }
        try ff.run(input: url, output: out, args: args, duration: info.duration, progress: progress)
        return out
    }

    /// FileKind, plus media extensions macOS declares no type for (on macOS 27 .mkv, .mka, .asf, .vob,
    /// .divx and .ape all come back as plain data), so those files still get these petals.
    static func kind(_ url: URL) -> FileKind {
        let k = FileKind.of(url)
        guard k == .other else { return k }
        return FileKind.undeclared(Ext.of(url))
    }

    private static func probe(_ url: URL) throws -> (FFmpeg, MediaProbe) {
        guard let ff = FFmpeg.shared else { throw ConversionError.missingTool("ffmpeg") }
        guard FileManager.default.isReadableFile(atPath: url.path) else { throw ConversionError.unreadable(url.lastPathComponent) }
        return (ff, MediaProbe.of(url, ffmpeg: ff))
    }
}

extension MoreFormats {
    /// What `ffmpeg -i` reports about a file, with more detail than FFmpeg.MediaInfo: frame size,
    /// frame rate, sample rate and channel count. (No ffprobe needed.)
    struct MediaProbe {
        var duration: Double?
        /// ffmpeg could open the file and read its streams ("Input #0, …"). False for damaged,
        /// truncated or non-media files, which would otherwise look like files with no tracks.
        var opened = false
        var hasVideo = false
        var hasAudio = false
        /// Stored frame size (before rotation; only the pixel count matters to callers).
        var width = 0
        var height = 0
        /// Average frame rate ("fps"); for variable-rate video (screen recordings, phone clips) this is
        /// far below the rate of the busy parts.
        var fps: Double?
        /// The stream's base rate ("tbr"): the rate its fastest stretches run at.
        var tbr: Double?
        var sampleRate: Int?
        var channels: Int?

        /// A scale filter that rounds odd frame sizes down to even ones (4:2:0 video and WMV need even sizes).
        static let evenSize = "scale=trunc(iw/2)*2:trunc(ih/2)*2"

        static func of(_ url: URL, ffmpeg: FFmpeg) -> MediaProbe {
            var info = MediaProbe()
            guard let result = try? ProcessRunner.run(ffmpeg.tool, ["-hide_banner", "-nostdin", "-i", url.path]) else { return info }
            info.parse(result.stderr)
            return info
        }

        mutating func parse(_ text: String) {
            opened = text.split(separator: "\n").contains { $0.hasPrefix("Input #") }
            if let m = text.firstMatch(of: #/Duration: (\d+):(\d+):([0-9.]+)/#),
               let h = Double(m.1), let mi = Double(m.2), let s = Double(m.3) {
                duration = h * 3600 + mi * 60 + s
            }
            for raw in text.split(separator: "\n") where raw.contains("Stream #") {
                let line = String(raw)
                if line.contains("Video:") && !line.contains("attached pic") && !hasVideo {
                    hasVideo = true
                    if let m = line.firstMatch(of: #/, (\d{1,5})x(\d{1,5})/#), let w = Int(m.1), let h = Int(m.2) {
                        width = w; height = h
                    }
                    if let m = line.firstMatch(of: #/([0-9.]+) tbr/#) { tbr = Double(m.1) }
                    if let m = line.firstMatch(of: #/([0-9.]+) fps/#) { fps = Double(m.1) } else { fps = tbr }
                } else if line.contains("Audio:") && !hasAudio {
                    hasAudio = true
                    if let m = line.firstMatch(of: #/(\d+) Hz/#) { sampleRate = Int(m.1) }
                    channels = Self.channelCount(line)
                }
            }
        }

        /// ffmpeg's named channel layouts that aren't written as "5.1" and the like.
        private static let namedLayouts: [String: Int] = [
            "mono": 1, "stereo": 2, "downmix": 2, "binaural": 2, "quad": 4,
            "hexagonal": 6, "octagonal": 8, "cube": 8, "hexadecagonal": 16,
        ]

        /// Channels from the layout ffmpeg prints: "mono", "stereo", "5.1(side)", "7.1.4", "hexagonal",
        /// "4 channels" and so on.
        static func channelCount(_ line: String) -> Int? {
            let fields = line.components(separatedBy: ", ").map { $0.trimmingCharacters(in: .whitespaces) }
            for f in fields {
                if let m = f.firstMatch(of: #/^(\d+) channels/#) { return Int(m.1) }
                // "quad(side)", "7.1(wide)": the part before the bracket names the layout.
                let name = f.prefix { $0 != "(" }
                if let n = namedLayouts[String(name)] { return n }
                if name.wholeMatch(of: #/\d{1,2}(\.\d{1,2}){1,2}/#) != nil {
                    return name.split(separator: ".").compactMap { Int($0) }.reduce(0, +)   // 5.1 → 6, 7.1.4 → 12, 22.2 → 24
                }
            }
            return nil
        }

        /// Resampling and downmix options for encoders with limits (WMA and MP3 stop at 48 kHz and two channels).
        /// A layout this parser doesn't know is downmixed too: mono and stereo are always recognised.
        func audioFit(maxRate: Int, maxChannels: Int) -> [String] {
            var args: [String] = []
            if let rate = sampleRate, rate > maxRate { args += ["-ar", String(maxRate)] }
            if (channels ?? .max) > maxChannels { args += ["-ac", String(maxChannels)] }
            return args
        }

        /// Throws a clear message when ffmpeg couldn't open the file at all (instead of "has no video track").
        func requireReadable(_ url: URL) throws {
            guard opened else {
                throw ConversionError.unsupported(tr("\(url.lastPathComponent) can’t be read as video or audio. It may be damaged, incomplete or not a media file."))
            }
        }

        /// A constant rate that keeps every frame: the higher of the average rate and the base rate (tbr),
        /// since a variable-rate video's average is far below the rate of its busy parts (repeating frames in
        /// the still parts is harmless; dropping frames in the busy parts is not). Exact fractions for the
        /// NTSC rates (29.97 → 30000/1001); 30 when unknown.
        var constantRate: String {
            guard let fps = [fps, tbr].compactMap({ $0 }).filter({ $0 >= 1 && $0 <= 240 }).max() else { return "30" }
            for (approx, exact) in [(23.976, "24000/1001"), (29.97, "30000/1001"), (59.94, "60000/1001"), (119.88, "120000/1001")]
            where abs(fps - approx) < 0.02 { return exact }
            return fps == fps.rounded() ? String(Int(fps)) : String(format: "%.3f", fps)
        }

    }

    /// File sizes, as Finder shows them (decimal megabytes).
    enum ByteSize {
        static func of(_ url: URL) -> Int {
            (try? url.resourceValues(forKeys: [.fileSizeKey]))?.fileSize ?? 0
        }

        static func text(_ bytes: Int) -> String {
            ByteCountFormatter.string(fromByteCount: Int64(bytes), countStyle: .file)
        }
    }
}
