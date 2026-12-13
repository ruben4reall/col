import Testing
@testable import PliCore

/// A MacBook whose hinge has no angle sensor: the lid is only ever shut or open.
@Suite struct DirectorLidSwitchTests {
    private func harness(_ settings: PliSettings = .default, capture: Bool = true) -> DirectorHarness {
        let capabilities = Capabilities(hasLidSensor: false, hasLidSwitch: true, screenCaptureAllowed: capture)
        var h = DirectorHarness(settings: settings, capabilities: capabilities)
        h.director = FoldDirector(settings: settings, capabilities: capabilities)   // it never heard of an angle
        return h
    }

    @Test func shutAndAsleepTheDesktopWaitsFolded() {
        var h = harness()
        h.send(.lidShut)
        #expect(h.director.phase == .folded)
        #expect(h.renders(.desktop).last == 1 && h.renders(.lockScreen).last == 1)
        h.sleep(for: 3600)
        #expect(h.director.phase == .folded && h.director.isWaitingForWake)
        #expect(h.director.isDesktopVisible && h.director.isLockSurfaceVisible)
    }

    @Test func openingUnfoldsTheLockScreenThenTheDesktop() {
        var h = harness()
        h.send(.lidShut)
        h.sleep(for: 3600)
        h.send(.lidOpened(locked: true))        // during the wake, before it is announced
        #expect(h.director.phase == .folded)
        h.send(.didWake(locked: true))
        guard case .lockUnfolding(.some) = h.director.phase else {
            Issue.record("the lock screen does not unfold: \(h.director.phase)")
            return
        }
        let wake = h.now
        h.run(for: 1)
        let lock = h.renders(.lockScreen, since: wake)
        #expect((lock.first ?? 0) > 0.9 && lock.last == 0)
        #expect(zip(lock, lock.dropFirst()).allSatisfy { $0 >= $1 })
        #expect(h.director.phase == .awaitingUnlock && !h.director.isLockSurfaceVisible)
        h.send(.screenUnlocked)
        h.run(for: 1.3)
        #expect(h.renders(.desktop).last == 0)
        #expect(h.director.phase == .idle && !h.director.isDesktopVisible)
        #expect(!h.fadedOut)
        h.expectCapturesReleased()
    }

    @Test(arguments: [true, false]) func openingWithoutAPasswordUnfoldsTheDesktop(capture: Bool) {
        var h = harness(capture: capture)
        h.send(.lidShut)
        h.sleep(for: 60)
        h.send(.didWake(locked: false))         // the wake comes first, and the lid after it
        #expect(h.director.phase == .folded)
        h.send(.lidOpened(locked: false))
        h.run(for: 1.3)
        #expect(h.renders(.desktop).last == 0)
        #expect(h.director.phase == .idle && !h.director.isDesktopVisible)
        #expect(!h.fadedOut)
        h.expectCapturesReleased()
    }

    /// The display may light up a while after the wake: the unfold starts with the first frame it shows.
    @Test func nothingUnfoldsInTheDark() {
        var h = harness(capture: false)
        h.send(.lidShut)
        h.sleep(for: 60)
        h.send(.lidOpened(locked: true))
        h.send(.didWake(locked: true))
        #expect(h.director.awaitsFirstFrame)
        h.now += 1.5
        h.send(.tick)
        #expect(!h.director.awaitsFirstFrame)
        #expect(h.renders(.lockScreen).last == 1)
        h.run(for: 0.1)
        #expect((h.renders(.lockScreen).last ?? 0) > 0.3)
    }

    @Test func aMacThatStaysAwakeLetsTheFoldGoAndFoldsAgainToUnfold() {
        var h = harness(capture: false)
        h.send(.lidShut)
        h.run(for: FoldDirector.sequenceCap + 1, step: 0.1)
        #expect(h.director.phase == .idle && !h.director.isDesktopVisible && !h.director.isLockSurfaceVisible)
        h.send(.lidOpened(locked: false))
        let opened = h.now
        h.run(for: 1.3)
        #expect((h.renders(.desktop, since: opened).first ?? 0) > 0.9 && h.renders(.desktop).last == 0)
        #expect(h.director.phase == .idle)
    }

    @Test func aMacThatFallsAsleepLongAfterTheLidWasShutStillWakesFolded() {
        var h = harness(capture: false)
        h.send(.lidShut)
        h.run(for: FoldDirector.sequenceCap + 1, step: 0.1)
        #expect(h.director.phase == .idle)
        h.sleep(for: 600)
        #expect(h.director.phase == .folded)
        h.send(.lidOpened(locked: true))
        h.send(.didWake(locked: true))
        h.run(for: 1)
        #expect(h.renders(.lockScreen).last == 0)
    }

    @Test func wakingWithTheLidStillShutWaits() {
        var h = harness()
        h.send(.lidShut)
        h.sleep(for: 600)
        h.send(.didWake(locked: true))
        h.run(for: 1, step: 0.1)
        #expect(h.director.phase == .folded)
        h.send(.lidOpened(locked: true))
        h.run(for: 1)
        #expect(h.renders(.lockScreen).last == 0 && h.director.phase == .awaitingUnlock)
    }

    /// A closed MacBook on an external display has no screen left to fold.
    @Test func withAnExternalDisplayNothingStaysOnScreen() {
        var h = harness(capture: false)
        h.send(.lidShut)
        h.send(.capabilitiesChanged(Capabilities(hasLidSensor: false, hasLidSwitch: true, builtInDisplayAvailable: false, screenCaptureAllowed: false)))
        #expect(h.director.phase == .idle && !h.director.isDesktopVisible)
        h.run(for: 2)
        h.send(.lidOpened(locked: false))
        #expect(h.director.phase == .idle)
    }

    @Test func anOrdinarySleepPlaysNothing() {
        var h = harness()
        h.sleep(for: 600)
        h.send(.didWake(locked: true))
        h.run(for: 1)
        #expect(h.director.phase == .idle && h.everShown.isEmpty)
    }

    @Test func offOrWithASensorTheLidSwitchIsIgnored() {
        var settings = PliSettings.default
        settings.triggers.lidClose = false
        var off = harness(settings)
        off.send(.lidShut)
        off.send(.lidOpened(locked: false))
        #expect(off.everShown.isEmpty)

        var sensor = DirectorHarness(capabilities: Capabilities(hasLidSensor: true, hasLidSwitch: true))
        sensor.send(.lidShut)
        sensor.send(.lidOpened(locked: false))
        #expect(sensor.director.phase == .idle && sensor.everShown.isEmpty)
    }

    /// The demo running as the lid is shut: it waits folded like the rest, and unfolds.
    @Test func shuttingTheLidDuringTheDemoStillUnfolds() {
        var h = harness(capture: false)
        h.send(.demoRequested)
        h.run(for: 0.2)
        h.send(.willSleep)
        h.send(.lidShut)                        // macOS says it late
        h.now += 60
        h.send(.lidOpened(locked: false))
        h.send(.didWake(locked: false))
        h.run(for: 1.3)
        #expect(h.renders(.desktop).last == 0 && h.director.phase == .idle)
        #expect(!h.fadedOut)
    }
}
