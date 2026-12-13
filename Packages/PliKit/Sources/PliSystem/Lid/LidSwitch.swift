import Foundation
import IOKit
import IOKit.pwr_mgt

/// Whether the lid is shut, on every MacBook: what is left to go by on the ones whose hinge has no angle sensor.
@MainActor
public protocol LidSwitching: AnyObject {
    /// False on a Mac without a lid.
    var isAvailable: Bool { get }
    var isShut: Bool { get }
    func start(onChange: @escaping @MainActor (_ isShut: Bool) -> Void)
    func stop()
    /// Reads the lid again, as the Mac falls asleep or wakes: macOS may say it late.
    func check()
}

/// The clamshell state of macOS's power management. macOS says when it changes: nothing is read at rest, and no
/// permission is needed.
@MainActor
public final class LidSwitch: LidSwitching {
    /// `kIOPMMessageClamshellStateChange` (IOPM.h), a macro Swift does not import.
    nonisolated static let clamshellChanged: UInt32 = 0xE003_4100

    private var port: IONotificationPortRef?
    private var notifier: io_object_t = 0
    private var onChange: (@MainActor (Bool) -> Void)?
    private var last: Bool?

    public init() {}

    public var isAvailable: Bool { Self.state() != nil }
    public var isShut: Bool { Self.state() ?? false }

    public func start(onChange: @escaping @MainActor (Bool) -> Void) {
        guard port == nil, let state = Self.state() else { return }
        self.onChange = onChange
        last = state
        let root = IOServiceGetMatchingService(kIOMainPortDefault, IOServiceMatching("IOPMrootDomain"))
        guard root != 0, let port = IONotificationPortCreate(kIOMainPortDefault) else { return }
        defer { IOObjectRelease(root) }
        IONotificationPortSetDispatchQueue(port, .main)
        self.port = port
        IOServiceAddInterestNotification(port, root, kIOGeneralInterest, { context, _, message, _ in
            guard let context, message == LidSwitch.clamshellChanged else { return }
            MainActor.assumeIsolated { Unmanaged<LidSwitch>.fromOpaque(context).takeUnretainedValue().check() }
        }, Unmanaged.passUnretained(self).toOpaque(), &notifier)
    }

    public func stop() {
        if notifier != 0 { IOObjectRelease(notifier) }
        notifier = 0
        if let port { IONotificationPortDestroy(port) }
        port = nil
        onChange = nil
    }

    /// macOS also sends the message when only what the lid does to sleep changes.
    public func check() {
        guard port != nil else { return }
        let state = isShut
        guard state != last else { return }
        last = state
        onChange?(state)
    }

    /// Nil on a Mac without a lid.
    private static func state() -> Bool? {
        let root = IOServiceGetMatchingService(kIOMainPortDefault, IOServiceMatching("IOPMrootDomain"))
        guard root != 0 else { return nil }
        defer { IOObjectRelease(root) }
        return IORegistryEntryCreateCFProperty(root, "AppleClamshellState" as CFString, kCFAllocatorDefault, 0)?.takeRetainedValue() as? Bool
    }
}
