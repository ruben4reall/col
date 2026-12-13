import Foundation

/// One of the Mac's readings the one icon can carry: in its ring, in its centre, in its four dots, beside it once it
/// unfolds, and in its panel.
public enum MacReading: String, CaseIterable, Codable, Sendable, Identifiable {
    case battery, wifi, bluetooth, volume, network, memory, processor, disk
    public var id: String { rawValue }

    /// The symbol that stands for the reading, whatever it says. Bluetooth's own rune is drawn by the app.
    public var symbol: String {
        switch self {
        case .battery: "battery.75percent"
        case .wifi: "wifi"
        case .bluetooth: "dot.radiowaves.left.and.right"
        case .volume: "speaker.wave.2.fill"
        case .network: "arrow.up.arrow.down"
        case .memory: "memorychip"
        case .processor: "cpu"
        case .disk: "internaldrive"
        }
    }

    /// A load: the fuller it is, the worse.
    public var isLoad: Bool { self == .memory || self == .processor || self == .disk }

    /// The readings that have to be sampled; the others say when they change.
    public var isSampled: Bool { self == .network || isLoad }
}

/// What a reading says now.
public struct ReadingValue: Equatable, Sendable {
    /// 0 to 1: the battery's level, the Wi-Fi's strength, the volume, how full or how busy. Nil when there is nothing to
    /// say: no battery, Wi-Fi off, no device.
    public var fraction: Double?
    /// The dots to light, 0 to 4, when they do not simply follow the fraction: devices connected, traffic by powers of ten.
    public var dots: Int?
    /// In two or three characters, for the figure in the ring or the centre.
    public var figure: String?
    /// In a few words, beside the icon and in the panel: "73 %", "12 kB/s", "210 GB".
    public var text: String
    /// Works, but is off, muted or without a network.
    public var isOff: Bool
    /// Charging or held on the adapter.
    public var isPlugged: Bool
    public var isLowPower: Bool

    public init(fraction: Double? = nil, dots: Int? = nil, figure: String? = nil, text: String = "", isOff: Bool = false,
                isPlugged: Bool = false, isLowPower: Bool = false) {
        self.fraction = fraction
        self.dots = dots
        self.figure = figure
        self.text = text
        self.isOff = isOff
        self.isPlugged = isPlugged
        self.isLowPower = isLowPower
    }

    public var litDots: Int {
        if isOff { return 0 }
        return dots ?? fraction.map { OneIconMath.dots(for: $0) } ?? 0
    }
}

public enum OneIconMath {
    /// Four dots for a share: a quarter each, rounded, and never none for something that is not nothing.
    public static func dots(for fraction: Double) -> Int {
        guard fraction > 0.005 else { return 0 }
        return min(4, max(1, Int((fraction * 4).rounded())))
    }

    /// Traffic by powers of ten, as it is felt: a trickle, browsing, a download, a fast one.
    public static func dots(forRate bytesPerSecond: Double) -> Int {
        switch bytesPerSecond {
        case ..<1_000: 0
        case ..<50_000: 1
        case ..<500_000: 2
        case ..<5_000_000: 3
        default: 4
        }
    }

    /// Where a rate stands between 1 kB/s and 100 MB/s, by powers of ten.
    public static func fraction(forRate bytesPerSecond: Double) -> Double {
        guard bytesPerSecond > 1_000 else { return 0 }
        return min(1, log10(bytesPerSecond / 1_000) / 5)
    }

    /// The strength of a Wi-Fi signal, from its power in dBm: full from -50, gone under -90.
    public static func strength(rssi: Int) -> Double {
        guard rssi < 0 else { return 0 }
        return min(1, max(0, Double(rssi + 90) / 40))
    }

    /// A rate in as few characters as it can be read in: "0 K", "12 K", "3.4 M".
    public static func shortRate(_ bytesPerSecond: Double) -> String {
        if bytesPerSecond >= 10_000_000 { return "\(Int((bytesPerSecond / 1_000_000).rounded()))M" }
        if bytesPerSecond >= 999_500 { return String(format: "%.1fM", bytesPerSecond / 1_000_000) }
        return "\(Int((max(0, bytesPerSecond) / 1_000).rounded()))K"
    }

    /// 3 h 05 as "3 h 05", under an hour "48 min": hours and minutes as `locale` writes them.
    public static func duration(minutes: Int, locale: Locale = .autoupdatingCurrent) -> String {
        let allowed: Set<Duration.UnitsFormatStyle.Unit> = minutes >= 60 ? [.hours, .minutes] : [.minutes]
        return Duration.seconds(minutes * 60).formatted(.units(allowed: allowed, width: .abbreviated).locale(locale))
    }

