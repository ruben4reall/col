import Foundation
import Testing
@testable import ColCore

struct BatteryCareTests {
    private let start = Date(timeIntervalSince1970: 1_800_000_000)

    private func at(_ minutes: Double, _ percent: Int, charging: Bool = false, plugged: Bool = false) -> BatterySample {
        BatterySample(time: start.addingTimeInterval(minutes * 60), level: Double(percent) / 100, charging: charging, onAdapter: plugged)
    }

    @Test func readingsThatSayNothingNewAreDropped() {
        var history = BatteryHistory()
        let added = [
            history.record(at(0, 50)),
            history.record(at(1, 50)),
            history.record(at(2, 50, charging: true, plugged: true)),
            history.record(at(3, 51, charging: true, plugged: true)),
        ]
        #expect(added == [true, false, true, true])
        #expect(history.samples.count == 3)
    }

    @Test func oldReadingsFallOffButTheLineStillStartsAtTheEdge() {
        var history = BatteryHistory()
        history.record(at(0, 90))
        history.record(at(60, 80))
        history.record(at(60 * 24 * 8, 70))
        // The 80 % reading stays: it is the level at the window's left edge.
        #expect(history.samples.map(\.level) == [0.8, 0.7])
    }

    @Test func aClockSetBackReplacesWhatCameAfter() {
        var history = BatteryHistory()
        history.record(at(0, 90))
        history.record(at(10, 85))
        history.record(at(5, 88))
        #expect(history.samples.map(\.level) == [0.9, 0.88])
    }

    @Test func sessionsFollowThePhases() {
        var history = BatteryHistory()
        history.record(at(0, 60))
        history.record(at(30, 50))
        history.record(at(60, 40))
        history.record(at(61, 40, charging: true, plugged: true))
        history.record(at(90, 70, charging: true, plugged: true))
        history.record(at(120, 80, plugged: true))
        let sessions = history.sessions(since: start, now: start.addingTimeInterval(180 * 60))
        #expect(sessions.map(\.phase) == [.discharging, .charging, .held])
        #expect(sessions[0].startLevel == 0.6 && sessions[0].endLevel == 0.4)
        #expect(sessions[1].startLevel == 0.4 && sessions[1].endLevel == 0.8)
        #expect(sessions[2].end == start.addingTimeInterval(180 * 60))
    }

    @Test func blipsFoldIntoTheirNeighbours() {
        var history = BatteryHistory()
        history.record(at(0, 60))
        history.record(at(30, 55, plugged: true))
        history.record(at(30.5, 55))
        history.record(at(60, 50))
        let sessions = history.sessions(since: start, now: start.addingTimeInterval(90 * 60))
        #expect(sessions.map(\.phase) == [.discharging])
    }

    @Test func summaryAddsUpUseAndCharge() {
        var history = BatteryHistory()
        history.record(at(0, 80))
        history.record(at(60, 50))
        history.record(at(60, 50, charging: true, plugged: true))
        history.record(at(120, 90, charging: true, plugged: true))
        let summary = history.summary(since: start, now: start.addingTimeInterval(180 * 60))
        #expect(abs(summary.used - 0.3) < 0.0001)
        #expect(abs(summary.charged - 0.4) < 0.0001)
        #expect(abs(summary.onAdapter - 2.0 / 3.0) < 0.01)
    }

    @Test func historyRoundTripsCompactly() throws {
        var history = BatteryHistory()
        history.record(at(0, 42, charging: true, plugged: true))
        history.record(at(5, 43, charging: true, plugged: true))
        let data = try JSONEncoder().encode(history)
        #expect(String(decoding: data, as: UTF8.self).contains("\"l\":42"))
        #expect(try JSONDecoder().decode(BatteryHistory.self, from: data) == history)
    }

    @Test func capacityNeverGoesAboveFull() {
        #expect(BatteryHealth.capacity(nominal: 6330, design: 6249) == 1)
        #expect(BatteryHealth.capacity(nominal: 5000, design: 6250) == 0.8)
        #expect(BatteryHealth.capacity(nominal: nil, design: 6250) == nil)
    }

