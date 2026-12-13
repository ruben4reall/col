import Darwin
import Foundation
import ColCore
import IOKit
import Observation

/// Processor, graphics, memory, network and disk, sampled once a second only while the System page is on screen.
@MainActor
@Observable
final class SystemStatsModel {
    private(set) var cpu: Double = 0
    private(set) var memoryUsed: Double = 0
    private(set) var memoryTotal = Double(ProcessInfo.processInfo.physicalMemory)
    private(set) var download: Double = 0
    private(set) var upload: Double = 0
    private(set) var diskFree: Double = 0
    private(set) var diskTotal: Double = 0
    /// Recent processor load, for the sparkline.
    private(set) var cpuHistory: [Double] = []
    /// The graphics processor's load; nil when it does not say, or while it is off in the settings.
    private(set) var gpu: Double?
    private(set) var gpuHistory: [Double] = []

    @ObservationIgnored private var timer: Timer?
    @ObservationIgnored private var ticks: [[UInt64]] = []
    @ObservationIgnored private var bytes: (in: UInt64, out: UInt64, at: Date)?
    @ObservationIgnored private var watchers = 0
    /// When the disk was last asked: its free space barely moves, and asking costs about ten milliseconds.
    @ObservationIgnored private var diskReadAt: Date?
    private static let diskInterval: TimeInterval = 30

    /// Pages call these as they appear and disappear; sampling runs only while one is watching.
    func startWatching() {
        watchers += 1
        guard timer == nil else { return }
        sample()
        let timer = Timer(timeInterval: 1, repeats: true) { [weak self] _ in MainActor.assumeIsolated { self?.sample() } }
        timer.tolerance = 0.2
        RunLoop.main.add(timer, forMode: .common)
        self.timer = timer
    }

    func stopWatching() {
        watchers = max(0, watchers - 1)
        guard watchers == 0 else { return }
        timer?.invalidate()
        timer = nil
        diskReadAt = nil
    }

    private func sample() {
        let now = Self.cpuTicks()
        if !ticks.isEmpty {
            cpu = SystemMath.cpuUsage(previous: ticks, current: now)
            cpuHistory.append(cpu)
            if cpuHistory.count > 30 { cpuHistory.removeFirst(cpuHistory.count - 30) }
        }
        ticks = now
        gpu = Preferences.showsGPU ? Self.gpuUsage() : nil
        if let gpu {
            gpuHistory.append(gpu)
            if gpuHistory.count > 30 { gpuHistory.removeFirst(gpuHistory.count - 30) }
        }
        memoryUsed = Self.memory()?.used ?? 0
        let counters = Self.networkBytes()
        let date = Date()
        if let previous = bytes {
            let seconds = date.timeIntervalSince(previous.at)
            download = SystemMath.rate(from: previous.in, to: counters.in, over: seconds)
            upload = SystemMath.rate(from: previous.out, to: counters.out, over: seconds)
        }
        bytes = (counters.in, counters.out, date)
        if diskReadAt.map({ date.timeIntervalSince($0) >= Self.diskInterval }) ?? true {
            diskReadAt = date
            Task.detached(priority: .utility) { [weak self] in
                guard let space = Self.diskSpace() else { return }
                await self?.show(disk: space)
            }
        }
    }

    private func show(disk: (free: Double, total: Double)) {
        if diskFree != disk.free { diskFree = disk.free }
        if diskTotal != disk.total { diskTotal = disk.total }
    }

    /// Free space as Finder counts it, with what macOS can purge on demand: off the main thread, since it can take a while.
    nonisolated static func diskSpace() -> (free: Double, total: Double)? {
        guard let values = try? URL(fileURLWithPath: "/").resourceValues(forKeys: [.volumeAvailableCapacityForImportantUsageKey, .volumeTotalCapacityKey]) else { return nil }
        return (Double(values.volumeAvailableCapacityForImportantUsage ?? 0), Double(values.volumeTotalCapacity ?? 0))
    }

