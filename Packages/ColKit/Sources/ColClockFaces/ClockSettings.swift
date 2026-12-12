import Foundation
import ImageIO
import UniformTypeIdentifiers

/// The faces Col Clock can wear.
public enum ClockFace: String, Codable, CaseIterable, Identifiable, Sendable {
    /// The time in rounded figures, the date above it.
    case quiet
    /// A wall clock: a steel case, an engraved dial, applied markers and hands that glow at night.
    case wall
    /// A pilot's dial: large figures, a triangle at twelve, sword hands, all of them glowing at night.
    case pilot
    /// Two cards that flip, as the clocks of old stations do.
    case flip
    /// The hours over the minutes, as large as the screen allows.
    case giant
    /// The user's own picture under the hands.
    case picture

    public var id: String { rawValue }

    /// Whether the face has hands.
    public var isAnalog: Bool { self == .wall || self == .pilot || self == .picture }

    /// Whether the face changes with the colour chosen.
    public var hasColour: Bool { self != .quiet && self != .picture }
}

/// The colour of a dial, of the cards or of the figures.
public enum ClockColour: String, Codable, CaseIterable, Identifiable, Sendable {
    case midnight, black, silver, green, salmon, burgundy
    public var id: String { rawValue }
}

/// The light the markers and the hands give back in the dark.
public enum ClockGlow: String, Codable, CaseIterable, Identifiable, Sendable {
    case green, blue, orange
    public var id: String { rawValue }
}

/// When the lights go out on the clock.
public enum ClockNight: String, Codable, CaseIterable, Identifiable, Sendable {
    /// From eight in the evening to seven in the morning.
    case automatic
    case always
    case never
    public var id: String { rawValue }

    public static let evening = 20
    public static let morning = 7

    public func isNight(at date: Date, calendar: Calendar = .current) -> Bool {
        switch self {
        case .always: return true
        case .never: return false
        case .automatic:
            let hour = calendar.component(.hour, from: date)
            return hour >= Self.evening || hour < Self.morning
        }
    }
}

/// What Col Clock shows, chosen in Col's settings and read by the screen saver from a file: the saver runs in a
/// process of the system that may read the disk but shares no defaults with Col.
public struct ClockSettings: Codable, Equatable, Sendable {
    public var face: ClockFace = .quiet
    public var colour: ClockColour = .midnight
    public var glow: ClockGlow = .green
    public var night: ClockNight = .automatic
    public var showsDate = true
    public var showsSeconds = true
    /// The user's pictures, and the one under the hands.
    public var pictures: [ClockPicture] = []
    public var pictureID: String?

    /// The picture under the hands: the one chosen, or else the first.
    public var picture: ClockPicture? {
        get { pictures.first { $0.id == pictureID } ?? pictures.first }
        set {
            guard let newValue else { return }
            if let place = pictures.firstIndex(where: { $0.id == newValue.id }) { pictures[place] = newValue } else { pictures.append(newValue) }
            pictureID = newValue.id
        }
    }

    public init() {}

    /// A file written by another version of Col keeps all it has in common with this one.
    public init(from decoder: any Decoder) throws {
        self.init()
        let values = try decoder.container(keyedBy: CodingKeys.self)
        func read<Value: Decodable>(_ key: CodingKeys, into value: inout Value) {
            if let found = try? values.decodeIfPresent(Value.self, forKey: key) { value = found }
        }
        read(.face, into: &face)
        read(.colour, into: &colour)
        read(.glow, into: &glow)
        read(.night, into: &night)
        read(.showsDate, into: &showsDate)
        read(.showsSeconds, into: &showsSeconds)
        read(.pictures, into: &pictures)
        read(.pictureID, into: &pictureID)
    }
}

/// A picture of the user's, as a dial: how it sits under the hands, and the hands it takes.
public struct ClockPicture: Codable, Equatable, Identifiable, Sendable {
    public enum Shape: String, Codable, CaseIterable, Identifiable, Sendable {
        /// A circle of the picture in a steel case.
        case cased
        /// A circle of the picture, bare.
        case round
        /// The picture as it is, hung on the wall: for a clock already cut out of its background.
        case free
        /// The picture over the whole screen: for the photograph of a clock in its room.
        case full
        public var id: String { rawValue }
    }

    public enum Hands: String, Codable, CaseIterable, Identifiable, Sendable {
        case steel, black
        public var id: String { rawValue }
    }

    public var id: String
    /// What its file was called.
    public var name: String?
    public var shape = Shape.cased
    public var hands = Hands.steel
    /// The length of the hands, 1 reaching nearly to the edge.
    public var reach = 1.0
    /// The picture's size, 1 filling its circle, and its place, in radii of that circle.
    public var zoom = 1.0
    public var x = 0.0
    public var y = 0.0

    /// The small dials of the picture that Col keeps right, with the hands that come with it.
    public var dials: [Dial] = []

