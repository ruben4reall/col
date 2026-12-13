import Testing
@testable import PliSystem

@Suite struct LidPaceTests {
    private func delay(sinceMove: Double = 60, sinceInput: Double = 5, angle: Double? = 110, displayAsleep: Bool = false,
                       lowPower: Bool = false) -> Double {
        LidPace.delay(sinceMove: sinceMove, sinceInput: sinceInput, angle: angle, displayAsleep: displayAsleep, lowPower: lowPower)
    }

    @Test func readsOftenWhenTheLidMayClose() {
        #expect(delay() == LidPace.ready)
        #expect(delay(angle: nil) == LidPace.ready)
    }

    @Test func aLidThatMovesComesFirst() {
        #expect(delay(sinceMove: 0.1, sinceInput: 0, displayAsleep: true, lowPower: true) == LidPace.moving)
        #expect(delay(sinceMove: LidPace.movingLasts) == LidPace.ready)
    }

    @Test func handsOnTheMacAreNotClosingIt() {
        #expect(delay(sinceInput: 0.1) == LidPace.busy)
        // The wait while typing is no longer than the hands take to leave: the next reading already knows.
        #expect(LidPace.busy <= LidPace.handsLeave)
    }

    /// A moving lid is read on time; the rest may wait for company, never longer than half as much again.
    @Test func macOSMayGroupTheReadingsAtRest() {
        #expect(LidPace.leeway(LidPace.moving) == 0)
        #expect(LidPace.leeway(LidPace.ready) == LidPace.ready / 2)
        #expect(LidPace.leeway(LidPace.dark) == LidPace.dark / 2)
    }

    @Test func readsSeldomWhenNobodyIsThere() {
        #expect(delay(sinceInput: 600) == LidPace.calm)
        #expect(delay(lowPower: true) == LidPace.calm)
        #expect(delay(displayAsleep: true) == LidPace.dark)
        #expect(delay(angle: 0) == LidPace.dark)
    }
}
