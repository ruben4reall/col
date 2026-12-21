import AppKit
import ColCore
import SwiftUI

/// A reading's page: its name and what it says now, then everything worth knowing about it, and the way to the
/// system's own settings.
struct OneIconPage: View {
    let reading: MacReading
    let icon: OneIcon
    let model: OneIconPanelModel

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) {
                Button { model.show(nil) } label: {
                    Image(systemName: "chevron.backward")
                        .font(.system(size: 12, weight: .semibold))
                        .frame(width: 24, height: 24)
                        .background(Circle().fill(Color.primary.opacity(0.08)))
                        .contentShape(Circle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(Text("Back", bundle: .module))
                Text(reading.title).font(.system(size: 14, weight: .semibold))
                Spacer(minLength: 8)
                accessory
            }
            page
        }
        .padding(14)
    }

    @ViewBuilder private var accessory: some View {
        if reading == .wifi, icon.readings.wifi.status.exists {
            Toggle(isOn: Binding(get: { icon.readings.wifi.status.isOn }, set: { icon.readings.wifi.setOn($0) })) { Text("Wi-Fi", bundle: .module) }
                .toggleStyle(.switch)
                .labelsHidden()
                .controlSize(.small)
        } else {
            Text(icon.readings[reading].text)
                .foregroundStyle(.secondary)
                .monospacedDigit()
                .lineLimit(1)
        }
    }

    @ViewBuilder private var page: some View {
        switch reading {
        case .battery: BatteryPage(readings: icon.readings)
        case .wifi: WiFiPage(wifi: icon.readings.wifi)
        case .bluetooth: BluetoothPage(icon: icon)
        case .volume: VolumePage(readings: icon.readings)
        case .network: NetworkPage(readings: icon.readings)
        case .memory: MemoryPage(readings: icon.readings)
        case .processor: ProcessorPage(readings: icon.readings)
        case .disk: DiskPage(readings: icon.readings, close: model.close)
        }
    }
}

// MARK: Pieces

private struct Heading: View {
    let title: LocalizedStringKey
    init(_ title: LocalizedStringKey) { self.title = title }

    var body: some View {
        Text(title, bundle: .module)
            .font(.system(size: 11, weight: .semibold))
            .foregroundStyle(.secondary)
            .accessibilityAddTraits(.isHeader)
    }
}

private struct Fact: View {
    let name: LocalizedStringKey
    let value: String
    var mark: Color?

    init(_ name: LocalizedStringKey, _ value: String, mark: Color? = nil) {
        self.name = name
        self.value = value
        self.mark = mark
    }

    var body: some View {
        HStack(spacing: 7) {
            if let mark { Circle().fill(mark).frame(width: 8, height: 8) }
            Text(name, bundle: .module)
            Spacer(minLength: 10)
            Text(value)
                .foregroundStyle(.secondary)
                .monospacedDigit()
                .lineLimit(1)
                .textSelection(.enabled)
        }
        .accessibilityElement(children: .combine)
    }
}

private struct Rule: View {
    var body: some View { Rectangle().fill(Color.primary.opacity(0.1)).frame(height: 1) }
}

/// The way to macOS's own settings, or to one of its apps.
private struct SystemLink: View {
    let title: LocalizedStringKey
    let address: String

    var body: some View {
        Button {
            if address.hasPrefix("/") {
                NSWorkspace.shared.openApplication(at: URL(fileURLWithPath: address), configuration: .init())
            } else if let url = URL(string: "x-apple.systempreferences:" + address) {
                NSWorkspace.shared.open(url)
            }
        } label: {
            Text(title, bundle: .module)
        }
        .buttonStyle(.link)
        .font(.system(size: 12))
    }
}

private struct Note: View {
    let text: LocalizedStringKey
    init(_ text: LocalizedStringKey) { self.text = text }

    var body: some View {
        Text(text, bundle: .module)
            .font(.system(size: 11.5))
            .foregroundStyle(.secondary)
            .fixedSize(horizontal: false, vertical: true)
    }
}