    /// A hand on a dial of its own, as on a perpetual calendar. Its place is in halves of the picture's height.
    public struct Dial: Codable, Equatable, Sendable {
        public enum Shows: String, Codable, CaseIterable, Sendable { case weekday, date, month, week, leap }
        public var shows: Shows
        public var x: Double
        public var y: Double

        public init(shows: Shows, x: Double, y: Double) {
            self.shows = shows
            self.x = x
            self.y = y
        }

        /// The part of a turn its hand has made, clockwise from twelve: Sunday, the 31st, January, week 52 and the leap
        /// year stand at twelve.
        public func turn(at date: Date, in zone: TimeZone = .current) -> Double {
            var calendar = Calendar(identifier: .gregorian), weeks = Calendar(identifier: .iso8601)
            calendar.timeZone = zone
            weeks.timeZone = zone
            let day = calendar.dateComponents([.year, .month, .day, .weekday], from: date)
            return switch shows {
            case .weekday: Double((day.weekday ?? 1) - 1) / 7
            case .date: Double((day.day ?? 1) % 31) / 31
            case .month: Double((day.month ?? 1) - 1) / 12
            case .week: Double(weeks.component(.weekOfYear, from: date) % 52) / 52
            case .leap: Double((day.year ?? 0) % 4) / 4
            }
        }
    }

    public static let reaches = 0.1...1.0
    public static let zooms = 0.5...4.0

    public init(id: String = UUID().uuidString) { self.id = id }

    public init(from decoder: any Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        self.init(id: try values.decode(String.self, forKey: .id))
        name = try? values.decode(String.self, forKey: .name)
        shape = (try? values.decode(Shape.self, forKey: .shape)) ?? shape
        hands = (try? values.decode(Hands.self, forKey: .hands)) ?? hands
        func number(_ key: CodingKeys, _ range: ClosedRange<Double>, _ usual: Double) -> Double {
            guard let found = try? values.decode(Double.self, forKey: key), found.isFinite else { return usual }
            return min(max(found, range.lowerBound), range.upperBound)
        }
        reach = number(.reach, Self.reaches, 1)
        zoom = number(.zoom, Self.zooms, 1)
        x = number(.x, -4...4, 0)
        y = number(.y, -4...4, 0)
        dials = (try? values.decode([Dial].self, forKey: .dials)) ?? []
    }
}

/// What a picture face is drawn from. The picture is all it takes; one that comes with its own night, or with its own
/// hands cut out of the same photograph, says so with more files beside it.
public struct ClockArt: @unchecked Sendable {
    /// A part of the clock, as it looks by day and by night.
    public struct Part {
        public let day: CGImage
        public let night: CGImage?

        public init(day: CGImage, night: CGImage? = nil) {
            self.day = day
            self.night = night
        }
    }

    public let picture: Part
    /// Whether it brings its own hands: nothing about them is left to choose.
    public var hasHands: Bool { hands["hour"] != nil && hands["minute"] != nil }
    /// Hands pointing at twelve, their axis in the middle of their image, at the scale of the picture.
    public var hands: [String: Part] = [:]

    public init(picture: Part, hands: [String: Part] = [:]) {
        self.picture = picture
        self.hands = hands
    }
}

/// The folder Col writes and the screen saver reads: the settings, and the user's pictures. Nothing in it leaves the Mac.
public struct ClockStore: Sendable {
    public let folder: URL

    public init(folder: URL = ClockStore.standardFolder) {
        self.folder = folder
    }

    /// `~/Library/Application Support/Col/Clock`, from the account's record: in the saver's sandbox the home directory
    /// is the sandbox's own.
    public static var standardFolder: URL {
        let home = getpwuid(getuid()).flatMap { $0.pointee.pw_dir }.map { String(cString: $0) } ?? NSHomeDirectory()
        return URL(fileURLWithPath: home, isDirectory: true)
            .appendingPathComponent("Library/Application Support/Col/Clock", isDirectory: true)
    }

    private var settingsFile: URL { folder.appendingPathComponent("clock.json") }
    public var picturesFolder: URL { folder.appendingPathComponent("Pictures", isDirectory: true) }

    /// The folder of a picture: `picture.heic`, and beside it, when the picture has them, `hour`, `minute` and the hands
    /// of its small dials, each with its `-night`.
    public func folder(of id: String) -> URL {
        // The name comes from a file: only a plain one leads anywhere, and never out of the folder.
        picturesFolder.appendingPathComponent(String(id.filter { $0.isLetter || $0.isNumber || $0 == "-" }), isDirectory: true)
    }

    public func load() -> ClockSettings {
        guard let data = try? Data(contentsOf: settingsFile) else { return ClockSettings() }
        return (try? JSONDecoder().decode(ClockSettings.self, from: data)) ?? ClockSettings()
    }

    public func save(_ settings: ClockSettings) throws {
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        try encoder.encode(settings).write(to: settingsFile, options: .atomic)
    }

