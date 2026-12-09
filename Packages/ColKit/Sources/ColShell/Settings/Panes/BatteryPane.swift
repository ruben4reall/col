import AppKit
import ColCore
import SwiftUI

/// Settings, Battery: the charge limit macOS applies, set from Col; the battery's health and the adapter; the advice
/// that applies now, each with what to do.
struct BatteryPane: View {
    @State private var battery = BatteryCareModel.shared

    var body: some View {
        PaneScaffold(pane: .battery) {
            limitSection
            if !battery.advice.isEmpty {
                Section {
                    ForEach(Array(battery.advice.enumerated()), id: \.offset) { _, advice in
                        AdviceRow(advice: advice, battery: battery)
                    }
                } header: {
                    Text("Advice", bundle: .module)
                }
            }
            healthSection
        }
        .onAppear { battery.refreshDetails() }
    }

    @ViewBuilder private var limitSection: some View {
        Section {
            if battery.choices.isEmpty {
                IconRow(symbol: "powerplug.fill", tint: .green, title: Text("Charge limit", bundle: .module),
                        detail: Text("Needs macOS 26.4 or later on a Mac with Apple silicon.", bundle: .module)) {
                    EmptyView()
                }
            } else {
                IconRow(symbol: "powerplug.fill", tint: .green, title: Text("Charge limit", bundle: .module),
                        detail: Text("The battery stops at the limit and the adapter runs the Mac. 80 % suits a Mac that stays plugged in.", bundle: .module)) {
                    Picker(selection: Binding(get: { battery.limit ?? 100 }, set: { battery.setLimit($0) })) {
                        ForEach(battery.choices, id: \.self) { choice in
                            if choice >= 100 {
                                Text("No limit", bundle: .module).tag(choice)
                            } else {
                                Text(verbatim: (Double(choice) / 100).formatted(.percent.precision(.fractionLength(0)))).tag(choice)
                            }
                        }
                    } label: {
                        EmptyView()
                    }
                    .pickerStyle(.segmented)
                    .labelsHidden()
                    .fixedSize()
                }
                if battery.limitIsOn {
                    IconRow(symbol: "bolt.fill", tint: .orange, title: Text("Charge to Full Now", bundle: .module),
                            detail: Text("For a day away from a plug: this charge goes to 100 %, the next ones stop at the limit again.", bundle: .module)) {
                        Button { battery.chargeToFullOnce() } label: {
                            if battery.chargingToFull {
                                Text("Charging…", bundle: .module)
                            } else {
                                Text("Charge to Full", bundle: .module)
                            }
                        }
                        .disabled(battery.chargingToFull)
                    }
                }
            }
        } footer: {
            if !battery.choices.isEmpty {
                Text("Col sets the limit of macOS itself, the one in System Settings, Battery: it needs no helper, keeps working when Col quits, and macOS still charges to 100 % now and then to keep its estimates right.", bundle: .module)
            }
        }
    }

    private var healthSection: some View {
        Section {
            if let capacity = battery.health.capacity {
                LabeledContent {
                    Text(verbatim: capacity.formatted(.percent.precision(.fractionLength(0))))
                } label: {
                    Text("Maximum capacity", bundle: .module)
                }
            }
            if let cycles = battery.health.cycleCount {
                LabeledContent {
                    Text(verbatim: cycles.formatted())
                } label: {
                    Text("Charge cycles", bundle: .module)
                }
            }
            if let celsius = battery.health.temperature {
                LabeledContent {
                    Text(verbatim: Measurement(value: celsius, unit: UnitTemperature.celsius)
                        .formatted(.measurement(width: .abbreviated, numberFormatStyle: .number.precision(.fractionLength(0)))))
                } label: {
                    Text("Temperature", bundle: .module)
                }
            }
            if let watts = battery.health.adapterWatts {
                LabeledContent {
                    Text(verbatim: "\(watts) W")
                } label: {
                    Text("Power adapter", bundle: .module)
                }
            }
            if let optimized = battery.optimizedCharging {
                LabeledContent {
                    if optimized { Text("On", bundle: .module) } else { Text("Off", bundle: .module) }
                } label: {
                    Text("Optimized Battery Charging", bundle: .module)
                }
            }
        } header: {
            Text("Health", bundle: .module)
        } footer: {
            Button {
                if let url = URL(string: "x-apple.systempreferences:com.apple.Battery-Settings.extension") { NSWorkspace.shared.open(url) }
            } label: {
                Text("Open Battery Settings…", bundle: .module)
            }
            .buttonStyle(.link)
        }
    }
}

/// One piece of advice, with what to do about it.
private struct AdviceRow: View {
    let advice: BatteryAdvice
    let battery: BatteryCareModel

    var body: some View {
        switch advice {
        case .setLimit:
            IconRow(symbol: "powerplug.fill", tint: .green, title: Text("Your Mac stays plugged in", bundle: .module),
                    detail: Text("It was on its adapter most of the last three days. A limit of 80 % keeps the battery from sitting full, which ages it.", bundle: .module)) {
                if battery.choices.contains(80) {
                    Button { battery.setLimit(80) } label: { Text("Limit to 80 %", bundle: .module) }
                }
            }
        case .hot(let celsius):
            IconRow(symbol: "thermometer.high", tint: .orange,
                    title: Text("The battery is warm (\(Measurement(value: celsius, unit: UnitTemperature.celsius).formatted(.measurement(width: .abbreviated, numberFormatStyle: .number.precision(.fractionLength(0))))))", bundle: .module),
                    detail: Text("Heat ages a battery. Keep the Mac out of the sun and its vents clear; macOS pauses charging on its own when it gets too hot.", bundle: .module)) {
                EmptyView()
            }
        case .weakCharger(let watts):
            IconRow(symbol: "bolt.trianglebadge.exclamationmark.fill", tint: .orange,
                    title: watts.map { Text("Slow charger (\($0) W)", bundle: .module) } ?? Text("The charger cannot keep up", bundle: .module),
                    detail: Text("This adapter may give less than your Mac uses at work: it charges slowly, or the level falls while plugged in. Use the adapter that came with the Mac, or one at least as strong.", bundle: .module)) {
                EmptyView()
            }
        }
    }
}
