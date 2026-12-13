import CoreGraphics
import Testing
@testable import ColCore

struct NotchMetricsTests {
    @Test func readsTheHardwareNotch() {
        // 14-inch MacBook Pro at its default scaled resolution.
        let notch = NotchMetrics.resolve(
            screenWidth: 1512, safeAreaTop: 32, leftAreaWidth: 662, rightAreaWidth: 662, menuBarHeight: 37
        )
        #expect(notch == NotchMetrics(width: 188, height: 32, centerX: 756, isHardware: true))
    }

    @Test func followsAnOffCentreNotch() {
        let notch = NotchMetrics.resolve(
            screenWidth: 1000, safeAreaTop: 30, leftAreaWidth: 400, rightAreaWidth: 400, menuBarHeight: 30
        )
        #expect(notch.centerX == 500)
        let shifted = NotchMetrics.resolve(
            screenWidth: 1000, safeAreaTop: 30, leftAreaWidth: 300, rightAreaWidth: 500, menuBarHeight: 30
        )
        #expect(shifted.centerX == 400)
    }

    @Test func drawsItsOwnNotchWithoutHardware() {
        let notch = NotchMetrics.resolve(
            screenWidth: 2560, safeAreaTop: 0, leftAreaWidth: nil, rightAreaWidth: nil, menuBarHeight: 25
        )
        #expect(notch == NotchMetrics(width: 180, height: 25, centerX: 1280, isHardware: false))
    }

    @Test func survivesAHiddenMenuBar() {
        let notch = NotchMetrics.resolve(
            screenWidth: 1920, safeAreaTop: 0, leftAreaWidth: nil, rightAreaWidth: nil, menuBarHeight: 0
        )
        #expect(notch.height == 24)
    }

    @Test func ignoresInconsistentAreas() {
        let notch = NotchMetrics.resolve(
            screenWidth: 1000, safeAreaTop: 32, leftAreaWidth: 600, rightAreaWidth: 600, menuBarHeight: 32
        )
        #expect(notch.isHardware == false)
    }
}

/// A camera in a hole of the screen, as on the MacBook Pro with a touch display.
struct HoleMetricsTests {
    /// What such a Mac reports: 59 points free around the camera, a safe area of 40, a menu bar of 45.
    static let metrics = NotchMetrics.resolve(
        screenWidth: 1512, safeAreaTop: 40, leftAreaWidth: 726.5, rightAreaWidth: 726.5, menuBarHeight: 45
    )

    @Test func tellsAHoleFromANotch() {
        #expect(Self.metrics.hole == NotchMetrics.Hole(width: 59, inset: 5))
        #expect(Self.metrics.isHardware)
        #expect(Self.metrics.centerX == 756)
        #expect(Self.metrics.height == 45)
    }

    @Test(arguments: [0.55, 0.75, 1, 1.3]) func whateverTheSizeOfText(scale: CGFloat) {
        func resolve(gap: CGFloat, safe: CGFloat, bar: CGFloat) -> NotchMetrics {
            let side = (1512 - gap * scale) / 2
            return .resolve(screenWidth: 1512, safeAreaTop: safe * scale, leftAreaWidth: side, rightAreaWidth: side, menuBarHeight: bar * scale)
        }
        #expect(resolve(gap: 59, safe: 40, bar: 45).hole != nil)
        #expect(resolve(gap: 188, safe: 32, bar: 37).hole == nil)
    }

    @Test func aHiddenMenuBarKeepsTheIslandInPlace() {
        let notch = NotchMetrics.resolve(screenWidth: 1512, safeAreaTop: 40, leftAreaWidth: 726.5, rightAreaWidth: 726.5, menuBarHeight: 0)
        #expect(notch.hole?.inset == 5)
        #expect(notch.height == 45)
    }

    @Test func theExampleIsAHoleAtTheScaleOfTheMenuBar() {
        #expect(NotchMetrics.exampleHole(menuBarHeight: 45, screenWidth: 1512) == Self.metrics)
        let small = NotchMetrics.exampleHole(menuBarHeight: 24, screenWidth: 1280)
        #expect(small.hole != nil)
        #expect(abs(small.height - 24) < 1)
    }
}