    /// How long the Mac has been on: days and hours, then hours and minutes.
    public static func uptime(seconds: TimeInterval, locale: Locale = .autoupdatingCurrent) -> String {
        let allowed: Set<Duration.UnitsFormatStyle.Unit> = seconds >= 86_400 ? [.days, .hours] : seconds >= 3_600 ? [.hours, .minutes] : [.minutes]
        return Duration.seconds(Int(seconds)).formatted(.units(allowed: allowed, width: .abbreviated).locale(locale))
    }
}

/// The ring, as a line from its lower left end, over the top, to its lower right end: 0 to 1 along it. It opens below,
/// where the dots sit, over the top for the figure, and at its right end for the bolt.
public struct OneIconRing: Equatable, Sendable {
    /// The ring's two ends, in degrees, counted anticlockwise from the right as in geometry.
    public static let start = 204.0
    public static let end = -24.0
    public static var sweep: Double { start - end }
    /// The four dots, on the same circle, under the ring.
    public static let dotAngles = [228.0, 256.0, 284.0, 312.0]

    public struct Piece: Equatable, Sendable {
        public var from: Double
        public var to: Double
        public var isLit: Bool
        public init(from: Double, to: Double, isLit: Bool) {
            self.from = from
            self.to = to
            self.isLit = isLit
        }
    }

    /// The opening over the top for a figure of `characters`, and the one for the bolt, which takes the ring's right end.
    public static func gaps(figure characters: Int, bolt: Bool) -> [ClosedRange<Double>] {
        var gaps: [ClosedRange<Double>] = []
        if characters > 0 {
            let half = [0.105, 0.16, 0.2][min(characters, 3) - 1]
            gaps.append((0.5 - half)...(0.5 + half))
        }
        if bolt { gaps.append(position(of: 20)...1) }
        return gaps
    }

    /// Where an angle falls along the ring.
    public static func position(of angle: Double) -> Double { (start - angle) / sweep }
    public static func angle(at position: Double) -> Double { start - position * sweep }

    /// What to draw: the lit part up to `fraction`, then the track, each cut where the ring opens. Crumbs too short to be
    /// seen are left out. The figure's opening never makes the ring lie: each side of it lights by its own length.
    public static func pieces(fraction: Double?, gaps: [ClosedRange<Double>]) -> [Piece] {
        var spans: [(Double, Double)] = []
        var cursor = 0.0
        for gap in gaps.sorted(by: { $0.lowerBound < $1.lowerBound }) {
            if gap.lowerBound > cursor { spans.append((cursor, gap.lowerBound)) }
            cursor = max(cursor, gap.upperBound)
        }
        if cursor < 1 { spans.append((cursor, 1)) }
        // The fraction runs over what is drawn, not over the openings: at 50 % half of the visible line is lit.
        let total = spans.reduce(0) { $0 + $1.1 - $1.0 }
        var lit = min(max(fraction ?? 0, 0), 1) * total
        var pieces: [Piece] = []
        for (from, to) in spans {
            let part = min(lit, to - from)
            lit -= part
            if part > 0.012 { pieces.append(Piece(from: from, to: from + part, isLit: true)) }
            if to - from - part > 0.012 { pieces.append(Piece(from: from + part, to: to, isLit: false)) }
        }
        return pieces
    }
}

/// The ring's colour. Automatic keeps the menu bar's own ink, and takes a colour when it says something, as macOS's
/// battery does: green on the adapter, yellow in Low Power Mode, red when low.
public enum OneIconColour: String, CaseIterable, Codable, Sendable, Identifiable {
    case automatic, monochrome, accent, meadow, ocean, indigo, violet, rose, sunset, aurora
    public var id: String { rawValue }

    /// From the ring's start to its end; empty for the menu bar's ink, and for the accent colour, which the app knows.
    public var stops: [RGBA] {
        switch self {
        case .automatic, .monochrome, .accent: []
        case .meadow: [RGBA(red: 0.19, green: 0.82, blue: 0.35), RGBA(red: 0.19, green: 0.82, blue: 0.35)]
        case .ocean: [RGBA(red: 0.35, green: 0.84, blue: 0.98), RGBA(red: 0.05, green: 0.5, blue: 1)]
        case .indigo: [RGBA(red: 0.52, green: 0.56, blue: 1), RGBA(red: 0.35, green: 0.34, blue: 0.9)]
        case .violet: [RGBA(red: 0.82, green: 0.55, blue: 1), RGBA(red: 0.63, green: 0.3, blue: 0.93)]
        case .rose: [RGBA(red: 1, green: 0.55, blue: 0.69), RGBA(red: 1, green: 0.24, blue: 0.46)]
        case .sunset: [RGBA(red: 1, green: 0.8, blue: 0.2), RGBA(red: 1, green: 0.35, blue: 0.27)]
        case .aurora: [RGBA(red: 0.3, green: 0.93, blue: 0.6), RGBA(red: 0.25, green: 0.7, blue: 1), RGBA(red: 0.72, green: 0.45, blue: 1)]
        }
    }