/// The charts' colours, in a fixed order, each with its step for light and for dark: told apart by every eye, and always
/// beside a name and a figure.
enum ChartInk {
    static let first = dynamic(light: 0x257DE0, dark: 0x338CED)
    static let second = dynamic(light: 0xF47230, dark: 0xE76624)
    static let third = dynamic(light: 0x00B894, dark: 0x00A888)

    private static func dynamic(light: Int, dark: Int) -> Color {
        func colour(_ value: Int) -> NSColor {
            NSColor(srgbRed: Double(value >> 16 & 0xFF) / 255, green: Double(value >> 8 & 0xFF) / 255, blue: Double(value & 0xFF) / 255, alpha: 1)
        }
        return Color(nsColor: NSColor(name: nil) { $0.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua ? colour(dark) : colour(light) })
    }
}

/// The last minute as lines, on one scale: the newest on the right. Under the pointer, the values at that second.
private struct MinuteChart: View {
    struct Series { var values: [Double]; var ink: Color }
    let series: [Series]
    /// The top of the scale, at least.
    let floor: Double
    let format: (Double) -> String
    @State private var pointer: CGFloat?
    nonisolated private static let length = 60

    private var top: Double { max(floor, (series.flatMap(\.values).max() ?? 0) * 1.1) }

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            GeometryReader { geometry in
                let size = geometry.size
                ZStack(alignment: .topLeading) {
                    ForEach([0.0, 0.5, 1], id: \.self) { line in
                        Rectangle()
                            .fill(Color.primary.opacity(line == 1 ? 0.18 : 0.07))
                            .frame(height: 1)
                            .offset(y: (size.height - 1) * line)
                    }
                    if series.count == 1 {
                        path(series[0].values, in: size, closed: true).fill(series[0].ink.opacity(0.14))
                    }
                    ForEach(series.indices, id: \.self) { index in
                        path(series[index].values, in: size, closed: false)
                            .stroke(series[index].ink, style: StrokeStyle(lineWidth: 2, lineCap: .round, lineJoin: .round))
                    }
                    if let second = second(in: size) {
                        Rectangle()
                            .fill(Color.primary.opacity(0.35))
                            .frame(width: 1, height: size.height)
                            .offset(x: x(second, in: size))
                    }
                }
                .contentShape(Rectangle())
                .onContinuousHover { phase in
                    if case .active(let place) = phase { pointer = place.x } else { pointer = nil }
                }
                .overlay(alignment: .topLeading) {
                    if let second = second(in: size) { reading(at: second, in: size) }
                }
            }
            .frame(height: 64)
            HStack {
                Text("1 min ago", bundle: .module)
                Spacer()
                Text("Now", bundle: .module)
            }
            .font(.system(size: 10))
            .foregroundStyle(.tertiary)
        }
        .accessibilityHidden(true)
    }

    /// The sample under the pointer, counted from the newest: 0 is now.
    private func second(in size: CGSize) -> Int? {
        guard let pointer, let count = series.first?.values.count, count > 0 else { return nil }
        let second = Int(((size.width - pointer) / size.width * CGFloat(Self.length - 1)).rounded())
        return min(max(second, 0), count - 1)
    }

    private func reading(at second: Int, in size: CGSize) -> some View {
        HStack(spacing: 6) {
            ForEach(series.indices, id: \.self) { index in
                let values = series[index].values
                HStack(spacing: 3) {
                    if series.count > 1 { Circle().fill(series[index].ink).frame(width: 6, height: 6) }
                    Text(values.count > second ? format(values[values.count - 1 - second]) : "")
                }
            }
        }
        .font(.system(size: 10.5, weight: .medium).monospacedDigit())
        .padding(.horizontal, 6)
        .padding(.vertical, 3)
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 6, style: .continuous))
        .fixedSize()
        .alignmentGuide(.leading) { box in -min(max(x(second, in: size) - box.width / 2, 0), size.width - box.width) }
        .allowsHitTesting(false)
    }

    nonisolated private func x(_ second: Int, in size: CGSize) -> CGFloat { size.width * (1 - CGFloat(second) / CGFloat(Self.length - 1)) }

    private func path(_ values: [Double], in size: CGSize, closed: Bool) -> Path {
        Path { path in
            guard values.count > 1 else { return }
            let points = values.suffix(Self.length).reversed().enumerated().map { second, value in
                CGPoint(x: x(second, in: size), y: (size.height - 1) * (1 - min(1, value / top)))
            }
            path.addLines(points)
            guard closed, let first = points.first, let last = points.last else { return }
            path.addLine(to: CGPoint(x: last.x, y: size.height))
            path.addLine(to: CGPoint(x: first.x, y: size.height))
            path.closeSubpath()
        }
    }
}

