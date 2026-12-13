import CoreGraphics
import Foundation

/// How soon to read the hinge again while no fold is under way. A reading is a round trip to the sensor, the one thing
/// Pli pays for at rest: it reads often when the lid may be about to close, and seldom when it cannot be.
public enum LidPace {
    /// The lid has just moved: the fold may start within a moment.
    public static let moving = 1.0 / 30
    public static let ready = 0.1
    /// Nobody has touched the Mac for a while, or it saves its battery.
    public static let calm = 0.2
    /// Someone types or moves the pointer: those hands are not closing the lid.
    public static let busy = 0.4
    /// The screen is off, or the lid shut: nothing would show.
    public static let dark = 0.5

    public static let movingLasts = 0.6
    public static let handsLeave = 0.4
    public static let calmAfter = 120.0
    public static let shutBelow = 10.0

    public static func delay(sinceMove: Double, sinceInput: Double, angle: Double?, displayAsleep: Bool, lowPower: Bool) -> Double {
        if sinceMove < movingLasts { return moving }
        if displayAsleep || (angle ?? 180) < shutBelow { return dark }
        if sinceInput < handsLeave { return busy }
        return lowPower || sinceInput > calmAfter ? calm : ready
    }

    /// Asked before every wait: together these take a few microseconds, a fiftieth of a reading.
    static func now(sinceMove: Double, angle: Double?) -> Double {
        let anyInput = CGEventType(rawValue: ~0) ?? .mouseMoved
        return delay(sinceMove: sinceMove,
                     sinceInput: CGEventSource.secondsSinceLastEventType(.hidSystemState, eventType: anyInput),
                     angle: angle, displayAsleep: CGDisplayIsAsleep(CGMainDisplayID()) != 0,
                     lowPower: ProcessInfo.processInfo.isLowPowerModeEnabled)
    }
}
