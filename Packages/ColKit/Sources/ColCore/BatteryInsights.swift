import Foundation

/// What the battery's last days say in figures: how fast it empties on battery, how long a full charge lasts at that
/// pace, how often it charged, how low it went, how long it sat full on the adapter. Read from the history the Mac
/// already keeps: nothing is sampled for it.
public struct BatteryStats: Equatable, Sendable {
    /// Charge used per hour of work on battery, 0 to 1; nil before twenty minutes of it.
    public var drainPerHour: Double?
    /// Time on battery the drain was measured on: the Mac awake and in use.
    public var measuredOnBattery: TimeInterval
    /// Time on battery in all, sleep included.
    public var onBattery: TimeInterval
    /// Charges that added at least five points.
    public var charges: Int
    /// The lowest level reached.
    public var lowest: Double?
    /// The times the level fell under 10 %.
    public var deepDischarges: Int
    /// Time on the adapter with the battery at 95 % or more.
    public var heldFull: TimeInterval
    /// The share of the window spent on the adapter, 0 to 1.
    public var onAdapter: Double
    /// How much of the window the history covers.
    public var span: TimeInterval

    public init(drainPerHour: Double? = nil, measuredOnBattery: TimeInterval = 0, onBattery: TimeInterval = 0, charges: Int = 0,
                lowest: Double? = nil, deepDischarges: Int = 0, heldFull: TimeInterval = 0, onAdapter: Double = 0, span: TimeInterval = 0) {
        self.drainPerHour = drainPerHour
        self.measuredOnBattery = measuredOnBattery
        self.onBattery = onBattery
        self.charges = charges
        self.lowest = lowest
        self.deepDischarges = deepDischarges
        self.heldFull = heldFull
        self.onAdapter = onAdapter
        self.span = span
    }

    /// How long a full battery lasts at the drain seen.
    public var fullChargeLasts: TimeInterval? {
        guard let drainPerHour, drainPerHour > 0 else { return nil }
        return 3600 / drainPerHour
    }

    /// Less than this on battery, measured, and the drain is not told.
    public static let minimumMeasured: TimeInterval = 20 * 60
    /// A gap between two readings longer than this, on battery, is sleep or a Mac left alone: it does not count
    /// towards the drain. Readings come at each point of charge, every few minutes while the Mac is in use.
    public static let longestGap: TimeInterval = 30 * 60
    /// Under this level the battery is nearly empty.
    public static let deepLevel = 0.10
    /// From this level the battery is full, for the time it sits there.
    public static let fullLevel = 0.95
}

extension BatteryHistory {
    /// The figures of the window from `start` to `now`.
    public func stats(since start: Date, now: Date) -> BatteryStats {
        let readings = samples(since: start)
        guard let first = readings.first else { return BatteryStats() }
        var stats = BatteryStats()
        var used = 0.0
        var lowest = readings.filter { $0.time >= start }.map(\.level).min()
        for (index, reading) in readings.enumerated() {
            let next = index + 1 < readings.count ? readings[index + 1] : nil
            let from = max(reading.time, start)
            let to = next?.time ?? now
            let span = max(0, to.timeIntervalSince(from))
            switch reading.phase {
            case .discharging:
                stats.onBattery += span
                if let next, span <= BatteryStats.longestGap, reading.time >= start {
                    stats.measuredOnBattery += span
                    used += max(0, reading.level - next.level)
                }
            case .charging, .held:
                if reading.level >= BatteryStats.fullLevel { stats.heldFull += span }
            }
            if let next, reading.level >= BatteryStats.deepLevel, next.level < BatteryStats.deepLevel, next.time >= start {
                stats.deepDischarges += 1
            }
        }
        if lowest == nil, first.time < start { lowest = first.level }
        stats.lowest = lowest
        if stats.measuredOnBattery >= BatteryStats.minimumMeasured {
            stats.drainPerHour = used / (stats.measuredOnBattery / 3600)
        }
        stats.charges = sessions(since: start, now: now).filter { $0.phase == .charging && $0.change >= 0.05 }.count
        stats.onAdapter = summary(since: start, now: now).onAdapter
        stats.span = max(0, now.timeIntervalSince(max(first.time, start)))
        return stats
    }
}

/// Power at this moment, in watts, as the battery's controller measures it about once a minute.
public struct BatteryPower: Equatable, Sendable {
    /// What the Mac uses.
    public var system: Double?
    /// What the adapter gives, while one is connected.
    public var adapter: Double?
    /// Into the battery (positive) or out of it (negative).
    public var battery: Double?

    public init(system: Double? = nil, adapter: Double? = nil, battery: Double? = nil) {
        self.system = system
        self.adapter = adapter
        self.battery = battery
    }

    public var isEmpty: Bool { system == nil && adapter == nil && battery == nil }

