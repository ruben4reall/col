import Foundation

/// Developer switches, read from the environment at launch:
/// `PLI_LID_SIMULATOR=1` replaces the lid sensor with the simulator and shows the Debug menu;
/// `PLI_DEBUG=1` shows the Debug menu with the real sensor;
/// `PLI_NO_LID_SENSOR=1` leaves the sensor alone, as on a MacBook whose hinge has none.
public struct LaunchOptions: Sendable, Equatable {
    public var simulateLid: Bool
    public var debugMenu: Bool
    public var ignoresLidSensor: Bool
    /// Pli runs inside another app (Col), which owns the Dock icon, the login item and the updates: Pli then leaves
    /// all three alone and its Settings drop the rows for them.
    public var hosted: Bool

    public init(simulateLid: Bool = false, debugMenu: Bool = false, ignoresLidSensor: Bool = false, hosted: Bool = false) {
        self.simulateLid = simulateLid
        self.debugMenu = debugMenu
        self.ignoresLidSensor = ignoresLidSensor
        self.hosted = hosted
    }

    public static func from(environment: [String: String]) -> LaunchOptions {
        let simulate = environment["PLI_LID_SIMULATOR"] == "1"
        return LaunchOptions(simulateLid: simulate, debugMenu: simulate || environment["PLI_DEBUG"] == "1",
                             ignoresLidSensor: environment["PLI_NO_LID_SENSOR"] == "1")
    }

    public static var current: LaunchOptions { from(environment: ProcessInfo.processInfo.environment) }
}
