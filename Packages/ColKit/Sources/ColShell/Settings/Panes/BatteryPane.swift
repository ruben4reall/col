import AppKit
import ColCore
import SwiftUI

/// Settings, Battery: the charge limit macOS applies, set from Col; the advice that applies now, each with what to do;
/// power now and the apps using it; the last week in figures; the battery's health and the adapter.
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
            nowSection
            weekSection
            healthSection
        }
        .onAppear {
            battery.refreshDetails()
            battery.watch()
        }
        .onDisappear { battery.unwatch() }
    }

    @ViewBuilder private var nowSection: some View {
        let power = battery.power
        if !power.isEmpty || !battery.apps.isEmpty {
            Section {
                if let watts = power.system {
                    LabeledContent { Text(verbatim: BatteryAdvice.watts(watts)) } label: { Text("Your Mac uses", bundle: .module) }
                }
                if let watts = power.adapter {
                    LabeledContent { Text(verbatim: BatteryAdvice.watts(watts)) } label: { Text("The adapter gives", bundle: .module) }
                }
                ForEach(battery.apps.prefix(5)) { app in
                    AppEnergyRow(app: app)
                }
            } header: {
                Text("Now", bundle: .module)
            } footer: {
                Text("The battery measures your Mac's power about once a minute. Each app's figure is the energy macOS counted for its processes over the last few seconds.", bundle: .module)
            }
        }
    }

    @ViewBuilder private var weekSection: some View {
        let week = battery.week
        if week.span >= 3600 {
            Section {
                BatteryWeekFacts(week: week, limitIsOn: battery.limitIsOn)
            } header: {
                Text("Last 7 days", bundle: .module)
            }
        }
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
                    if let design = battery.health.designCycles {
                        Text("\(cycles) of \(design)", bundle: .module)
                    } else {
                        Text(verbatim: cycles.formatted())
                    }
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
        IconRow(symbol: advice.symbol, tint: advice.tint, title: advice.title, detail: advice.detail) {
            if let action = advice.actionTitle, battery.canAct(on: advice) {
                Button { battery.act(on: advice) } label: { action }
            }
        }
    }
}
