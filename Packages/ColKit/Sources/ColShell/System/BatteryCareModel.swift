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

    @ObservationIgnored private let file: URL?
    @ObservationIgnored private var limitToken: Int32 = NOTIFY_TOKEN_INVALID
    @ObservationIgnored private var saveTask: Task<Void, Never>?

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
        health = Self.readHealth()
        minutesLeft = Self.readMinutesLeft()
        refreshLimit()
    }

    var advice: [BatteryAdvice] {
        BatteryAdvice.advice(limit: limit, health: health, history: history, now: Date())
    }

    /// The level reached and held under the limit: the Mac runs on its adapter and the battery waits.
    func isHeld(_ state: PowerMonitor.State) -> Bool {
        state.onAdapter && !state.isCharging
    }

    private static func readHealth() -> BatteryHealth {
        var health = BatteryHealth()
        let service = IOServiceGetMatchingService(kIOMainPortDefault, IOServiceMatching("AppleSmartBattery"))
        if service != 0 {
            defer { IOObjectRelease(service) }
            var properties: Unmanaged<CFMutableDictionary>?
            if IORegistryEntryCreateCFProperties(service, &properties, kCFAllocatorDefault, 0) == KERN_SUCCESS,
               let battery = properties?.takeRetainedValue() as? [String: Any] {
                let data = battery["BatteryData"] as? [String: Any] ?? [:]
                func number(_ key: String) -> Int? { ((battery[key] ?? data[key]) as? NSNumber)?.intValue }
                health.cycleCount = number("CycleCount")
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
        return health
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
