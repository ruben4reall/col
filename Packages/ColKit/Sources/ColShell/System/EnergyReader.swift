import AppKit
import ColCore
import Darwin
import IOKit.pwr_mgt

/// The processor energy each process has used since it started, and the apps keeping the Mac awake: read only while a
/// battery page shows, a few milliseconds a time, without any permission.
enum EnergyReader {
    /// Every process's energy counter, in nanojoules, and its path.
    nonisolated static func read() -> [AppEnergy.Reading] {
        let room = proc_listallpids(nil, 0)
        guard room > 0 else { return [] }
        var pids = [Int32](repeating: 0, count: Int(room) + 64)
        let count = pids.withUnsafeMutableBytes { proc_listallpids($0.baseAddress, Int32($0.count)) }
        guard count > 0 else { return [] }
        var readings: [AppEnergy.Reading] = []
        readings.reserveCapacity(Int(count))
        var path = [CChar](repeating: 0, count: Int(MAXPATHLEN) * 4)
        for pid in pids.prefix(Int(count)) where pid > 0 {
            var info = rusage_info_v6()
            let read = withUnsafeMutablePointer(to: &info) {
                $0.withMemoryRebound(to: rusage_info_t?.self, capacity: 1) { proc_pid_rusage(pid, RUSAGE_INFO_V6, $0) }
            }
            guard read == 0, info.ri_energy_nj > 0 else { continue }
            let length = proc_pidpath(pid, &path, UInt32(path.count))
            guard length > 0 else { continue }
            let text = path.withUnsafeBufferPointer { String(decoding: UnsafeRawBufferPointer($0).prefix(Int(length)), as: UTF8.self) }
            readings.append(AppEnergy.Reading(pid: pid, energy: info.ri_energy_nj, path: text))
        }
        return readings
    }

    /// The apps, by name, that keep the Mac from sleeping on its own; Col and macOS's own processes left out.
    @MainActor static func keepingAwake() -> [String] {
        var unmanaged: Unmanaged<CFDictionary>?
        guard IOPMCopyAssertionsByProcess(&unmanaged) == kIOReturnSuccess,
              let byProcess = unmanaged?.takeRetainedValue() as? [NSNumber: [[String: Any]]]
        else { return [] }
        let kinds: Set<String> = ["PreventUserIdleSystemSleep", "NoIdleSleepAssertion", "PreventSystemSleep"]
        var names: [String] = []
        for (pid, assertions) in byProcess where assertions.contains(where: { kinds.contains($0["AssertType"] as? String ?? "") }) {
            guard pid.int32Value != getpid(),
                  let app = NSRunningApplication(processIdentifier: pid.int32Value), app.activationPolicy == .regular,
                  let name = app.localizedName, !names.contains(name)
            else { continue }
            names.append(name)
        }
        return names.sorted()
    }
}