    // MARK: Pictures

    public enum PictureError: Error { case unreadable }

    /// The largest side kept: enough for a large display.
    public static let pictureSide = 3840

    /// `side`: the largest side to read the picture at, for a small view of it. Its hands come at the same scale.
    public func art(for picture: ClockPicture?, side: Int = ClockStore.pictureSide) -> ClockArt? {
        guard let picture else { return nil }
        let folder = folder(of: picture.id)
        guard let full = Self.side(of: folder.appendingPathComponent("picture.heic")) else { return nil }
        let scale = min(1, Double(side) / Double(full))
        func part(_ name: String) -> ClockArt.Part? {
            Self.picture(at: folder.appendingPathComponent(name + ".heic"), scale: scale).map {
                ClockArt.Part(day: $0, night: Self.picture(at: folder.appendingPathComponent(name + "-night.heic"), scale: scale))
            }
        }
        guard let face = part("picture") else { return nil }
        let names = ["hour", "minute"] + picture.dials.map(\.shows.rawValue)
        return ClockArt(picture: face, hands: Dictionary(names.compactMap { name in part(name).map { (name, $0) } }) { first, _ in first })
    }

    /// Takes a copy of a picture, upright and no larger than needed. Drawn again rather than copied, it keeps nothing
    /// of the original file: neither where nor when it was taken.
    public func add(_ url: URL) throws -> ClockPicture {
        guard let side = Self.side(of: url),
              let picture = Self.picture(at: url, scale: min(1, Double(Self.pictureSide) / Double(side))) else { throw PictureError.unreadable }
        var added = ClockPicture()
        added.name = url.deletingPathExtension().lastPathComponent
        try FileManager.default.createDirectory(at: folder(of: added.id), withIntermediateDirectories: true)
        if Self.isCutOut(picture) { added.shape = .free }
        let data = NSMutableData()
        // Read back by its content, not by its name: a Mac that cannot write HEIC writes PNG.
        guard Self.write(picture, as: .heic, into: data) || Self.write(picture, as: .png, into: data) else { throw PictureError.unreadable }
        try (data as Data).write(to: folder(of: added.id).appendingPathComponent("picture.heic"), options: .atomic)
        return added
    }

    public func remove(_ id: String) {
        guard folder(of: id).lastPathComponent != picturesFolder.lastPathComponent else { return }
        try? FileManager.default.trashItem(at: folder(of: id), resultingItemURL: nil)
    }

    private static func write(_ picture: CGImage, as type: UTType, into data: NSMutableData) -> Bool {
        data.length = 0
        guard let destination = CGImageDestinationCreateWithData(data, type.identifier as CFString, 1, nil) else { return false }
        CGImageDestinationAddImage(destination, picture, [kCGImageDestinationLossyCompressionQuality: 0.9] as CFDictionary)
        return CGImageDestinationFinalize(destination)
    }

    /// Whether a picture is clear in its corners: a clock already cut out.
    private static func isCutOut(_ picture: CGImage) -> Bool {
        guard ![.none, .noneSkipFirst, .noneSkipLast].contains(picture.alphaInfo) else { return false }
        let side = 24
        guard let context = CGContext(data: nil, width: side, height: side, bitsPerComponent: 8, bytesPerRow: side * 4, space: CGColorSpaceCreateDeviceRGB(),
                                      bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return false }
        context.draw(picture, in: CGRect(x: 0, y: 0, width: side, height: side))
        guard let bytes = context.data?.assumingMemoryBound(to: UInt8.self) else { return false }
        return [0, side - 1, side * (side - 1), side * side - 1].allSatisfy { bytes[$0 * 4 + 3] < 25 }
    }

    /// The largest side of a picture, in pixels.
    private static func side(of url: URL) -> Int? {
        guard let source = CGImageSourceCreateWithURL(url as CFURL, nil),
              let properties = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any],
              let width = properties[kCGImagePropertyPixelWidth] as? Int, let height = properties[kCGImagePropertyPixelHeight] as? Int else { return nil }
        return max(width, height)
    }

    /// A picture read upright, at a part of its size.
    private static func picture(at url: URL, scale: Double) -> CGImage? {
        guard let side = side(of: url), let source = CGImageSourceCreateWithURL(url as CFURL, nil) else { return nil }
        return CGImageSourceCreateThumbnailAtIndex(source, 0, [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceShouldCacheImmediately: true,
            kCGImageSourceThumbnailMaxPixelSize: max(1, Int((Double(side) * scale).rounded())),
        ] as CFDictionary)
    }

    /// Changes when the settings do, or a picture: cheap enough to look at every second.
    public var stamp: [Date?] {
        [settingsFile, picturesFolder].map {
            (try? FileManager.default.attributesOfItem(atPath: $0.path))?[.modificationDate] as? Date
        }
    }
}
