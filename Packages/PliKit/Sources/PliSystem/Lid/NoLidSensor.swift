/// A hinge without an angle sensor, to try on any Mac what a MacBook without one does (`PLI_NO_LID_SENSOR=1`).
@MainActor
public final class NoLidSensor: LidSensing {
    public let updates = AsyncStream<LidSensorUpdate> { $0.finish() }
    public var latest: LidSample? { nil }
    public var isAvailable: Bool { false }

    public init() {}

    public func start() {}
    public func stop() {}
    public func setMode(_ mode: LidPollingMode) {}
    public func didWake() {}
}
