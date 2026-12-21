import AppKit
import ColCore
import Foundation
import IOKit
import IOKit.ps
import notify
import Observation

/// The battery page's model: the last week of the battery kept on disk, the charge limit macOS applies, the battery's
/// health, and the advice that follows. Readings arrive from PowerMonitor when the level or the power source changes;
/// the limit is read again when macOS says it changed; health is read when the page shows. Nothing runs on a timer.
@MainActor
@Observable
final class BatteryCareModel {
    /// The one the island and the settings share.
    static let shared = BatteryCareModel()

    /// The last week, oldest first.
    private(set) var history = BatteryHistory()
    /// The limit in force (100: none). Nil where macOS has no charge limit (before macOS 26.4, Intel).
    private(set) var limit: Int?
    /// The limits macOS offers here.
    private(set) var choices: [Int] = []
    /// Optimized Battery Charging, nil when unknown.
    private(set) var optimizedCharging: Bool?
    private(set) var health = BatteryHealth()
    /// Minutes to full while charging, to empty on battery; nil while macOS is still estimating.
    private(set) var minutesLeft: Int?
    /// True once a "charge to 100 % now" was asked, until the Mac is unplugged.
    private(set) var chargingToFull = false
    /// This Mac has a battery at all.
    private(set) var hasBattery = false
    /// Power now: what the Mac uses, what the adapter gives, what goes into or out of the battery.
    private(set) var power = BatteryPower()
    /// The apps using the most processor energy, Col among them, while a battery page shows.
    private(set) var apps: [AppEnergy] = []
    /// What the Mac does now, for the advice, while a battery page shows; nil otherwise.
    private(set) var context: BatteryContext?

    @ObservationIgnored private let file: URL?
    @ObservationIgnored private var limitToken: Int32 = NOTIFY_TOKEN_INVALID
    @ObservationIgnored private var saveTask: Task<Void, Never>?
    @ObservationIgnored private var watchers = 0
    @ObservationIgnored private var watchTask: Task<Void, Never>?

    init(file: URL? = BatteryCareModel.defaultFile) {
        self.file = file
        if let file, let data = try? Data(contentsOf: file), let saved = try? JSONDecoder().decode(BatteryHistory.self, from: data) {
            history = saved
        }
    }

    nonisolated static var defaultFile: URL? {
        FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first?
            .appendingPathComponent("Col", isDirectory: true)
            .appendingPathComponent("battery-history.json")
    }

