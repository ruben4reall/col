import Foundation
import IOKit

/// The battery's temperature as the System Management Controller reports it, read only. Recent systems no longer
/// publish it in the battery's registry entry, but the SMC still answers for its battery sensors, without a helper.
enum BatteryTemperature {
    /// The warmest of the battery's sensors, in degrees Celsius, or nil where the SMC has none of them.
    static func read() -> Double? {
        let service = IOServiceGetMatchingService(kIOMainPortDefault, IOServiceMatching("AppleSMC"))
        guard service != 0 else { return nil }
        defer { IOObjectRelease(service) }
        var connection: io_connect_t = 0
        guard IOServiceOpen(service, mach_task_self_, 0, &connection) == KERN_SUCCESS else { return nil }
        defer { IOServiceClose(connection) }
        let readings = ["TB0T", "TB1T", "TB2T"].compactMap { readFloat($0, connection: connection) }
            // A sensor that is not wired answers 0 or nonsense.
            .filter { $0 > 1 && $0 < 90 }
        return readings.max()
    }

    /// The SMC's parameter block, as its driver lays it out.
    private struct Parameters {
        var key: UInt32 = 0
        var version: (UInt8, UInt8, UInt8, UInt8, UInt16) = (0, 0, 0, 0, 0)
        var limits: (UInt16, UInt16, UInt32, UInt32, UInt32) = (0, 0, 0, 0, 0)
        var dataSize: UInt32 = 0
        var dataType: UInt32 = 0
        var dataAttributes: UInt8 = 0
        var padding: (UInt8, UInt8, UInt8) = (0, 0, 0)
        var result: UInt8 = 0
        var status: UInt8 = 0
        var command: UInt8 = 0
        var data32: UInt32 = 0
        var bytes: (UInt8, UInt8, UInt8, UInt8, UInt8, UInt8, UInt8, UInt8, UInt8, UInt8, UInt8, UInt8, UInt8, UInt8,
                    UInt8, UInt8, UInt8, UInt8, UInt8, UInt8, UInt8, UInt8, UInt8, UInt8, UInt8, UInt8, UInt8, UInt8,
                    UInt8, UInt8, UInt8, UInt8)
            = (0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0)
    }

    private static let readKey: UInt8 = 5
    private static let keyInfo: UInt8 = 9
    private static let floatType = code("flt ")

    private static func code(_ string: String) -> UInt32 {
        string.utf8.reduce(0) { $0 << 8 | UInt32($1) }
    }

    private static func call(_ input: inout Parameters, connection: io_connect_t) -> Parameters? {
        var output = Parameters()
        var size = MemoryLayout<Parameters>.stride
        let result = IOConnectCallStructMethod(connection, 2, &input, MemoryLayout<Parameters>.stride, &output, &size)
        return result == KERN_SUCCESS && output.result == 0 ? output : nil
    }

    private static func readFloat(_ key: String, connection: io_connect_t) -> Double? {
        var ask = Parameters()
        ask.key = code(key)
        ask.command = keyInfo
        guard let info = call(&ask, connection: connection), info.dataType == floatType, info.dataSize == 4 else {
            return nil
        }
        var read = Parameters()
        read.key = code(key)
        read.command = readKey
        read.dataSize = info.dataSize
        read.dataType = info.dataType
        guard let answer = call(&read, connection: connection) else { return nil }
        // Four bytes of a little-endian float.
        let bits = UInt32(answer.bytes.0) | UInt32(answer.bytes.1) << 8 | UInt32(answer.bytes.2) << 16
            | UInt32(answer.bytes.3) << 24
        return Double(Float(bitPattern: bits))
    }
}