    /// The busiest graphics processor, from the statistics each IOAccelerator publishes in the registry.
    static func gpuUsage() -> Double? {
        var iterator: io_iterator_t = 0
        guard IOServiceGetMatchingServices(kIOMainPortDefault, IOServiceMatching("IOAccelerator"), &iterator) == KERN_SUCCESS else { return nil }
        defer { IOObjectRelease(iterator) }
        var busiest: Double?
        var service = IOIteratorNext(iterator)
        while service != 0 {
            if let statistics = IORegistryEntryCreateCFProperty(service, "PerformanceStatistics" as CFString, kCFAllocatorDefault, 0)?
                .takeRetainedValue() as? [String: Any], let usage = SystemMath.gpuUsage(statistics) {
                busiest = max(busiest ?? 0, usage)
            }
            IOObjectRelease(service)
            service = IOIteratorNext(iterator)
        }
        return busiest
    }

    static func cpuTicks() -> [[UInt64]] {
        var count: natural_t = 0
        var info: processor_info_array_t?
        var infoCount: mach_msg_type_number_t = 0
        guard host_processor_info(mach_host_self(), PROCESSOR_CPU_LOAD_INFO, &count, &info, &infoCount) == KERN_SUCCESS, let info else { return [] }
        defer { vm_deallocate(mach_task_self_, vm_address_t(bitPattern: info), vm_size_t(Int(infoCount) * MemoryLayout<integer_t>.stride)) }
        return (0..<Int(count)).map { core in
            let base = core * Int(CPU_STATE_MAX)
            // Order: user, system, idle, nice.
            return [CPU_STATE_USER, CPU_STATE_SYSTEM, CPU_STATE_IDLE, CPU_STATE_NICE].map { UInt64(UInt32(bitPattern: info[base + Int($0)])) }
        }
    }

    /// The Mac's memory, split as Activity Monitor splits it, in bytes.
    struct Memory: Equatable {
        var app: Double = 0
        var wired: Double = 0
        var compressed: Double = 0
        var cached: Double = 0
        /// In use, as Activity Monitor counts it: files kept at hand can go at any moment, so they do not count.
        var used: Double { app + wired + compressed }
    }

    static func memory() -> Memory? {
        var stats = vm_statistics64()
        var count = mach_msg_type_number_t(MemoryLayout<vm_statistics64>.stride / MemoryLayout<integer_t>.stride)
        let result = withUnsafeMutablePointer(to: &stats) {
            $0.withMemoryRebound(to: integer_t.self, capacity: Int(count)) { host_statistics64(mach_host_self(), HOST_VM_INFO64, $0, &count) }
        }
        guard result == KERN_SUCCESS else { return nil }
        let page = Double(getpagesize())
        return Memory(
            app: max(0, Double(stats.internal_page_count) - Double(stats.purgeable_count)) * page,
            wired: Double(stats.wire_count) * page,
            compressed: Double(stats.compressor_page_count) * page,
            cached: (Double(stats.external_page_count) + Double(stats.purgeable_count)) * page
        )
    }

    static func networkBytes() -> (in: UInt64, out: UInt64) {
        var pointer: UnsafeMutablePointer<ifaddrs>?
        guard getifaddrs(&pointer) == 0, let first = pointer else { return (0, 0) }
        defer { freeifaddrs(pointer) }
        var received: UInt64 = 0, sent: UInt64 = 0
        var cursor: UnsafeMutablePointer<ifaddrs>? = first
        while let entry = cursor {
            let name = String(cString: entry.pointee.ifa_name)
            if entry.pointee.ifa_addr?.pointee.sa_family == UInt8(AF_LINK), name.hasPrefix("en"),
               let data = entry.pointee.ifa_data?.assumingMemoryBound(to: if_data.self) {
                received += UInt64(data.pointee.ifi_ibytes)
                sent += UInt64(data.pointee.ifi_obytes)
            }
            cursor = entry.pointee.ifa_next
        }
        return (received, sent)
    }
}