// MARK: Battery

private struct BatteryPage: View {
    let readings: MacReadings
    @State private var battery = BatteryCareModel.shared

    var body: some View {
        let value = readings[.battery]
        Group {
            if value.fraction == nil {
                Note("This Mac has no battery.")
            } else {
                VStack(alignment: .leading, spacing: 7) {
                    HStack(spacing: 7) {
                        Text("Power source", bundle: .module)
                        Spacer(minLength: 10)
                        Group {
                            if value.isPlugged { Text("Power adapter", bundle: .module) } else { Text("Battery", bundle: .module) }
                        }
                        .foregroundStyle(.secondary)
                    }
                    if let minutes = battery.minutesLeft {
                        Fact(value.isPlugged ? "Until full" : "Time left", OneIconMath.duration(minutes: minutes))
                    }
                    if let watts = battery.power.system { Fact("Your Mac uses", BatteryAdvice.watts(watts)) }
                    if value.isPlugged, let watts = battery.power.adapter { Fact("The adapter gives", BatteryAdvice.watts(watts)) }
                    Fact("Low Power Mode", String(localized: readings.isLowPower ? "On" : "Off", bundle: .module))
                }
                if !battery.choices.isEmpty {
                    Rule()
                    HStack {
                        Text("Charge limit", bundle: .module)
                        Spacer()
                        Picker(selection: Binding(get: { battery.limit ?? 100 }, set: { battery.setLimit($0) })) {
                            ForEach(battery.choices, id: \.self) { choice in
                                if choice >= 100 { Text("No limit", bundle: .module).tag(choice) } else { Text(MacReadings.percent(Double(choice) / 100)).tag(choice) }
                            }
                        } label: {
                            Text("Charge limit", bundle: .module)
                        }
                        .labelsHidden()
                        .fixedSize()
                    }
                }
                let tips = battery.advice
                if !tips.isEmpty {
                    Rule()
                    Heading("Tips")
                    VStack(alignment: .leading, spacing: 9) {
                        ForEach(Array(tips.prefix(3).enumerated()), id: \.offset) { _, advice in
                            BatteryTipRow(advice: advice, battery: battery)
                        }
                    }
                }
                if !battery.apps.isEmpty {
                    Rule()
                    Heading("Apps using energy")
                    VStack(alignment: .leading, spacing: 5) {
                        ForEach(battery.apps.prefix(3)) { app in AppEnergyRow(app: app) }
                    }
                }
                let week = battery.week
                if week.span >= 3600 {
                    Rule()
                    Heading("Last 7 days")
                    VStack(alignment: .leading, spacing: 7) {
                        if week.onBattery >= 60 { Fact("On battery", BatteryWeekFacts.duration(week.onBattery)) }
                        if let drain = week.drainPerHour { Fact("Used per hour on battery", BatteryWeekFacts.perHour(drain)) }
                        if let lasts = week.fullChargeLasts {
                            Fact("A full charge lasts", String(localized: "About \(BatteryWeekFacts.duration(lasts))", bundle: .module))
                        }
                        Fact("Charges", week.charges.formatted())
                        if let lowest = week.lowest { Fact("Lowest level", MacReadings.percent(lowest)) }
                    }
                }
                if battery.health.capacity != nil || battery.health.cycleCount != nil {
                    Rule()
                    Heading("Health")
                    VStack(alignment: .leading, spacing: 7) {
                        if let capacity = battery.health.capacity { Fact("Maximum capacity", MacReadings.percent(capacity)) }
                        if let cycles = battery.health.cycleCount {
                            Fact("Charge cycles", battery.health.designCycles.map { String(localized: "\(cycles) of \($0)", bundle: .module) } ?? cycles.formatted())
                        }
                        if let celsius = battery.health.temperature {
                            Fact("Temperature", Measurement(value: celsius, unit: UnitTemperature.celsius)
                                .formatted(.measurement(width: .abbreviated, numberFormatStyle: .number.precision(.fractionLength(0)))))
                        }
                    }
                }
                Rule()
                SystemLink(title: "Battery Settings…", address: "com.apple.Battery-Settings.extension")
            }
        }
        .onAppear {
            battery.refreshDetails()
            battery.watch()
        }
        .onDisappear { battery.unwatch() }
    }
}