    /// From the AppleSmartBattery entry's properties: PowerTelemetryData in milliwatts, Amperage in milliamperes and
    /// Voltage in millivolts. A negative figure comes as its 64-bit pattern.
    public static func from(registry: [String: Any]) -> BatteryPower {
        let telemetry = registry["PowerTelemetryData"] as? [String: Any] ?? [:]
        func milli(_ value: Any?) -> Int64? {
            guard let number = value as? NSNumber else { return nil }
            return Int64(truncatingIfNeeded: number.uint64Value)
        }
        func watts(_ value: Int64?) -> Double? {
            guard let value else { return nil }
            let watts = Double(value) / 1000
            // A Mac laptop uses between a fraction of a watt and about 150 W; anything else is a misread.
            return watts.isFinite && abs(watts) <= 300 ? watts : nil
        }
        var power = BatteryPower()
        if let system = watts(milli(telemetry["SystemLoad"])), system > 0 { power.system = system }
        if (registry["ExternalConnected"] as? Bool) == true, let adapter = watts(milli(telemetry["SystemPowerIn"])), adapter >= 0 {
            power.adapter = adapter
        }
        if let amperage = milli(registry["Amperage"]), let voltage = milli(registry["Voltage"]), voltage > 0 {
            power.battery = watts(amperage * voltage / 1000)
        }
        return power
    }
}

/// An app and the energy macOS counted for it of late, all its processes together.
public struct AppEnergy: Equatable, Sendable, Identifiable {
    /// The app's bundle path.
    public var id: String
    public var name: String
    /// Energy per second, in watts.
    public var watts: Double
    public var processes: [Int32]

    public init(id: String, name: String, watts: Double, processes: [Int32]) {
        self.id = id
        self.name = name
        self.watts = watts
        self.processes = processes
    }

    /// One process's energy counter, in nanojoules, and its executable's path.
    public struct Reading: Equatable, Sendable {
        public var pid: Int32
        public var energy: UInt64
        public var path: String

        public init(pid: Int32, energy: UInt64, path: String) {
            self.pid = pid
            self.energy = energy
            self.path = path
        }
    }

    /// The app a process belongs to: the outermost `.app` in its path, so a helper counts for the app it serves.
    public static func bundle(of path: String) -> String? {
        guard let range = path.range(of: ".app/") ?? (path.hasSuffix(".app") ? path.range(of: ".app", options: .backwards) : nil) else {
            return nil
        }
        return String(path[..<range.upperBound].dropLast(path[range].hasSuffix("/") ? 1 : 0))
    }

    /// Apps by the energy their processes used between two readings `seconds` apart, heaviest first. Processes outside
    /// any app, and those that started in between, are left out.
    public static func heaviest(before: [Int32: UInt64], after: [Reading], seconds: Double) -> [AppEnergy] {
        guard seconds > 0 else { return [] }
        var apps: [String: AppEnergy] = [:]
        for reading in after {
            guard let old = before[reading.pid], reading.energy >= old, let bundle = bundle(of: reading.path) else { continue }
            let watts = Double(reading.energy - old) / 1e9 / seconds
            let name = (bundle as NSString).lastPathComponent.replacingOccurrences(of: ".app", with: "", options: [.anchored, .backwards])
            apps[bundle, default: AppEnergy(id: bundle, name: name, watts: 0, processes: [])].watts += watts
            apps[bundle]?.processes.append(reading.pid)
        }
        return apps.values.sorted { ($0.watts, $1.name) > ($1.watts, $0.name) }
    }
}

/// What the Mac is doing now, for the advice that depends on it. Read while a battery page shows; nothing else reads it.
public struct BatteryContext: Equatable, Sendable {
    public var onBattery: Bool
    /// 0 to 1.
    public var level: Double?
    public var lowPowerMode: Bool
    /// The built-in display's brightness, 0 to 1.
    public var brightness: Double?
    /// The keyboard's backlight, 0 to 1.
    public var keyboardLight: Double?
    /// The apps using the most processor energy, heaviest first; Col itself left out.
    public var apps: [AppEnergy]
    /// Apps keeping the Mac from sleeping on its own.
    public var keepsAwake: [String]
    public var stats: BatteryStats?

    public init(onBattery: Bool = false, level: Double? = nil, lowPowerMode: Bool = false, brightness: Double? = nil,
                keyboardLight: Double? = nil, apps: [AppEnergy] = [], keepsAwake: [String] = [], stats: BatteryStats? = nil) {
        self.onBattery = onBattery
        self.level = level
        self.lowPowerMode = lowPowerMode
        self.brightness = brightness
        self.keyboardLight = keyboardLight
        self.apps = apps
        self.keepsAwake = keepsAwake
        self.stats = stats
    }
}
