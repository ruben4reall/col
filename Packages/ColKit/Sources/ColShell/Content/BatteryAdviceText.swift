import ColCore
import SwiftUI

/// How each piece of battery advice reads and looks, the same in the island, the menu bar and Settings.
extension BatteryAdvice {
    var symbol: String {
        switch self {
        case .setLimit: "powerplug.fill"
        case .hot: "thermometer.high"
        case .weakCharger: "bolt.trianglebadge.exclamationmark.fill"
        case .lowPowerMode: "battery.25percent"
        case .heavyApp: "flame.fill"
        case .brightScreen: "sun.max.fill"
        case .keyboardLight: "light.max"
        case .keepsAwake: "cup.and.saucer.fill"
        case .deepDischarges: "battery.0percent"
        case .worn: "heart.text.square.fill"
        }
    }

    var tint: Color {
        switch self {
        case .setLimit: RGBA.green.color
        case .hot, .weakCharger, .lowPowerMode, .heavyApp: RGBA.orange.color
        case .brightScreen: RGBA.yellow.color
        case .keyboardLight, .keepsAwake, .deepDischarges: RGBA.blue.color
        case .worn: RGBA.red.color
        }
    }

    /// One line: the island's card, the menu bar's page.
    var line: Text {
        switch self {
        case .setLimit: Text("Plugged in all day: set a limit", bundle: .module)
        case .hot(let celsius): Text("Battery warm, \(Self.degrees(celsius, width: .narrow))", bundle: .module)
        case .weakCharger(let watts?): Text("Slow charger, \(watts) W", bundle: .module)
        case .weakCharger(nil): Text("The charger cannot keep up", bundle: .module)
        case .lowPowerMode: Text("Battery low: Low Power Mode is off", bundle: .module)
        case .heavyApp(let app): Text("\(app.name) uses the most energy", bundle: .module)
        case .brightScreen: Text("The screen is very bright on battery", bundle: .module)
        case .keyboardLight: Text("The keyboard is lit on battery", bundle: .module)
        case .keepsAwake(let names): Text("\(names.formatted(.list(type: .and))) keeps your Mac awake", bundle: .module)
        case .deepDischarges(let times): Text("Nearly empty \(times) times this week", bundle: .module)
        case .worn(let capacity): Text("The battery holds \(Self.percent(capacity)) of its first capacity", bundle: .module)
        }
    }

    /// The fewest words, for the narrow island.
    var short: Text {
        switch self {
        case .setLimit: Text("Set a limit", bundle: .module)
        case .hot: Text("Battery warm", bundle: .module)
        case .weakCharger: Text("Slow charger", bundle: .module)
        case .lowPowerMode: Text("Low Power Mode", bundle: .module)
        case .heavyApp(let app): Text(verbatim: app.name)
        case .brightScreen: Text("Bright screen", bundle: .module)
        case .keyboardLight: Text("Keyboard lit", bundle: .module)
        case .keepsAwake: Text("Kept awake", bundle: .module)
        case .deepDischarges: Text("Nearly empty", bundle: .module)
        case .worn: Text("Battery worn", bundle: .module)
        }
    }

    /// Settings' title, above the detail.
    var title: Text {
        switch self {
        case .setLimit: Text("Your Mac stays plugged in", bundle: .module)
        case .hot(let celsius): Text("The battery is warm (\(Self.degrees(celsius, width: .abbreviated)))", bundle: .module)
        case .weakCharger(let watts): watts.map { Text("Slow charger (\($0) W)", bundle: .module) } ?? Text("The charger cannot keep up", bundle: .module)
        default: line
        }
    }

    /// Why, and what to do.
    var detail: Text {
        switch self {
        case .setLimit:
            Text("It was on its adapter most of the last three days. A limit of 80 % keeps the battery from sitting full, which ages it.", bundle: .module)
        case .hot:
            Text("Heat ages a battery. Keep the Mac out of the sun and its vents clear; macOS pauses charging on its own when it gets too hot.", bundle: .module)
        case .weakCharger:
            Text("This adapter may give less than your Mac uses at work: it charges slowly, or the level falls while plugged in. Use the adapter that came with the Mac, or one at least as strong.", bundle: .module)
        case .lowPowerMode:
            Text("Low Power Mode lowers the Mac's energy use so the battery lasts longer. Turn it on in Battery Settings.", bundle: .module)
        case .heavyApp(let app):
            Text("In the last few seconds it used \(Self.watts(app.watts)), more than any other app. Quit it if you no longer need it.", bundle: .module)
        case .brightScreen:
            Text("Apple advises the lowest comfortable brightness for the longest battery life.", bundle: .module)
        case .keyboardLight:
            Text("The backlight uses power too. Turn it off when you can see the keys.", bundle: .module)
        case .keepsAwake:
            Text("While it does, your Mac does not sleep on its own and keeps using its battery. Quit it, or let it finish, before you step away.", bundle: .module)
        case .deepDischarges:
            Text("Charging before the battery runs low spares it, and spares you a Mac that shuts down.", bundle: .module)
        case .worn:
            Text("Apple designs a Mac's battery to retain up to 80 % of its original capacity at its maximum cycle count. Battery Settings tells whether it needs service.", bundle: .module)
        }
    }