// MARK: Wi-Fi

private struct WiFiPage: View {
    let wifi: WiFiReader
    @State private var password = ""
    @State private var location = LocationAccess.shared

    var body: some View {
        let status = wifi.status
        Group {
            if !status.exists {
                Note("This Mac has no Wi-Fi.")
            } else if !status.isOn {
                Note("Wi-Fi is off.")
            } else {
                if status.isJoined {
                    VStack(alignment: .leading, spacing: 7) {
                        if let name = status.name {
                            HStack(spacing: 7) {
                                Image(systemName: "checkmark").font(.system(size: 11, weight: .semibold)).foregroundStyle(Color.accentColor)
                                Text(name).fontWeight(.medium).lineLimit(1)
                            }
                        }
                        Fact("Signal", "\(MacReadings.percent(OneIconMath.strength(rssi: status.rssi))) (\(status.rssi) dBm)")
                        if let channel = status.channel { Fact("Channel", channel) }
                        Fact("Speed", "\(Int(status.rate)) Mbit/s")
                    }
                }
                Rule()
                HStack {
                    Heading("Networks")
                    Spacer()
                    if wifi.isLooking { ProgressView().controlSize(.mini) }
                }
                networks
            }
            Rule()
            SystemLink(title: "Wi-Fi Settings…", address: "com.apple.wifi-settings-extension")
        }
        .onAppear { if location.isAllowed { wifi.look() } }
        .onChange(of: location.isAllowed) { if location.isAllowed { wifi.refresh(); wifi.look() } }
        .onChange(of: status.isOn) { if status.isOn, location.isAllowed { wifi.look() } }
        .onDisappear { wifi.forgetJoining() }
    }

    @ViewBuilder private var networks: some View {
        if !location.isAllowed, wifi.spots.isEmpty {
            Note("macOS gives the names of Wi-Fi networks only to apps allowed to use your location. Col reads nothing else from it here.")
            Button {
                if location.canAsk { location.request() } else { PermissionCenter.shared.openSettings(for: .location) }
            } label: {
                Text("Allow…", bundle: .module)
            }
            .controlSize(.small)
        } else if wifi.spots.isEmpty {
            if wifi.isLooking { Note("Looking for networks…") } else { Note("No network in range.") }
        } else {
            let list = VStack(spacing: 0) {
                ForEach(wifi.spots) { spot in row(spot) }
            }
            if wifi.spots.count > 6 {
                ScrollView { list }.frame(height: 216)
            } else {
                list
            }
        }
    }

