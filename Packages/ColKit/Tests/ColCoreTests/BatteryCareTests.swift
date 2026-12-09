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

    @Test func theBatteryPageComesRightAfterHomeOnce() {
        let deck = PageDeck.standard.addingBatteryPage()
        #expect(deck.pages.map(\.id).prefix(2) == ["home", "battery"])
        #expect(deck.addingBatteryPage() == deck)
        #expect(deck.validated() == deck)
    }
}
