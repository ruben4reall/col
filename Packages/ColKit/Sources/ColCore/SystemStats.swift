import Foundation

/// Rates and percentages from raw counters, kept pure so they are tested.
public enum SystemMath {
    /// CPU busy share between two samples of per-core ticks (user, system, idle, nice).
    public static func cpuUsage(previous: [[UInt64]], current: [[UInt64]]) -> Double {
        var busy: UInt64 = 0, total: UInt64 = 0
        for (old, new) in zip(previous, current) where old.count == 4 && new.count == 4 {
            let delta = zip(old, new).map { $1 &- $0 }
            busy += delta[0] + delta[1] + delta[3]
            total += delta.reduce(0, +)
        }
        return total > 0 ? Double(busy) / Double(total) : 0
    }

    /// Bytes per second between two counter readings; counters that went backwards (an interface reset) count as 0.
    public static func rate(from old: UInt64, to new: UInt64, over seconds: Double) -> Double {
        guard seconds > 0, new >= old else { return 0 }
        return Double(new - old) / seconds
    }

    /// "1.2 MB/s", "340 kB/s", "0 kB/s": decimal units, like Activity Monitor, written as the Mac's region writes
    /// them ("340 ko/s", "1,2 Mo/s" in French).
    public static func formatRate(_ bytesPerSecond: Double, locale: Locale = .autoupdatingCurrent) -> String {
        if bytesPerSecond >= 1_000_000 { return size(bytesPerSecond / 1_000_000, .megabytes, digits: 1, locale: locale) + "/s" }
        return size(max(0, bytesPerSecond) / 1_000, .kilobytes, digits: 0, locale: locale) + "/s"
    }

    /// Memory in binary units, as Apple sells and reports it: 18 GB of RAM is 18 × 2³⁰ bytes.
    public static func formatMemory(_ bytes: Double, locale: Locale = .autoupdatingCurrent) -> String {
        let gigabytes = bytes / 1_073_741_824
        // Whole once rounded to a tenth: "11 GB" rather than "11.0 GB".
        let tenth = (gigabytes * 10).rounded() / 10
        return size(gigabytes, .gigabytes, digits: gigabytes >= 100 || tenth.rounded() == tenth ? 0 : 1, locale: locale)
    }

    /// The graphics processor's busy share, from the `PerformanceStatistics` an IOAccelerator publishes: "Device
    /// Utilization %" on Apple silicon and most GPUs, "GPU Activity(%)" on some older ones. Nil when it gives neither.
    public static func gpuUsage(_ statistics: [String: Any]) -> Double? {
        for key in ["Device Utilization %", "GPU Activity(%)"] {
            if let value = (statistics[key] as? NSNumber)?.doubleValue, value >= 0 {
                return min(value, 100) / 100
            }
        }
        return nil
    }

    /// Disk space in decimal units, as Finder counts it.
    public static func formatBytes(_ bytes: Double, locale: Locale = .autoupdatingCurrent) -> String {
        if bytes >= 1_000_000_000_000 { return size(bytes / 1_000_000_000_000, .terabytes, digits: 1, locale: locale) }
        if bytes >= 1_000_000_000 { return size(bytes / 1_000_000_000, .gigabytes, digits: bytes >= 100_000_000_000 ? 0 : 1, locale: locale) }
        return size(bytes / 1_000_000, .megabytes, digits: 0, locale: locale)
    }

    /// A size with the unit and the decimal mark of `locale`: "9.5 GB", "9,5 Go", "9,5 GB".
    static func size(_ value: Double, _ unit: UnitInformationStorage, digits: Int, locale: Locale) -> String {
        Measurement(value: value, unit: unit).formatted(.measurement(
            width: .abbreviated, usage: .asProvided, numberFormatStyle: .number.precision(.fractionLength(digits))
        ).locale(locale))
    }
}