    @ViewBuilder private func row(_ spot: WiFiReader.Spot) -> some View {
        let isCurrent = spot.name == wifi.status.name
        PanelRow(action: isCurrent ? nil : { password = ""; wifi.join(spot) }) {
            Image(systemName: "wifi", variableValue: OneIconMath.strength(rssi: spot.rssi))
                .frame(width: 18)
            Text(spot.name).lineLimit(1)
            Spacer(minLength: 6)
            if wifi.joining == .joining(spot.name) { ProgressView().controlSize(.mini) }
            if spot.isSecure { Image(systemName: "lock.fill").font(.system(size: 10)).foregroundStyle(.secondary) }
            if isCurrent { Image(systemName: "checkmark").font(.system(size: 11, weight: .semibold)).foregroundStyle(Color.accentColor) }
        }
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(isCurrent ? [.isSelected] : .isButton)
        .padding(.horizontal, -8)
        if wifi.joining == .asksPassword(spot.name) || wifi.joining == .refused(spot.name) {
            VStack(alignment: .leading, spacing: 6) {
                HStack(spacing: 6) {
                    SecureField(text: $password) { Text("Password", bundle: .module) }
                        .textFieldStyle(.roundedBorder)
                        .onSubmit { join(spot) }
                    Button { join(spot) } label: { Text("Join", bundle: .module) }
                        .disabled(password.isEmpty)
                }
                .controlSize(.small)
                if wifi.joining == .refused(spot.name) { Note("The network refused this password.") }
            }
            .padding(.bottom, 6)
        } else if wifi.joining == .failed(spot.name) {
            Note("The network did not answer.").padding(.bottom, 6)
        }
    }

    private func join(_ spot: WiFiReader.Spot) {
        guard !password.isEmpty else { return }
        wifi.join(spot, password: password)
        password = ""
    }
}

// MARK: Bluetooth

private struct BluetoothPage: View {
    let icon: OneIcon
    @State private var permissions = PermissionCenter.shared

    var body: some View {
        let bluetooth = icon.readings.bluetooth
        Group {
            if !permissions.isGranted(.bluetooth), bluetooth.devices.isEmpty {
                Note("Col needs to be allowed to use Bluetooth to show your devices and their battery.")
                Button { permissions.request(.bluetooth) } label: { Text("Allow…", bundle: .module) }
                    .controlSize(.small)
            } else if !bluetooth.isOn {
                Note("Bluetooth is off.")
            } else if bluetooth.devices.isEmpty {
                Note("No device is paired with this Mac.")
            } else {
                let connected = bluetooth.connected, others = bluetooth.devices.filter { !$0.isConnected }
                if !connected.isEmpty {
                    Heading("Connected devices")
                    VStack(spacing: 0) { ForEach(connected) { row($0, in: bluetooth) } }
                }
                if !others.isEmpty {
                    if !connected.isEmpty { Rule() }
                    Heading("Click to connect")
                    let list = VStack(spacing: 0) { ForEach(others) { row($0, in: bluetooth) } }
                    if others.count > 5 { ScrollView { list }.frame(height: 180) } else { list }
                }
            }
            Rule()
            SystemLink(title: "Bluetooth Settings…", address: "com.apple.BluetoothSettings")
        }
        .onAppear { bluetooth.refresh() }
        .onChange(of: permissions.bluetooth) { icon.update() }
    }

    private func row(_ device: BluetoothReader.Device, in bluetooth: BluetoothReader) -> some View {
        PanelRow(action: { bluetooth.toggle(device) }) {
            Image(systemName: device.symbol)
                .frame(width: 20)
                .foregroundStyle(device.isConnected ? .primary : .secondary)
            VStack(alignment: .leading, spacing: 1) {
                Text(device.name).lineLimit(1)
                if let detail = device.detail { Text(detail).font(.system(size: 11)).foregroundStyle(.secondary).monospacedDigit() }
            }
            Spacer(minLength: 6)
            if bluetooth.busy.contains(device.id) {
                ProgressView().controlSize(.mini)
            } else if let percent = device.percent {
                Text(BluetoothReader.percent(percent)).monospacedDigit().foregroundStyle(percent <= 20 ? AnyShapeStyle(.red) : AnyShapeStyle(.secondary))
            }
        }
        .padding(.horizontal, -8)
        .help(Text(device.isConnected ? "Click to disconnect" : "Click to connect", bundle: .module))
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isButton)
    }
}