    @Test func aMacThatLivesOnItsAdapterIsToldToSetALimit() {
        var history = BatteryHistory()
        history.record(at(-60 * 24 * 3, 100, plugged: true))
        let now = start
        #expect(BatteryAdvice.advice(limit: 100, health: BatteryHealth(adapterWatts: 70), history: history, now: now) == [.setLimit])
        #expect(BatteryAdvice.advice(limit: 80, health: BatteryHealth(adapterWatts: 70), history: history, now: now).isEmpty)
        // No limit on this Mac (before macOS 26.4): nothing to suggest.
        #expect(BatteryAdvice.advice(limit: nil, health: BatteryHealth(adapterWatts: 70), history: history, now: now).isEmpty)
    }

    @Test func heatAndWeakAdaptersAreSaid() {
        let advice = BatteryAdvice.advice(limit: 80, health: BatteryHealth(temperature: 42, adapterWatts: 22), history: BatteryHistory(), now: start)
        #expect(advice == [.hot(celsius: 42), .weakCharger(watts: 22)])
    }

    @Test func fallingWhilePluggedInMeansTheAdapterCannotKeepUp() {
        var history = BatteryHistory()
        history.record(at(0, 70, plugged: true))
        history.record(at(30, 68, plugged: true))
        history.record(at(50, 66, plugged: true))
        let advice = BatteryAdvice.advice(limit: 80, health: BatteryHealth(adapterWatts: 60), history: history, now: start.addingTimeInterval(55 * 60))
        #expect(advice == [.weakCharger(watts: 60)])
    }

    @Test func theWeekInFigures() {
        var history = BatteryHistory()
        // Two hours of work on battery from 100 % to 60 %, a night asleep, then a charge back to 90 %.
        history.record(at(0, 100))
        for step in 1...40 { history.record(at(Double(step) * 3, 100 - step)) }
        history.record(at(600, 59))
        history.record(at(601, 59, charging: true, plugged: true))
        history.record(at(661, 90, charging: true, plugged: true))
        history.record(at(662, 96, plugged: true))
        let stats = history.stats(since: start.addingTimeInterval(-3600), now: start.addingTimeInterval(662 * 60 + 2 * 3600))
        // 40 points in 2 hours of use; the 8 hours asleep count as time on battery, not as use.
        #expect(stats.drainPerHour.map { ($0 * 100).rounded() } == 20)
        #expect(stats.fullChargeLasts.map { ($0 / 3600).rounded() } == 5)
        #expect(abs(stats.onBattery - 601 * 60) < 1)
        #expect(stats.charges == 1)
        #expect(stats.lowest == 0.59)
        #expect(stats.deepDischarges == 0)
        #expect(abs(stats.heldFull - 2 * 3600) < 1)
    }

    @Test func aWeekOnTheAdapterSaysNoDrain() {
        var history = BatteryHistory()
        history.record(at(0, 80, plugged: true))
        let stats = history.stats(since: start, now: start.addingTimeInterval(24 * 3600))
        #expect(stats.drainPerHour == nil)
        #expect(stats.fullChargeLasts == nil)
        #expect(stats.onAdapter == 1)
    }

    @Test func nearlyEmptyTwiceInAWeekIsSaid() {
        var history = BatteryHistory()
        history.record(at(0, 12))
        history.record(at(10, 8))
        history.record(at(20, 8, charging: true, plugged: true))
        history.record(at(200, 15))
        history.record(at(210, 9))
        let now = start.addingTimeInterval(220 * 60)
        #expect(history.stats(since: start.addingTimeInterval(-60), now: now).deepDischarges == 2)
        #expect(BatteryAdvice.advice(limit: 80, health: BatteryHealth(adapterWatts: 70), history: history, now: now) == [.deepDischarges(2)])
    }

    @Test func powerIsReadFromTheBatterysOwnFigures() {
        let registry: [String: Any] = [
            "ExternalConnected": true,
            "Amperage": NSNumber(value: UInt64(bitPattern: -1551)),
            "Voltage": NSNumber(value: 11901),
            "PowerTelemetryData": ["SystemLoad": NSNumber(value: 38544), "SystemPowerIn": NSNumber(value: 20404)],
        ]
        let power = BatteryPower.from(registry: registry)
        #expect(power.system == 38.544)
        #expect(power.adapter == 20.404)
        #expect(power.battery.map { ($0 * 10).rounded() / 10 } == -18.5)
        // Unplugged: what goes in is not shown.
        var unplugged = registry
        unplugged["ExternalConnected"] = false
        #expect(BatteryPower.from(registry: unplugged).adapter == nil)
        #expect(BatteryPower.from(registry: [:]).isEmpty)
    }

