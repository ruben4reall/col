import Foundation
import Testing
@testable import ColCore

struct SystemMathTests {
    @Test func cpuUsageAcrossCores() {
        let before: [[UInt64]] = [[100, 50, 800, 50], [0, 0, 1000, 0]]
        let after: [[UInt64]] = [[150, 70, 850, 50], [30, 10, 1060, 0]]
        // Busy: (50+20+0) + (30+10+0) = 110 of (120 + 100) = 220.
        #expect(SystemMath.cpuUsage(previous: before, current: after) == 0.5)
        #expect(SystemMath.cpuUsage(previous: [], current: []) == 0)
    }

    @Test func ratesIgnoreResets() {
        #expect(SystemMath.rate(from: 1_000, to: 3_000, over: 2) == 1_000)
        #expect(SystemMath.rate(from: 5_000, to: 10, over: 1) == 0)
    }

    @Test func formats() {
        let us = Locale(identifier: "en_US")
        #expect(SystemMath.formatRate(1_250_000, locale: us) == "1.2 MB/s" || SystemMath.formatRate(1_250_000, locale: us) == "1.3 MB/s")
        #expect(SystemMath.formatRate(340_000, locale: us) == "340 kB/s")
        #expect(SystemMath.formatBytes(18_000_000_000, locale: us) == "18.0 GB")
        #expect(SystemMath.formatBytes(312_000_000_000, locale: us) == "312 GB")
        #expect(SystemMath.formatBytes(2_500_000_000_000, locale: us) == "2.5 TB")
        #expect(SystemMath.formatMemory(18 * 1_073_741_824, locale: us) == "18 GB")
        #expect(SystemMath.formatMemory(15.24 * 1_073_741_824, locale: us) == "15.2 GB")
        #expect(SystemMath.formatMemory(10.97 * 1_073_741_824, locale: us) == "11 GB")
        let france = Locale(identifier: "fr_FR")
        // French sets a no-break space between the figure and its unit.
        let plain = { (text: String) in text.replacingOccurrences(of: "\u{202F}", with: " ").replacingOccurrences(of: "\u{A0}", with: " ") }
        #expect(plain(SystemMath.formatRate(340_000, locale: france)) == "340 ko/s")
        #expect(plain(SystemMath.formatRate(0, locale: france)) == "0 ko/s")
        #expect(plain(SystemMath.formatMemory(15.24 * 1_073_741_824, locale: france)) == "15,2 Go")
        #expect(plain(SystemMath.formatBytes(388_000_000_000, locale: france)) == "388 Go")
        #expect(plain(SystemMath.formatBytes(2_500_000_000_000, locale: Locale(identifier: "de_DE"))) == "2,5 TB")
    }
}