    /// What the button does, where there is one.
    var actionTitle: Text? {
        switch self {
        case .setLimit: Text("Limit to 80 %", bundle: .module)
        case .lowPowerMode, .worn: Text("Open Battery Settings…", bundle: .module)
        case .heavyApp(let app): Text("Quit \(app.name)", bundle: .module)
        case .brightScreen: Text("Dim to \(Self.percent(BatteryAdvice.dimmedLevel))", bundle: .module)
        case .keyboardLight: Text("Turn Off", bundle: .module)
        case .hot, .weakCharger, .keepsAwake, .deepDischarges: nil
        }
    }

    static func degrees(_ celsius: Double, width: Measurement<UnitTemperature>.FormatStyle.UnitWidth) -> String {
        Measurement(value: celsius, unit: UnitTemperature.celsius)
            .formatted(.measurement(width: width, numberFormatStyle: .number.precision(.fractionLength(0))))
    }

    static func percent(_ value: Double) -> String {
        value.formatted(.percent.precision(.fractionLength(0)))
    }

    /// `1.2 W`, in the Mac's own way of writing it.
    static func watts(_ value: Double) -> String {
        Measurement(value: value, unit: UnitPower.watts)
            .formatted(.measurement(width: .abbreviated, usage: .asProvided, numberFormatStyle: .number.precision(.fractionLength(value < 10 ? 1 : 0))))
    }
}

/// One piece of advice with its button, for the pages that have room: the menu bar's and Settings'.
struct BatteryTipRow: View {
    let advice: BatteryAdvice
    let battery: BatteryCareModel
    /// Settings shows the title and the detail; the menu bar the one line.
    var detailed = false

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            Image(systemName: advice.symbol)
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(advice.tint)
                .frame(width: 18)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 3) {
                (detailed ? advice.title : advice.line)
                    .fixedSize(horizontal: false, vertical: true)
                if detailed {
                    advice.detail
                        .font(.callout)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                if let action = advice.actionTitle, battery.canAct(on: advice) {
                    Button { battery.act(on: advice) } label: { action }
                        .controlSize(.small)
                        .padding(.top, 2)
                }
            }
            Spacer(minLength: 0)
        }
        .accessibilityElement(children: .contain)
    }
}

/// An app and the processor energy it uses: its icon, its name, the watts.
struct AppEnergyRow: View {
    let app: AppEnergy

    var body: some View {
        HStack(spacing: 8) {
            Image(nsImage: NSWorkspace.shared.icon(forFile: app.id))
                .resizable()
                .frame(width: 18, height: 18)
                .accessibilityHidden(true)
            Text(verbatim: FileManager.default.displayName(atPath: app.id).replacingOccurrences(of: ".app", with: "", options: [.anchored, .backwards]))
                .lineLimit(1)
            Spacer(minLength: 8)
            Text(verbatim: BatteryAdvice.watts(app.watts))
                .monospacedDigit()
                .foregroundStyle(.secondary)
        }
    }
}

/// The last week in figures: time on battery and what it used per hour, how long a charge lasts at that pace, the
/// charges, the lowest level, and the time spent full on the adapter when no limit stops it.
struct BatteryWeekFacts: View {
    let week: BatteryStats
    let limitIsOn: Bool

    var body: some View {
        if week.onBattery >= 60 {
            LabeledContent { Text(verbatim: Self.duration(week.onBattery)) } label: { Text("On battery", bundle: .module) }
        }
        if let drain = week.drainPerHour {
            LabeledContent {
                Text(verbatim: Self.perHour(drain))
            } label: {
                Text("Used per hour on battery", bundle: .module)
            }
        }
        if let lasts = week.fullChargeLasts {
            LabeledContent { Text("About \(Self.duration(lasts))", bundle: .module) } label: { Text("A full charge lasts", bundle: .module) }
        }
        LabeledContent { Text(verbatim: week.charges.formatted()) } label: { Text("Charges", bundle: .module) }
        if let lowest = week.lowest {
            LabeledContent { Text(verbatim: BatteryAdvice.percent(lowest)) } label: { Text("Lowest level", bundle: .module) }
        }
        if !limitIsOn, week.heldFull >= 3600 {
            LabeledContent { Text(verbatim: Self.duration(week.heldFull)) } label: { Text("Full on the adapter", bundle: .module) }
        }
    }

    /// `12 %`, or `< 1 %` for a Mac that barely used its battery.
    static func perHour(_ drain: Double) -> String {
        drain < 0.01 ? "< " + BatteryAdvice.percent(0.01) : BatteryAdvice.percent(drain)
    }

    /// `6 h 20 min`, `2 d 4 h`: two units at most.
    static func duration(_ seconds: TimeInterval) -> String {
        let minutes = max(0, (seconds / 60).rounded())
        let allowed: Set<Duration.UnitsFormatStyle.Unit> = minutes >= 24 * 60 ? [.days, .hours] : [.hours, .minutes]
        return Duration.seconds(minutes * 60).formatted(.units(allowed: allowed, width: .abbreviated, maximumUnitCount: 2))
    }
}
