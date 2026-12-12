import Foundation

/// A moment, as a face needs it.
struct ClockTime: Equatable {
    let date: Date
    let hour: Int
    let minute: Int
    let second: Double

    init(_ date: Date, calendar: Calendar = .current) {
        self.date = date
        let parts = calendar.dateComponents([.hour, .minute, .second, .nanosecond], from: date)
        hour = parts.hour ?? 0
        minute = parts.minute ?? 0
        second = Double(parts.second ?? 0) + Double(parts.nanosecond ?? 0) / 1_000_000_000
    }

    /// Turns clockwise from twelve, in radians.
    var secondAngle: Double { second / 60 * 2 * .pi }
    var minuteAngle: Double { (Double(minute) + second / 60) / 60 * 2 * .pi }
    var hourAngle: Double { (Double(hour % 12) + (Double(minute) + second / 60) / 60) / 12 * 2 * .pi }
}

/// The time and the date written the way the Mac's region writes them.
enum ClockText {
    /// Whether the region counts twelve hours.
    static let countsTwelve: Bool = {
        let pattern = DateFormatter.dateFormat(fromTemplate: "jmm", options: 0, locale: .current) ?? "H:mm"
        // Quoted parts are literal text: French writes "HH 'h' mm", whose h is not a 12 hour clock.
        let fields = pattern.split(separator: "'", omittingEmptySubsequences: false).enumerated()
            .filter { $0.offset.isMultiple(of: 2) }.map(\.element).joined()
        return fields.contains { "hK".contains($0) }
    }()

    /// The hour without AM or PM, as the lock screen shows it.
    static func hour(_ time: ClockTime, padded: Bool, twelve: Bool = countsTwelve) -> String {
        let hour = twelve ? (time.hour % 12 == 0 ? 12 : time.hour % 12) : time.hour
        return padded ? twoDigits(hour) : String(hour)
    }

    static func twoDigits(_ value: Int) -> String { value < 10 ? "0\(value)" : String(value) }

    static func short(_ time: ClockTime) -> String {
        "\(hour(time, padded: false)):\(twoDigits(time.minute))"
    }

    /// The weekday, the day and the month, in the Mac's language: "Mercredi 9 décembre".
    static func longDate(_ date: Date) -> String {
        let text = longDateFormatter.string(from: date)
        return text.prefix(1).uppercased() + text.dropFirst()
    }

    private static let longDateFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.setLocalizedDateFormatFromTemplate("EEEEdMMMM")
        return formatter
    }()
}
