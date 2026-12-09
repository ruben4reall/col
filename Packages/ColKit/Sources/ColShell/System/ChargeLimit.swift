import Foundation
import ObjectiveC

/// Apple's own charge limit, the one System Settings > Battery sets (macOS 26.4 and later, Apple silicon): Col reads
/// and sets it through PowerUISmartChargeClient, the private class the Battery settings and its Shortcuts action use.
/// No administrator rights and no helper: the limit is macOS's, it holds the battery while the adapter runs the Mac,
/// keeps working across updates, and stays set when Col quits. On a Mac without it, everything answers nil or false.
///
/// Why not the SMC keys other battery apps write: on macOS 27 the charge-inhibit keys (CHTE, CH0B, CH0C, CH0I) are
/// gone; only the adapter switch (CHIE) is left, and it needs root.
@MainActor
enum ChargeLimit {
    private typealias Alloc = @convention(c) (AnyClass, Selector) -> Unmanaged<AnyObject>
    private typealias InitNamed = @convention(c) (AnyObject, Selector, NSString) -> Unmanaged<NSObject>?
    private typealias GetByte = @convention(c) (AnyObject, Selector, UnsafeMutablePointer<NSError?>?) -> UInt8
    private typealias GetWord = @convention(c) (AnyObject, Selector, UnsafeMutablePointer<NSError?>?) -> UInt64
    private typealias GetList = @convention(c) (AnyObject, Selector, UnsafeMutablePointer<NSError?>?) -> Unmanaged<NSArray>?
    private typealias SetByte = @convention(c) (AnyObject, Selector, UInt8, UnsafeMutablePointer<NSError?>?) -> Bool
    private typealias Act = @convention(c) (AnyObject, Selector, UnsafeMutablePointer<NSError?>?) -> Bool

    private static let getLimit = NSSelectorFromString("getMCLLimitWithError:")
    private static let isEnabled = NSSelectorFromString("isMCLCurrentlyEnabled:")
    private static let available = NSSelectorFromString("availableChargeLimitsWithError:")
    private static let setLimit = NSSelectorFromString("setMCLLimit:error:")
    private static let fullOnce = NSSelectorFromString("temporarilyDisableMCL:")
    private static let smartCharging = NSSelectorFromString("isSmartChargingCurrentlyEnabled:")

    /// Posted by macOS when the limit changes, from System Settings, Shortcuts or Col.
    static let changeNotification = "com.apple.powerui.mclstatuschanged"

    private static let client: NSObject? = {
        guard dlopen("/System/Library/PrivateFrameworks/PowerUI.framework/PowerUI", RTLD_LAZY) != nil,
              let type = NSClassFromString("PowerUISmartChargeClient"),
              let allocMethod = class_getClassMethod(type, NSSelectorFromString("alloc"))
        else { return nil }
        let initSelector = NSSelectorFromString("initWithClientName:")
        guard class_respondsToSelector(type, initSelector),
              let initialize = class_getMethodImplementation(type, initSelector)
        else { return nil }
        // alloc hands over its object, init takes it and returns the one to keep: a plain init leaves the client
        // without its connection and every answer empty.
        let allocated = unsafeBitCast(method_getImplementation(allocMethod), to: Alloc.self)(type, NSSelectorFromString("alloc"))
        guard let client = unsafeBitCast(initialize, to: InitNamed.self)(allocated.takeUnretainedValue(), initSelector, "Col" as NSString)?
            .takeRetainedValue()
        else { return nil }
        for selector in [getLimit, isEnabled, available, setLimit] where !client.responds(to: selector) { return nil }
        return client
    }()

    /// The limits macOS offers on this Mac, in percent: 80 to 100 by fives. Empty where macOS has no limit.
    static var choices: [Int] {
        guard let client else { return [] }
        var error: NSError?
        let list = unsafeBitCast(client.method(for: available), to: GetList.self)(client, available, &error)?
            .takeUnretainedValue() as? [NSNumber]
        return (list ?? []).map(\.intValue).filter { (50...100).contains($0) }.sorted()
    }

    static var isAvailable: Bool { !choices.isEmpty }

    /// The limit in force, in percent: 100 when there is none. Nil where macOS has no limit.
    static var current: Int? {
        guard let client, isAvailable else { return nil }
        var error: NSError?
        let enabled = unsafeBitCast(client.method(for: isEnabled), to: GetWord.self)(client, isEnabled, &error)
        guard error == nil else { return nil }
        guard enabled != 0 else { return 100 }
        let limit = Int(unsafeBitCast(client.method(for: getLimit), to: GetByte.self)(client, getLimit, &error))
        return error == nil && (50...100).contains(limit) ? limit : nil
    }

    /// Sets the limit: one of `choices`, 100 to turn it off. macOS turns the limit on with any value under 100.
    @discardableResult
    static func set(_ percent: Int) -> Bool {
        guard let client, choices.contains(percent) else { return false }
        var error: NSError?
        let done = unsafeBitCast(client.method(for: setLimit), to: SetByte.self)(client, setLimit, UInt8(percent), &error)
        return done && error == nil
    }

    /// Charges to 100 % this once, before a trip: the call behind the Battery settings' own override, which lifts the
    /// limit for this charge and leaves it set for the next ones.
    @discardableResult
    static func chargeToFullOnce() -> Bool {
        guard let client, client.responds(to: fullOnce) else { return false }
        var error: NSError?
        let done = unsafeBitCast(client.method(for: fullOnce), to: Act.self)(client, fullOnce, &error)
        return done && error == nil
    }

    /// Optimized Battery Charging, the other half of macOS's care: it learns the routine and waits at 80 % until
    /// the Mac is about to be unplugged. Nil when unknown.
    static var optimizedCharging: Bool? {
        guard let client, client.responds(to: smartCharging) else { return nil }
        var error: NSError?
        let state = unsafeBitCast(client.method(for: smartCharging), to: GetWord.self)(client, smartCharging, &error)
        return error == nil ? state != 0 : nil
    }
}
