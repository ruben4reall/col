import AppKit
import Testing
@testable import PliSystem

/// The address of a C function that does nothing and returns 0: a stand-in for any private symbol.
private func stubAddress() -> UnsafeMutableRawPointer {
    let stub: @convention(c) () -> Int32 = { 0 }
    return unsafeBitCast(stub, to: UnsafeMutableRawPointer.self)
}

@MainActor @Suite struct PrivateAPITests {
    /// A pretend library: every name in `present` resolves to a harmless function, everything else is missing.
    private func loader(present: Set<String>, libraryExists: Bool = true) -> PrivateAPI.SymbolLoader {
        PrivateAPI.SymbolLoader(open: { _ in libraryExists ? stubAddress() : nil },
                                find: { _, name in present.contains(name) ? stubAddress() : nil })
    }

    private let skyLightNames: Set<String> = ["SLSMainConnectionID", "SLSSpaceCreate", "SLSSpaceSetAbsoluteLevel",
                                              "SLSShowSpaces", "SLSSpaceAddWindowsAndRemoveFromSpaces"]

    @Test func everySymbolPresentTurnsTheFeaturesOn() {
        let all = loader(present: skyLightNames.union(["SACLockScreenImmediate", "CGSMainConnectionID", "CGSSetConnectionProperty"]))
        #expect(PrivateAPI.skyLight(using: all) != nil)
        #expect(PrivateAPI.login(using: all) != nil)
        #expect(PrivateAPI.cursor(using: all) != nil)
    }

    @Test func oneMissingSymbolTurnsOnlyItsFeatureOff() {
        let noShowSpaces = loader(present: skyLightNames.subtracting(["SLSShowSpaces"]).union(["SACLockScreenImmediate"]))
        #expect(PrivateAPI.skyLight(using: noShowSpaces) == nil)
        #expect(PrivateAPI.login(using: noShowSpaces) != nil)
        #expect(PrivateAPI.cursor(using: noShowSpaces) == nil)
    }

    @Test func aMissingLibraryTurnsEverythingOff() {
        let gone = loader(present: skyLightNames, libraryExists: false)
        #expect(PrivateAPI.skyLight(using: gone) == nil)
        #expect(PrivateAPI.login(using: gone) == nil)
        #expect(PrivateAPI.cursor(using: gone) == nil)
    }

    @Test func absentFeaturesDoNothingAndSayWhy() {
        #expect(LockScreenSpace(functions: nil) == nil)
        let locker = ScreenLocker(functions: nil)
        #expect(!locker.isAvailable)
        #expect(!locker.lockNow())
        final class Count { var hides = 0; var shows = 0 }
        let count = Count()
        let cursor = BackgroundCursor(functions: nil, hide: { count.hides += 1 }, show: { count.shows += 1 })
        cursor.setHidden(true)
        #expect(!cursor.isAvailable && count.hides == 0 && !cursor.isHidden)
    }

    /// A space id is 64 bits wide: every function gets it whole. What the move answers is not an error.
    @Test @MainActor func theSpaceIsNeverCutInHalf() throws {
        Self.spaces = []
        let functions = PrivateAPI.SkyLightFunctions(
            mainConnectionID: { 7 },
            spaceCreate: { _, _, _ in 0x1_0000_0002 },
            spaceSetAbsoluteLevel: { _, space, _ in PrivateAPITests.spaces.append(space); return 0 },
            showSpaces: { _, spaces in
                PrivateAPITests.spaces += (spaces as? [NSNumber] ?? []).map(\.uint64Value)
                return 0
            },
            spaceAddWindowsAndRemoveFromSpaces: { _, space, _, _ in PrivateAPITests.spaces.append(space); return 3 }
        )
        let space = try #require(LockScreenSpace(functions: functions))
        let window = NSWindow(contentRect: CGRect(x: -4000, y: -4000, width: 4, height: 4), styleMask: .borderless, backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.orderFrontRegardless()
        defer { window.close() }
        #expect(space.adopt(window))
        #expect(Self.spaces == [0x1_0000_0002, 0x1_0000_0002, 0x1_0000_0002])
    }

    nonisolated(unsafe) private static var spaces: [UInt64] = []

    @Test func theCursorIsHiddenAndShownInPairs() {
        final class Count { var hides = 0; var shows = 0 }
        let count = Count()
        let functions = PrivateAPI.CursorFunctions(mainConnectionID: { 7 }, setConnectionProperty: { _, _, _, _ in 0 })
        let cursor = BackgroundCursor(functions: functions, hide: { count.hides += 1 }, show: { count.shows += 1 })
        cursor.setHidden(true)
        cursor.setHidden(true)
        #expect(count.hides == 1 && cursor.isHidden)
        cursor.setHidden(false)
        cursor.setHidden(false)
        #expect(count.shows == 1 && !cursor.isHidden)
    }

    @Test func theRealLookupNeverCrashes() {
        // On the owner's macOS 26.5 all three resolve; on a future macOS some may not, and that must be fine.
        _ = PrivateAPI.skyLight()
        _ = PrivateAPI.login()
        _ = PrivateAPI.cursor()
        #expect(PrivateAPI.SymbolLoader.system.resolve(["NoSuchFunction"], in: PrivateAPI.skyLightPath) == nil)
        #expect(PrivateAPI.SymbolLoader.system.resolve(["Anything"], in: "/System/Library/PrivateFrameworks/Nope.framework/Nope") == nil)
    }
}