    /// What Automatic says about a value: nil for the menu bar's ink.
    public static func automatic(_ reading: MacReading, _ value: ReadingValue) -> RGBA? {
        guard let fraction = value.fraction else { return nil }
        switch reading {
        case .battery:
            if value.isLowPower { return .yellow }
            if value.isPlugged { return .green }
            return fraction <= 0.2 ? .red : nil
        case .memory, .processor, .disk:
            return fraction >= 0.92 ? .red : fraction >= 0.8 ? .orange : nil
        case .wifi, .bluetooth, .volume, .network:
            return nil
        }
    }
}

public enum OneIconSize: String, CaseIterable, Codable, Sendable, Identifiable {
    case small, medium, large
    public var id: String { rawValue }
    /// The side of the mark, in points.
    public var side: Double {
        switch self {
        case .small: 18
        case .medium: 20
        case .large: 22
        }
    }
}

/// What the icon shows and how: the part a profile remembers.
public struct OneIconSetup: Codable, Equatable, Sendable {
    public var ring: MacReading?
    public var centre: MacReading?
    public var dots: MacReading?
    public var colour: OneIconColour
    /// The ring's figure, over its top.
    public var showsFigure: Bool
    /// The bolt beside a battery that charges.
    public var showsBolt: Bool
    /// The readings the icon unfolds into, from left to right.
    public var unfolded: [MacReading]

    public init(ring: MacReading? = .battery, centre: MacReading? = .wifi, dots: MacReading? = .volume, colour: OneIconColour = .automatic,
                showsFigure: Bool = true, showsBolt: Bool = true, unfolded: [MacReading] = [.network, .volume, .wifi, .battery]) {
        self.ring = ring
        self.centre = centre
        self.dots = dots
        self.colour = colour
        self.showsFigure = showsFigure
        self.showsBolt = showsBolt
        self.unfolded = unfolded
    }

    /// Reads a setup an older or a newer Col wrote: what it does not know keeps its usual value.
    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        let usual = OneIconSetup()
        func reading(_ key: CodingKeys) -> MacReading? { (try? container.decodeIfPresent(MacReading.self, forKey: key)) ?? nil }
        ring = reading(.ring)
        centre = reading(.centre)
        dots = reading(.dots)
        colour = ((try? container.decodeIfPresent(OneIconColour.self, forKey: .colour)) ?? nil) ?? usual.colour
        showsFigure = ((try? container.decodeIfPresent(Bool.self, forKey: .showsFigure)) ?? nil) ?? usual.showsFigure
        showsBolt = ((try? container.decodeIfPresent(Bool.self, forKey: .showsBolt)) ?? nil) ?? usual.showsBolt
        let names = ((try? container.decodeIfPresent([String].self, forKey: .unfolded)) ?? nil)
        unfolded = names.map { $0.compactMap(MacReading.init) } ?? usual.unfolded
    }

    /// Every reading the folded icon needs.
    public var inTheMark: Set<MacReading> { Set([ring, centre, dots].compactMap { $0 }) }

    /// Puts a reading in a slot or takes it out; one already elsewhere in the mark changes places with it, so the icon
    /// never says the same thing twice.
    public mutating func put(_ reading: MacReading?, in slot: WritableKeyPath<OneIconSetup, MacReading?>) {
        let former = self[keyPath: slot]
        if let reading {
            for other in [\OneIconSetup.ring, \.centre, \.dots] where other != slot && self[keyPath: other] == reading {
                self[keyPath: other] = former
            }
        }
        self[keyPath: slot] = reading
    }
}

/// A setup with a name, to switch to in one click.
public struct OneIconProfile: Codable, Equatable, Sendable, Identifiable {
    public var id: String
    public var name: String
    public var setup: OneIconSetup

    public init(id: String = UUID().uuidString, name: String, setup: OneIconSetup) {
        self.id = id
        self.name = name
        self.setup = setup
    }

    /// The ones that come with Col; their names are translated by the app.
    public static let builtIn: [OneIconProfile] = [
        OneIconProfile(id: "everyday", name: "Everyday", setup: OneIconSetup()),
        OneIconProfile(id: "work", name: "Work", setup: OneIconSetup(
            ring: .processor, centre: .wifi, dots: .memory, colour: .ocean, unfolded: [.network, .memory, .processor, .wifi, .battery])),
        OneIconProfile(id: "travel", name: "Travel", setup: OneIconSetup(
            ring: .battery, centre: .wifi, dots: .network, colour: .sunset, unfolded: [.network, .bluetooth, .wifi, .battery])),
        OneIconProfile(id: "minimal", name: "Minimal", setup: OneIconSetup(
            ring: .battery, centre: .wifi, dots: nil, colour: .monochrome, showsFigure: false, unfolded: [.wifi, .battery])),
    ]
}
