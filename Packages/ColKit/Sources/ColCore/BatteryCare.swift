import Foundation

/// One reading of the Mac's own battery, as IOKit reports it each time the level or the power source changes.
public struct BatterySample: Codable, Equatable, Sendable {
    public var time: Date
    /// 0 to 1.
    public var level: Double
    public var charging: Bool
    public var onAdapter: Bool

    public init(time: Date, level: Double, charging: Bool, onAdapter: Bool) {
        self.time = time
        self.level = min(max(level, 0), 1)
        self.charging = charging
        self.onAdapter = onAdapter
    }

    /// What the battery is doing: filling, emptying, or held where it is while the adapter runs the Mac (the charge
    /// limit reached, or full).
    public var phase: BatteryPhase {
        if charging { return .charging }
        return onAdapter ? .held : .discharging
    }

    // Short keys: a week of readings stays a few dozen kilobytes.
    enum CodingKeys: String, CodingKey {
        case time = "t", level = "l", charging = "c", onAdapter = "a"
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        time = Date(timeIntervalSince1970: try container.decode(Double.self, forKey: .time))
        level = min(max(Double(try container.decode(Int.self, forKey: .level)) / 100, 0), 1)
        charging = try container.decodeIfPresent(Bool.self, forKey: .charging) ?? false
        onAdapter = try container.decodeIfPresent(Bool.self, forKey: .onAdapter) ?? false
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(time.timeIntervalSince1970.rounded(), forKey: .time)
        try container.encode(Int((level * 100).rounded()), forKey: .level)
        if charging { try container.encode(true, forKey: .charging) }
        if onAdapter { try container.encode(true, forKey: .onAdapter) }
    }
}

public enum BatteryPhase: String, Codable, Sendable {
    case charging, discharging, held
}

/// A stretch of time the battery spent doing one thing: "charged from 23 % to 80 % between 9:10 and 10:25".
public struct BatterySession: Equatable, Sendable {
    public var phase: BatteryPhase
    public var start: Date
    public var end: Date
    public var startLevel: Double
    public var endLevel: Double

    public init(phase: BatteryPhase, start: Date, end: Date, startLevel: Double, endLevel: Double) {
        self.phase = phase
        self.start = start
        self.end = end
        self.startLevel = startLevel
        self.endLevel = endLevel
    }

    public var duration: TimeInterval { end.timeIntervalSince(start) }
    /// Positive while charging, negative while the Mac ran on its battery.
    public var change: Double { endLevel - startLevel }
}

/// What a stretch of time cost and gave back: "used 41 %, charged 57 %, plugged in 80 % of the time".
public struct BatterySummary: Equatable, Sendable {
    /// Every fall of the level added up, 0 to many times 1.
    public var used: Double
    /// Every rise added up.
    public var charged: Double
    /// The share of the time spent on the adapter, 0 to 1.
    public var onAdapter: Double

    public init(used: Double, charged: Double, onAdapter: Double) {
        self.used = used
        self.charged = charged
        self.onAdapter = onAdapter
    }
}

/// The battery's last days, read by the island's battery page. Readings come only when something changes, so a week
/// holds a few hundred of them; nothing is sampled on a timer.
public struct BatteryHistory: Codable, Equatable, Sendable {
    /// How far back the history goes.
    public static let keep: TimeInterval = 7 * 24 * 3600
    /// A ceiling whatever happens: a level that flickers between two values cannot fill the disk.
    public static let maximumSamples = 5000

    public private(set) var samples: [BatterySample]

    public init(samples: [BatterySample] = []) {
        self.samples = samples.sorted { $0.time < $1.time }
    }

    /// Adds a reading. One that says nothing new (same level, same power) is dropped, readings older than a week
    /// fall off, and a reading from the past (a clock set back) replaces what came after it. Returns whether the
    /// history changed.
    @discardableResult
    public mutating func record(_ sample: BatterySample) -> Bool {
        if let last = samples.last {
            if sample.time < last.time {
                samples.removeAll { $0.time >= sample.time }
            } else if Self.samePercent(last, sample), last.charging == sample.charging, last.onAdapter == sample.onAdapter {
                return false
            }
        }
        samples.append(sample)
        trim(now: sample.time)
        return true
    }

    /// Drops what is older than a week before `now`, and the oldest readings beyond the ceiling.
    public mutating func trim(now: Date) {
        let cutoff = now.addingTimeInterval(-Self.keep)
        if let first = samples.firstIndex(where: { $0.time >= cutoff }), first > 0 {
            // Keep the reading just before the window: the line starts at the window's left edge, not after a gap.
            samples.removeFirst(first - 1)
        }
        if samples.count > Self.maximumSamples {
            samples.removeFirst(samples.count - Self.maximumSamples)
        }
    }