// MARK: Volume

private struct VolumePage: View {
    let readings: MacReadings

    var body: some View {
        Group {
            if readings.level != nil {
                HStack(spacing: 8) {
                    Button { readings.toggleMute() } label: {
                        Image(systemName: SystemGlyphs.volume(level: readings.level ?? 0, muted: readings.isMuted))
                            .frame(width: 22, height: 22)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(Text(readings.isMuted ? "Unmute" : "Mute", bundle: .module))
                    LevelSlider(readings: readings)
                }
            } else {
                Note("This output sets its own volume.")
            }
            if !readings.outputs.isEmpty {
                Rule()
                Heading("Output")
                VStack(spacing: 0) {
                    ForEach(readings.outputs) { output in
                        PanelRow(action: { readings.choose(output) }) {
                            Image(systemName: SystemGlyphs.audioDevice(name: output.name, transport: output.transport)).frame(width: 20)
                            Text(output.name).lineLimit(1)
                            Spacer(minLength: 6)
                            if output.id == readings.outputID { Image(systemName: "checkmark").font(.system(size: 11, weight: .semibold)).foregroundStyle(Color.accentColor) }
                        }
                        .padding(.horizontal, -8)
                        .accessibilityElement(children: .combine)
                        .accessibilityAddTraits(output.id == readings.outputID ? [.isButton, .isSelected] : .isButton)
                    }
                }
            }
            Rule()
            SystemLink(title: "Sound Settings…", address: "com.apple.Sound-Settings.extension")
        }
    }
}

// MARK: Network

private struct NetworkPage: View {
    let readings: MacReadings

    var body: some View {
        Group {
            MinuteChart(series: [.init(values: readings.downloadHistory, ink: ChartInk.first), .init(values: readings.uploadHistory, ink: ChartInk.second)],
                        floor: 20_000) { SystemMath.formatRate($0) }
            VStack(alignment: .leading, spacing: 7) {
                Fact("Download", SystemMath.formatRate(readings.download), mark: ChartInk.first)
                Fact("Upload", SystemMath.formatRate(readings.upload), mark: ChartInk.second)
            }
            Rule()
            VStack(alignment: .leading, spacing: 7) {
                HStack {
                    Text("Connection", bundle: .module)
                    Spacer()
                    way.foregroundStyle(.secondary)
                }
                if let address = readings.wifi.address { Fact("IP address", address) }
            }
            Rule()
            SystemLink(title: "Network Settings…", address: "com.apple.Network-Settings.extension")
        }
    }

    private var way: Text {
        switch readings.wifi.way {
        case .none: Text("None", bundle: .module)
        case .wifi: Text("Wi-Fi", bundle: .module)
        case .cable: Text("Ethernet", bundle: .module)
        case .phone: Text("Personal Hotspot", bundle: .module)
        case .other: Text("Other", bundle: .module)
        }
    }
}

// MARK: Memory

private struct MemoryPage: View {
    let readings: MacReadings