    /// Starts listening for limit changes made elsewhere (System Settings, Shortcuts), and records the first reading.
    func start(with state: PowerMonitor.State?) {
        refreshLimit()
        if let state {
            record(state)
            // A Mac with a battery gets the battery's page once, right after Home.
            if !Preferences.batteryPageOffered {
                Preferences.batteryPageOffered = true
                Preferences.pageDeck = Preferences.pageDeck.addingBatteryPage()
            }
        }
        guard limitToken == NOTIFY_TOKEN_INVALID, ChargeLimit.isAvailable else { return }
        notify_register_dispatch(ChargeLimit.changeNotification, &limitToken, .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.refreshLimit() }
        }
    }

    /// A new reading from IOKit.
    func record(_ state: PowerMonitor.State) {
        hasBattery = true
        if !state.onAdapter { chargingToFull = false }
        // Plugged in or out, charging or not: the time macOS gives changes meaning with it.
        minutesLeft = Self.readMinutesLeft()
        let sample = BatterySample(time: Date(), level: state.level, charging: state.isCharging, onAdapter: state.onAdapter)
        guard history.record(sample) else { return }
        scheduleSave()
    }

    // MARK: Charge limit

    func refreshLimit() {
        choices = ChargeLimit.choices
        limit = ChargeLimit.current
        optimizedCharging = ChargeLimit.optimizedCharging
    }

    /// One of `choices`, or 100 for none.
    func setLimit(_ percent: Int) {
        guard ChargeLimit.set(percent) else { return }
        chargingToFull = false
        refreshLimit()
    }

    func chargeToFullOnce() {
        guard ChargeLimit.chargeToFullOnce() else { return }
        chargingToFull = true
        refreshLimit()
    }

    var limitIsOn: Bool { (limit ?? 100) < 100 }

    // MARK: Health and advice

    /// Reads the battery's health, the adapter and the time left: when the page or the settings show.
    func refreshDetails() {
        let read = Self.readBattery()
        health = read.health
        power = read.power
        minutesLeft = Self.readMinutesLeft()
        refreshLimit()
    }

    var advice: [BatteryAdvice] {
        BatteryAdvice.advice(limit: limit, health: health, history: history, now: Date(), context: context)
    }

    /// The last week in figures.
    var week: BatteryStats {
        let now = Date()
        return history.stats(since: now.addingTimeInterval(-BatteryHistory.keep), now: now)
    }

    // MARK: Watching, while a page shows

    /// A battery page shows: power, apps and the screen are read every few seconds until the last one goes.
    func watch() {
        watchers += 1
        guard watchers == 1, watchTask == nil else { return }
        watchTask = Task { [weak self] in
            var before: (energy: [Int32: UInt64], time: ContinuousClock.Instant)?
            while !Task.isCancelled {
                let readings = await Task.detached(priority: .utility) { EnergyReader.read() }.value
                let time = ContinuousClock.now
                guard let self, !Task.isCancelled else { return }
                if let before {
                    let elapsed = time - before.time
                    let seconds = Double(elapsed.components.seconds) + Double(elapsed.components.attoseconds) / 1e18
                    // An app at rest says nothing: under a twentieth of a watt it is left out.
                    self.apps = Array(AppEnergy.heaviest(before: before.energy, after: readings, seconds: seconds).filter { $0.watts >= 0.05 }.prefix(8))
                }
                before = (Dictionary(readings.map { ($0.pid, $0.energy) }, uniquingKeysWith: { $1 }), time)
                self.readNow()
                // The first figures come quickly, then every few seconds.
                try? await Task.sleep(for: self.apps.isEmpty ? .seconds(2) : .seconds(5))
            }
        }
    }

    func unwatch() {
        watchers = max(0, watchers - 1)
        guard watchers == 0 else { return }
        watchTask?.cancel()
        watchTask = nil
        apps = []
        context = nil
    }

    /// The figures that change while a page shows.
    private func readNow() {
        let read = Self.readBattery()
        health = read.health
        if read.power != power { power = read.power }
        minutesLeft = Self.readMinutesLeft()
        let last = history.samples.last
        let own = Bundle.main.bundleURL.path
        context = BatteryContext(
            onBattery: last.map { !$0.onAdapter } ?? false,
            level: last?.level,
            lowPowerMode: ProcessInfo.processInfo.isLowPowerModeEnabled,
            brightness: Brightness.level,
            keyboardLight: KeyboardBacklight.level,
            apps: apps.filter { $0.id != own },
            keepsAwake: EnergyReader.keepingAwake(),
            stats: week
        )
    }

    // MARK: Doing what the advice says

    /// Whether the advice comes with something Col can do now.
    func canAct(on advice: BatteryAdvice) -> Bool {
        switch advice {
        case .setLimit: choices.contains(80)
        case .lowPowerMode, .worn: true
        case .heavyApp(let app): !Self.running(app).isEmpty
        case .brightScreen: Brightness.level != nil
        case .keyboardLight: KeyboardBacklight.isAvailable
        case .hot, .weakCharger, .keepsAwake, .deepDischarges: false
        }
    }

    func act(on advice: BatteryAdvice) {
        switch advice {
        case .setLimit: setLimit(80)
        case .lowPowerMode, .worn: Self.openBatterySettings()
        case .heavyApp(let app):
            // As the app's own Quit: it may ask to save first.
            for running in Self.running(app) { running.terminate() }
        case .brightScreen: Brightness.set(BatteryAdvice.dimmedLevel)
        case .keyboardLight: KeyboardBacklight.set(0)
        case .hot, .weakCharger, .keepsAwake, .deepDischarges: return
        }
        if watchers > 0 { readNow() }
    }

    private static func running(_ app: AppEnergy) -> [NSRunningApplication] {
        NSWorkspace.shared.runningApplications.filter { $0.bundleURL?.path == app.id && $0.processIdentifier != getpid() }
    }

    static func openBatterySettings() {
        if let url = URL(string: "x-apple.systempreferences:com.apple.Battery-Settings.extension") { NSWorkspace.shared.open(url) }
    }

    /// The level reached and held under the limit: the Mac runs on its adapter and the battery waits.
    func isHeld(_ state: PowerMonitor.State) -> Bool {
        state.onAdapter && !state.isCharging
    }

    private static func readBattery() -> (health: BatteryHealth, power: BatteryPower) {
        var health = BatteryHealth()
        var power = BatteryPower()
        let service = IOServiceGetMatchingService(kIOMainPortDefault, IOServiceMatching("AppleSmartBattery"))
        if service != 0 {
            defer { IOObjectRelease(service) }
            var properties: Unmanaged<CFMutableDictionary>?
            if IORegistryEntryCreateCFProperties(service, &properties, kCFAllocatorDefault, 0) == KERN_SUCCESS,
               let battery = properties?.takeRetainedValue() as? [String: Any] {
                let data = battery["BatteryData"] as? [String: Any] ?? [:]
                func number(_ key: String) -> Int? { ((battery[key] ?? data[key]) as? NSNumber)?.intValue }
                health.cycleCount = number("CycleCount")
                health.designCycles = number("DesignCycleCount9C").flatMap { $0 > 0 ? $0 : nil }
                power = BatteryPower.from(registry: battery)
                health.capacity = BatteryHealth.capacity(nominal: number("NominalChargeCapacity"), design: number("DesignCapacity"))
                // Hundredths of a degree; Apple silicon keeps it in BatteryData or as VirtualTemperature.
                if let raw = number("Temperature") ?? number("VirtualTemperature"), raw > 0 {
                    health.temperature = Double(raw) / 100
                }
            }
        }
        // Recent systems keep it out of the registry: the SMC's battery sensors still tell it.
        if health.temperature == nil { health.temperature = BatteryTemperature.read() }
        if let adapter = IOPSCopyExternalPowerAdapterDetails()?.takeRetainedValue() as? [String: Any],
           let watts = (adapter[kIOPSPowerAdapterWattsKey] as? NSNumber)?.intValue, watts > 0 {
            health.adapterWatts = watts
        }
        return (health, power)
    }

    private static func readMinutesLeft() -> Int? {
        guard let info = IOPSCopyPowerSourcesInfo()?.takeRetainedValue(),
              let list = IOPSCopyPowerSourcesList(info)?.takeRetainedValue() as? [CFTypeRef]
        else { return nil }
        for source in list {
            guard let description = IOPSGetPowerSourceDescription(info, source)?.takeUnretainedValue() as? [String: Any],
                  description[kIOPSTypeKey] as? String == kIOPSInternalBatteryType
            else { continue }
            let charging = description[kIOPSIsChargingKey] as? Bool ?? false
            let key = charging ? kIOPSTimeToFullChargeKey : kIOPSTimeToEmptyKey
            guard let minutes = (description[key] as? NSNumber)?.intValue, minutes > 0 else { return nil }
            return minutes
        }
        return nil
    }

    // MARK: Saving

    /// Writes the history a few seconds after the last reading, off the main thread.
    private func scheduleSave() {
        guard let file else { return }
        saveTask?.cancel()
        let history = history
        saveTask = Task.detached(priority: .utility) {
            try? await Task.sleep(for: .seconds(5))
            guard !Task.isCancelled, let data = try? JSONEncoder().encode(history) else { return }
            try? FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
            try? data.write(to: file, options: .atomic)
        }
    }
}