    /// The readings that draw the window from `start` to now: the last one before it, then every one inside.
    public func samples(since start: Date) -> [BatterySample] {
        guard let firstInside = samples.firstIndex(where: { $0.time >= start }) else {
            return samples.last.map { [$0] } ?? []
        }
        return Array(samples[max(firstInside - 1, 0)...])
    }

    /// The window cut into stretches of charging, running on battery, and held on the adapter. Each reading holds
    /// until the next; the last one holds until `now`. Stretches shorter than `minimum` are folded into their
    /// neighbours, so a blip of a few seconds does not show as a session.
    public func sessions(since start: Date, now: Date, minimum: TimeInterval = 120) -> [BatterySession] {
        let readings = samples(since: start)
        guard !readings.isEmpty else { return [] }
        var sessions: [BatterySession] = []
        for (index, reading) in readings.enumerated() {
            let from = max(reading.time, start)
            let to = index + 1 < readings.count ? readings[index + 1].time : now
            guard to > from else { continue }
            let endLevel = index + 1 < readings.count ? readings[index + 1].level : reading.level
            if var last = sessions.last, last.phase == reading.phase {
                last.end = to
                last.endLevel = endLevel
                sessions[sessions.count - 1] = last
            } else {
                sessions.append(BatterySession(phase: reading.phase, start: from, end: to, startLevel: reading.level, endLevel: endLevel))
            }
        }
        // Fold the blips into what came before them, then join neighbours that now match.
        var folded: [BatterySession] = []
        for session in sessions {
            if var last = folded.last, session.duration < minimum || last.phase == session.phase {
                last.end = session.end
                last.endLevel = session.endLevel
                folded[folded.count - 1] = last
            } else {
                folded.append(session)
            }
        }
        return folded
    }

    /// What the window used and charged, and how long it spent on the adapter.
    public func summary(since start: Date, now: Date) -> BatterySummary {
        let readings = samples(since: start)
        guard let first = readings.first else { return BatterySummary(used: 0, charged: 0, onAdapter: 0) }
        var used = 0.0
        var charged = 0.0
        var plugged: TimeInterval = 0
        var previous = first
        for reading in readings.dropFirst() {
            let delta = reading.level - previous.level
            if delta < 0 { used -= delta } else { charged += delta }
            plugged += previous.onAdapter ? max(0, reading.time.timeIntervalSince(max(previous.time, start))) : 0
            previous = reading
        }
        if previous.onAdapter { plugged += max(0, now.timeIntervalSince(max(previous.time, start))) }
        let span = now.timeIntervalSince(start)
        return BatterySummary(used: used, charged: charged, onAdapter: span > 0 ? min(plugged / span, 1) : 0)
    }

    private static func samePercent(_ a: BatterySample, _ b: BatterySample) -> Bool {
        (a.level * 100).rounded() == (b.level * 100).rounded()
    }
}

/// The battery's state of health, read from IOKit when the battery page shows.
public struct BatteryHealth: Equatable, Sendable {
    public var cycleCount: Int?
    /// What the battery holds today against what it held new, 0 to 1, as System Settings shows it.
    public var capacity: Double?
    /// Degrees Celsius.
    public var temperature: Double?
    /// The power adapter's rating in watts, while one is connected.
    public var adapterWatts: Int?
    /// The cycles the battery is designed for, 1000 on recent Macs.
    public var designCycles: Int?

    public init(cycleCount: Int? = nil, capacity: Double? = nil, temperature: Double? = nil, adapterWatts: Int? = nil, designCycles: Int? = nil) {
        self.cycleCount = cycleCount
        self.capacity = capacity
        self.temperature = temperature
        self.adapterWatts = adapterWatts
        self.designCycles = designCycles
    }

    /// Capacity from the battery's figures: the charge it holds when full against its design, never above 100 %, as
    /// macOS rounds it.
    public static func capacity(nominal: Int?, design: Int?) -> Double? {
        guard let nominal, let design, nominal > 0, design > 0 else { return nil }
        return min(Double(nominal) / Double(design), 1)
    }
}

/// A piece of advice the battery pages give, from what the Mac says, what the history shows and what the Mac does now:
/// most come with something to do about it, in one click.
public enum BatteryAdvice: Equatable, Sendable {
    /// Plugged in most of the time and charging to 100 %: an 80 % limit is what Apple suggests.
    case setLimit
    /// The battery is warm: charging pauses on its own when it gets hot, and heat ages it.
    case hot(celsius: Double)
    /// The adapter is too weak for this Mac: it charges slowly, or the level falls while plugged in.
    case weakCharger(watts: Int?)
    /// On battery and running low, Low Power Mode off.
    case lowPowerMode
    /// On battery, one app uses most of the processor's energy.
    case heavyApp(AppEnergy)
    /// On battery with the screen near full brightness.
    case brightScreen(Double)
    /// On battery, the keyboard lit, the level halfway down or lower.
    case keyboardLight
    /// On battery, apps keep the Mac from sleeping on its own.
    case keepsAwake([String])
    /// The battery ran nearly empty several times in the last days.
    case deepDischarges(Int)
    /// The battery holds less than 80 % of its first capacity.
    case worn(capacity: Double)