    var body: some View {
        let memory = readings.memory, total = max(readings.memoryTotal, 1)
        Group {
            GeometryReader { geometry in
                HStack(spacing: 2) {
                    ForEach(Array([(memory.app, ChartInk.first), (memory.wired, ChartInk.second), (memory.compressed, ChartInk.third),
                                   (memory.cached, Color.primary.opacity(0.3))].enumerated()), id: \.offset) { _, part in
                        Rectangle().fill(part.1).frame(width: max(0, geometry.size.width * min(1, part.0 / total) - 2))
                    }
                    Spacer(minLength: 0)
                }
                .background(Color.primary.opacity(0.08))
                .clipShape(RoundedRectangle(cornerRadius: 4, style: .continuous))
            }
            .frame(height: 14)
            .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 7) {
                Fact("Apps", SystemMath.formatMemory(memory.app), mark: ChartInk.first)
                Fact("Wired", SystemMath.formatMemory(memory.wired), mark: ChartInk.second)
                Fact("Compressed", SystemMath.formatMemory(memory.compressed), mark: ChartInk.third)
                Fact("Cached files", SystemMath.formatMemory(memory.cached), mark: Color.primary.opacity(0.3))
            }
            Rule()
            VStack(alignment: .leading, spacing: 7) {
                Fact("Memory used", String(localized: "\(SystemMath.formatMemory(memory.used)) of \(SystemMath.formatMemory(total))", bundle: .module))
                if readings.swapUsed > 0 { Fact("Swap used", SystemMath.formatMemory(readings.swapUsed)) }
            }
            Rule()
            SystemLink(title: "Open Activity Monitor", address: "/System/Applications/Utilities/Activity Monitor.app")
        }
    }
}

// MARK: Processor

private struct ProcessorPage: View {
    let readings: MacReadings

    var body: some View {
        Group {
            MinuteChart(series: [.init(values: readings.processorHistory, ink: ChartInk.first)], floor: 1) { MacReadings.percent($0) }
            VStack(alignment: .leading, spacing: 7) {
                if readings.loads.count == 3 {
                    Fact("Load average", readings.loads.map { $0.formatted(.number.precision(.fractionLength(2))) }.joined(separator: "  "))
                }
                HStack {
                    Text("Thermal state", bundle: .module)
                    Spacer()
                    thermal.foregroundStyle(.secondary)
                }
                Fact("Running for", OneIconMath.uptime(seconds: MacReadings.uptime))
            }
            Rule()
            SystemLink(title: "Open Activity Monitor", address: "/System/Applications/Utilities/Activity Monitor.app")
        }
    }

    private var thermal: Text {
        switch readings.thermalState {
        case .fair: Text("Warm", bundle: .module)
        case .serious: Text("Hot: macOS slows down", bundle: .module)
        case .critical: Text("Too hot", bundle: .module)
        default: Text("Normal", bundle: .module)
        }
    }
}

// MARK: Disks

private struct DiskPage: View {
    let readings: MacReadings
    let close: () -> Void

    var body: some View {
        Group {
            VStack(spacing: 2) {
                ForEach(readings.volumes) { volume in
                    PanelRow(action: {
                        NSWorkspace.shared.open(volume.id)
                        close()
                    }) {
                        VStack(alignment: .leading, spacing: 5) {
                            HStack {
                                Label(volume.name, systemImage: volume.isInternal ? "internaldrive" : "externaldrive").lineLimit(1)
                                Spacer(minLength: 8)
                                Text(MacReadings.percent(volume.used)).foregroundStyle(.secondary).monospacedDigit()
                            }
                            GeometryReader { geometry in
                                ZStack(alignment: .leading) {
                                    Capsule().fill(Color.primary.opacity(0.1))
                                    Capsule()
                                        .fill(volume.used >= 0.92 ? Color.red : volume.used >= 0.8 ? .orange : ChartInk.first)
                                        .frame(width: max(5, geometry.size.width * volume.used))
                                }
                            }
                            .frame(height: 5)
                            Text("\(SystemMath.formatBytes(volume.free)) free of \(SystemMath.formatBytes(volume.total))", bundle: .module)
                                .font(.system(size: 11))
                                .foregroundStyle(.secondary)
                        }
                        .padding(.vertical, 3)
                    }
                    .padding(.horizontal, -8)
                    .help(Text("Show in Finder", bundle: .module))
                    .accessibilityElement(children: .combine)
                    .accessibilityAddTraits(.isButton)
                }
            }
            Rule()
            SystemLink(title: "Storage Settings…", address: "com.apple.settings.Storage")
        }
    }
}