    @Test func appsAddUpTheirHelpers() {
        #expect(AppEnergy.bundle(of: "/Applications/Safari.app/Contents/MacOS/Safari") == "/Applications/Safari.app")
        #expect(AppEnergy.bundle(of: "/Applications/Claude.app/Contents/Frameworks/Claude Helper (Renderer).app/Contents/MacOS/Claude Helper (Renderer)")
                == "/Applications/Claude.app")
        #expect(AppEnergy.bundle(of: "/usr/libexec/powerd") == nil)
        let before: [Int32: UInt64] = [1: 1_000_000_000, 2: 0, 3: 5_000_000_000, 4: 0]
        let after = [
            AppEnergy.Reading(pid: 1, energy: 5_000_000_000, path: "/Applications/Claude.app/Contents/MacOS/Claude"),
            AppEnergy.Reading(pid: 2, energy: 2_000_000_000, path: "/Applications/Claude.app/Contents/Frameworks/Helper.app/Contents/MacOS/Helper"),
            AppEnergy.Reading(pid: 3, energy: 7_000_000_000, path: "/Applications/Safari.app/Contents/MacOS/Safari"),
            AppEnergy.Reading(pid: 4, energy: 9_000_000_000, path: "/usr/libexec/powerd"),
            AppEnergy.Reading(pid: 5, energy: 9_000_000_000, path: "/Applications/Notes.app/Contents/MacOS/Notes"),
        ]
        let apps = AppEnergy.heaviest(before: before, after: after, seconds: 2)
        #expect(apps.map(\.name) == ["Claude", "Safari"])
        #expect(apps.first?.watts == 3)
        #expect(apps.first?.processes.sorted() == [1, 2])
    }

    @Test func onBatteryTheEngineSaysWhatToDoNow() {
        let heavy = AppEnergy(id: "/Applications/Game.app", name: "Game", watts: 4, processes: [9])
        let light = AppEnergy(id: "/Applications/Notes.app", name: "Notes", watts: 0.2, processes: [8])
        let context = BatteryContext(onBattery: true, level: 0.25, lowPowerMode: false, brightness: 0.9, keyboardLight: 0.4,
                                     apps: [heavy, light], keepsAwake: ["Claude"])
        let advice = BatteryAdvice.advice(limit: 80, health: BatteryHealth(capacity: 0.75), history: BatteryHistory(), now: start, context: context)
        #expect(advice == [.lowPowerMode, .heavyApp(heavy), .brightScreen(0.9), .keyboardLight, .keepsAwake(["Claude"]), .worn(capacity: 0.75)])
        #expect(advice.first(where: \.showsInIsland) == .lowPowerMode)

        // Plugged in, the same Mac is told nothing about what it does now.
        var plugged = context
        plugged.onBattery = false
        #expect(BatteryAdvice.advice(limit: 80, health: BatteryHealth(), history: BatteryHistory(), now: start, context: plugged).isEmpty)

        // Busy apps that share the work, or a light one alone, are not named.
        var shared = context
        shared.apps = [AppEnergy(id: "/a.app", name: "A", watts: 1.2, processes: []), AppEnergy(id: "/b.app", name: "B", watts: 1.1, processes: []),
                       AppEnergy(id: "/c.app", name: "C", watts: 1, processes: [])]
        #expect(!BatteryAdvice.advice(limit: 80, health: BatteryHealth(), history: BatteryHistory(), now: start, context: shared)
            .contains { if case .heavyApp = $0 { true } else { false } })
    }

    @Test func theBatteryPageComesRightAfterHomeOnce() {
        let deck = PageDeck.standard.addingBatteryPage()
        #expect(deck.pages.map(\.id).prefix(2) == ["home", "battery"])
        #expect(deck.addingBatteryPage() == deck)
        #expect(deck.validated() == deck)
    }
}