    /// Above this, in degrees Celsius, the page says the battery is warm.
    public static let warmBattery = 40.0
    /// Below this, in watts, an adapter is too weak for any Mac laptop (a MacBook Air ships with 30 W).
    public static let weakAdapter = 30
    /// Plugged in at least this share of the last days: the Mac lives on its adapter.
    public static let mostlyPlugged = 0.7
    /// At or under this level on battery, Low Power Mode is worth it.
    public static let lowLevel = 0.3
    /// An app this hungry, in watts of processor energy, and taking this share of all the apps' energy, is worth naming.
    public static let heavyWatts = 1.0
    public static let heavyShare = 0.4
    /// A screen this bright, 0 to 1, is worth dimming on battery.
    public static let brightLevel = 0.8
    /// The brightness the advice offers.
    public static let dimmedLevel = 0.6
    /// Times nearly empty in the window before the advice shows.
    public static let deepTimes = 2
    /// Apple designs a Mac's battery to retain up to 80 % of its original capacity at its maximum cycle count.
    public static let wornCapacity = 0.8

    /// Whether the island's one line may show it: what needs doing, not the gentler tips the pages list.
    public var showsInIsland: Bool {
        switch self {
        case .hot, .weakCharger, .lowPowerMode, .heavyApp, .setLimit: true
        case .brightScreen, .keyboardLight, .keepsAwake, .deepDischarges, .worn: false
        }
    }

    /// The advice that applies now, most important first.
    /// - Parameters:
    ///   - limit: the charge limit in percent, nil where macOS has none; 100 means off.
    ///   - history: the last days, to tell a Mac that lives on its adapter, and one that loses charge while plugged in.
    ///   - context: what the Mac does now, read while a battery page shows.
    public static func advice(limit: Int?, health: BatteryHealth, history: BatteryHistory, now: Date,
                              context: BatteryContext? = nil) -> [BatteryAdvice] {
        var advice: [BatteryAdvice] = []
        if let celsius = health.temperature, celsius >= warmBattery {
            advice.append(.hot(celsius: celsius))
        }
        if let watts = health.adapterWatts, watts < weakAdapter {
            advice.append(.weakCharger(watts: watts))
        } else if losesChargeWhilePlugged(history, now: now) {
            advice.append(.weakCharger(watts: health.adapterWatts))
        }
        if let context, context.onBattery {
            if !context.lowPowerMode, let level = context.level, level <= lowLevel {
                advice.append(.lowPowerMode)
            }
            if let top = context.apps.first, top.watts >= heavyWatts {
                let total = context.apps.reduce(0) { $0 + $1.watts }
                if total > 0, top.watts / total >= heavyShare { advice.append(.heavyApp(top)) }
            }
            if let brightness = context.brightness, brightness >= brightLevel {
                advice.append(.brightScreen(brightness))
            }
            if let light = context.keyboardLight, light > 0, let level = context.level, level <= 0.5 {
                advice.append(.keyboardLight)
            }
            if !context.keepsAwake.isEmpty {
                advice.append(.keepsAwake(context.keepsAwake))
            }
        }
        if let limit, limit >= 100 {
            let summary = history.summary(since: now.addingTimeInterval(-3 * 24 * 3600), now: now)
            if summary.onAdapter >= mostlyPlugged { advice.append(.setLimit) }
        }
        let week = context?.stats ?? history.stats(since: now.addingTimeInterval(-BatteryHistory.keep), now: now)
        if week.deepDischarges >= deepTimes {
            advice.append(.deepDischarges(week.deepDischarges))
        }
        if let capacity = health.capacity, capacity < wornCapacity {
            advice.append(.worn(capacity: capacity))
        }
        return advice
    }

    /// In the last hour, the level fell by at least 3 points while the adapter stayed connected and nothing was held.
    static func losesChargeWhilePlugged(_ history: BatteryHistory, now: Date) -> Bool {
        let readings = history.samples(since: now.addingTimeInterval(-3600))
        guard readings.count >= 2, readings.allSatisfy({ $0.onAdapter && !$0.charging }) else { return false }
        guard let first = readings.first, let last = readings.last else { return false }
        return first.level - last.level >= 0.03
    }
}
