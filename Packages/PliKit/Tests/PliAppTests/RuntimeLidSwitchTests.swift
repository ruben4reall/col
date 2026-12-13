import PliCore
import Testing
@testable import PliApp
@testable import PliSystem

/// The whole runtime on a MacBook whose hinge has no angle sensor.
@MainActor @Suite struct RuntimeLidSwitchTests {
    private func harness(capture: Bool = true) -> RuntimeHarness {
        var environment = RuntimeEnvironment.macBook
        environment.screenCaptureAllowed = capture
        return RuntimeHarness(environment: environment, sensorAvailable: false, lidSwitchAvailable: true, rest: nil)
    }

    @Test(arguments: [true, false]) func theDesktopUnfoldsAsTheLidOpens(capture: Bool) {
        let h = harness(capture: capture)
        h.shutLid()
        h.runtime.handle(.willSleep)
        #expect(h.phase == .folded && h.surfaces.visibleSurfaces == [.desktop, .lockScreen])
        h.lockState.locked = true
        h.lidSwitch.isShut = false              // opened during the sleep; only the check at the wake finds out
        h.runtime.handle(.didWake)
        h.run(for: 1.2)
        #expect(h.phase == .awaitingUnlock && h.surfaces.visibleSurfaces == [.desktop])
        h.lockState.locked = false
        h.runtime.handle(.screenUnlocked)
        h.run(for: 1.5)
        #expect(h.phase == .idle && h.surfaces.visibleSurfaces.isEmpty)
        #expect(!h.clock.isRunning)
    }

    @Test func theWatchdogLeavesAFoldThatWaitsForTheLid() {
        let h = harness()
        h.shutLid()
        h.run(for: 3, step: 0.1)
        #expect(h.surfaces.visibleSurfaces.contains(.desktop))
        h.run(for: 5, step: 0.1)                // still awake: the fold is let go
        #expect(h.surfaces.visibleSurfaces.isEmpty && h.phase == .idle)
    }

    @Test func theInterfaceKnowsTheLidIsFollowedWithoutAnAngle() {
        let h = harness()
        #expect(!h.runtime.sensorAvailable && h.runtime.lidSwitchAvailable)
        #expect(h.runtime.director.capabilities.hasLidSwitch)
    }
}
