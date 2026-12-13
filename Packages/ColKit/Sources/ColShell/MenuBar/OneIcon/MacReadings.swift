import AppKit
import ColCore
import Observation

/// Everything the one icon can say about the Mac. The battery, the volume, the Wi-Fi and Bluetooth tell when they change;
/// the network's traffic, the memory, the processor and the disk are sampled, only while one of them shows, and the less
/// often the less it is looked at.
@MainActor
@Observable
final class MacReadings {
    private(set) var values: [MacReading: ReadingValue] = [:]

    // What the panel's pages add.
    private(set) var processorHistory: [Double] = []
    private(set) var downloadHistory: [Double] = []
    private(set) var uploadHistory: [Double] = []
    private(set) var download = 0.0
    private(set) var upload = 0.0
    private(set) var memory = SystemStatsModel.Memory()
    private(set) var swapUsed = 0.0
    private(set) var loads: [Double] = []
    private(set) var thermalState = ProcessInfo.ThermalState.nominal
    private(set) var volumes: [Volume] = []
    private(set) var outputs: [AudioMonitor.Device] = []
    private(set) var outputID: UInt32?
    private(set) var level: Double?
    private(set) var isMuted = false
    private(set) var isLowPower = ProcessInfo.processInfo.isLowPowerModeEnabled

    struct Volume: Identifiable, Equatable, Sendable {
        var id: URL
        var name: String
        var free: Double
        var total: Double
        var isInternal: Bool
        var used: Double { total > 0 ? min(1, max(0, 1 - free / total)) : 0 }
    }

    let wifi = WiFiReader()
    let bluetooth = BluetoothReader()
    let memoryTotal = Double(ProcessInfo.processInfo.physicalMemory)
    /// A value changed.
    @ObservationIgnored var onChange: (() -> Void)?

    @ObservationIgnored private(set) var system: SystemActivities?
    @ObservationIgnored private var needed: Set<MacReading> = []
    @ObservationIgnored private var isWatched = false
    @ObservationIgnored private var timer: Timer?
    @ObservationIgnored private var ticks: [[UInt64]] = []
    @ObservationIgnored private var ticksAt = Date.distantPast
    @ObservationIgnored private var bytes: (in: UInt64, out: UInt64, at: Date)?
    @ObservationIgnored private var diskReadAt = Date.distantPast
    @ObservationIgnored private var powerObserver: NSObjectProtocol?
    @ObservationIgnored private var isDemo = false
    private static let historyLength = 60

    subscript(_ reading: MacReading) -> ReadingValue { values[reading] ?? ReadingValue() }

    // MARK: Needs

    func start(system: SystemActivities) {
        guard self.system == nil else { return }
        self.system = system
        system.audio.onAnyChange = { [weak self] in self?.readSound() }
        system.power.onAnyChange = { [weak self] in self?.readBattery() }
        wifi.onChange = { [weak self] in self?.readWiFi() }
        bluetooth.onChange = { [weak self] in self?.readBluetooth() }
        powerObserver = NotificationCenter.default.addObserver(forName: .NSProcessInfoPowerStateDidChange, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated {
                self?.isLowPower = ProcessInfo.processInfo.isLowPowerModeEnabled
                self?.readBattery()
            }
        }
        readBattery()
        readSound()
    }

    func stop() {
        need([], watched: false)
        wifi.stop()
        bluetooth.stop()
        system?.audio.onAnyChange = nil
        system?.power.onAnyChange = nil
        system = nil
        if let powerObserver { NotificationCenter.default.removeObserver(powerObserver) }
        powerObserver = nil
        if !isDemo { values = [:] }
    }

    /// Reads what `readings` need and nothing else; `watched` while the person is looking, the icon unfolded or the panel
    /// open: then every second.
    func need(_ readings: Set<MacReading>, watched: Bool) {
        guard !isDemo else { return }
        let grew = !readings.isSubset(of: needed)
        needed = readings
        isWatched = watched
        if readings.contains(.wifi) || readings.contains(.network) { wifi.start() } else { wifi.stop() }
        if readings.contains(.bluetooth) { bluetooth.start() } else { bluetooth.stop() }
        readWiFi()
        readBluetooth()
        schedule()
        if grew || watched { sample() }
    }

    /// How often to sample: as often as the quickest reading on show deserves.
    nonisolated static func interval(for readings: Set<MacReading>, watched: Bool) -> TimeInterval? {
        guard readings.contains(where: \.isSampled) else { return nil }
        if watched { return 1 }
        if readings.contains(.network) || readings.contains(.processor) { return 3 }
        return readings.contains(.memory) ? 10 : 60
    }

    private func schedule() {
        let interval = Self.interval(for: needed, watched: isWatched)
        guard interval != timer?.timeInterval else { return }
        timer?.invalidate()
        timer = nil
        guard let interval else {
            ticks = []
            bytes = nil
            return
        }
        let timer = Timer(timeInterval: interval, repeats: true) { [weak self] _ in MainActor.assumeIsolated { self?.sample() } }
        timer.tolerance = interval * 0.2
        RunLoop.main.add(timer, forMode: .common)
        self.timer = timer
    }

    private func set(_ reading: MacReading, _ value: ReadingValue) {
        guard values[reading] != value else { return }
        values[reading] = value
        onChange?()
    }

    nonisolated static func percent(_ value: Double) -> String { value.formatted(.percent.precision(.fractionLength(0))) }
    nonisolated static func figure(_ value: Double) -> String { "\(Int((min(max(value, 0), 1) * 100).rounded()))" }

    // MARK: What tells by itself

    private func readBattery() {
        guard !isDemo else { return }
        guard let state = system?.power.state else {
            return set(.battery, ReadingValue(text: String(localized: "No battery", bundle: .module), isOff: true))
        }
        set(.battery, ReadingValue(
            fraction: state.level, figure: Self.figure(state.level), text: Self.percent(state.level),
            isPlugged: state.onAdapter, isLowPower: isLowPower))
    }

    private func readSound() {
        guard !isDemo, let audio = system?.audio else { return }
        let volume = audio.currentVolume()
        level = volume?.0
        isMuted = volume?.1 ?? false
        outputID = audio.output?.id
        if isWatched { outputs = audio.outputDevices() }
        guard let volume, audio.canSetVolume else {
            return set(.volume, ReadingValue(text: audio.output?.name ?? ""))
        }
        let isOff = volume.1 || volume.0 <= 0.001
        set(.volume, ReadingValue(
            fraction: volume.0, figure: Self.figure(volume.0),
            text: isOff ? String(localized: "Muted", bundle: .module) : Self.percent(volume.0), isOff: isOff))
    }

    private func readWiFi() {
        guard !isDemo, wifi.isRunning else { return }
        let status = wifi.status
        let strength = status.isJoined ? OneIconMath.strength(rssi: status.rssi) : nil
        let text = !status.isOn ? (wifi.way == .cable ? String(localized: "Ethernet", bundle: .module) : String(localized: "Off", bundle: .module))
            : !status.isJoined ? String(localized: "Not connected", bundle: .module)
            : status.name ?? String(localized: "Connected", bundle: .module)
        set(.wifi, ReadingValue(fraction: strength, figure: strength.map(Self.figure), text: text, isOff: !status.isJoined))
    }

    private func readBluetooth() {
        guard !isDemo else { return }
        guard bluetooth.isRunning else {
            return set(.bluetooth, ReadingValue(text: String(localized: "Not allowed", bundle: .module), isOff: true))
        }
        let connected = bluetooth.connected
        let lowest = connected.compactMap(\.percent).min().map { Double($0) / 100 }
        let text = !bluetooth.isOn ? String(localized: "Off", bundle: .module)
            : connected.count == 1 ? (lowest.map(Self.percent) ?? SystemGlyphs.shortDeviceName(connected[0].name))
            : connected.isEmpty ? String(localized: "No device", bundle: .module)
            : String(localized: "\(connected.count) devices", bundle: .module)
        set(.bluetooth, ReadingValue(
            fraction: lowest, dots: min(4, connected.count), figure: lowest.map(Self.figure), text: text, isOff: !bluetooth.isOn || connected.isEmpty))
    }

    // MARK: What is sampled

    private func sample() {
        guard !isDemo else { return }
        if needed.contains(.processor) { sampleProcessor() }
        if needed.contains(.memory) { sampleMemory() }
        if needed.contains(.network) { sampleNetwork() }
        if needed.contains(.disk) { sampleDisks() }
    }

    private func sampleProcessor() {
        // The icon unfolding or folding asks at once: over a few milliseconds, the ticks would say anything.
        let date = Date()
        if !ticks.isEmpty, (0..<0.5).contains(date.timeIntervalSince(ticksAt)) { return }
        ticksAt = date
        let now = SystemStatsModel.cpuTicks()
        defer { ticks = now }
        guard !ticks.isEmpty else { return }
        let usage = SystemMath.cpuUsage(previous: ticks, current: now)
        if isWatched {
            Self.append(usage, to: &processorHistory)
            var averages = [0.0, 0, 0]
            loads = getloadavg(&averages, 3) == 3 ? averages : []
            thermalState = ProcessInfo.processInfo.thermalState
        }
        set(.processor, ReadingValue(fraction: usage, figure: Self.figure(usage), text: Self.percent(usage)))
    }

    private func sampleMemory() {
        guard let memory = SystemStatsModel.memory(), memoryTotal > 0 else { return }
        if isWatched {
            self.memory = memory
            swapUsed = Self.swap()
        }
        let used = min(1, memory.used / memoryTotal)
        set(.memory, ReadingValue(fraction: used, figure: Self.figure(used), text: Self.percent(used)))
    }

    private func sampleNetwork() {
        let counters = SystemStatsModel.networkBytes()
        let date = Date()
        defer { bytes = (counters.in, counters.out, date) }
        // After a long gap, as when the Mac slept, the first reading only starts the count.
        guard let previous = bytes, case let seconds = date.timeIntervalSince(previous.at), seconds > 0.2, seconds < 15 else { return }
        let down = SystemMath.rate(from: previous.in, to: counters.in, over: seconds)
        let up = SystemMath.rate(from: previous.out, to: counters.out, over: seconds)
        if isWatched {
            download = down
            upload = up
            Self.append(down, to: &downloadHistory)
            Self.append(up, to: &uploadHistory)
        }
        let rate = max(down, up)
        set(.network, ReadingValue(
            fraction: OneIconMath.fraction(forRate: rate), dots: OneIconMath.dots(forRate: rate), figure: OneIconMath.shortRate(rate),
            text: SystemMath.formatRate(rate)))
    }

    private func sampleDisks() {
        guard Date().timeIntervalSince(diskReadAt) > 25 else { return }
        diskReadAt = Date()
        Task.detached(priority: .utility) { [weak self] in
            let volumes = Self.mounted()
            await self?.show(volumes)
        }
    }

    private func show(_ volumes: [Volume]) {
        self.volumes = volumes
        guard !isDemo, let first = volumes.first else { return }
        set(.disk, ReadingValue(fraction: first.used, figure: Self.figure(first.used), text: SystemMath.formatBytes(first.free)))
    }

    /// The disks the Finder shows, the Mac's own first; free space counts what macOS can clear on demand, as the Finder does.
    nonisolated static func mounted() -> [Volume] {
        let keys: Set<URLResourceKey> = [.volumeLocalizedNameKey, .volumeAvailableCapacityKey, .volumeTotalCapacityKey, .volumeIsInternalKey,
                                         .volumeIsBrowsableKey]
        return (FileManager.default.mountedVolumeURLs(includingResourceValuesForKeys: Array(keys), options: .skipHiddenVolumes) ?? [])
            .compactMap { url -> Volume? in
                guard let values = try? url.resourceValues(forKeys: keys), values.volumeIsBrowsable ?? true,
                      let total = values.volumeTotalCapacity, total > 0 else { return nil }
                let isInternal = values.volumeIsInternal ?? false
                // What macOS can clear is asked of the Mac's own disks only: the others have nothing to say about it, and a
                // disk image answers with an error.
                let important = isInternal
                    ? (try? url.resourceValues(forKeys: [.volumeAvailableCapacityForImportantUsageKey]))?.volumeAvailableCapacityForImportantUsage : nil
                let free = important.map(Double.init).flatMap { $0 > 0 ? $0 : nil } ?? Double(values.volumeAvailableCapacity ?? 0)
                return Volume(id: url, name: values.volumeLocalizedName ?? url.lastPathComponent, free: free, total: Double(total),
                              isInternal: isInternal)
            }
            .sorted { ($0.id.path == "/" ? 0 : 1, $0.name) < ($1.id.path == "/" ? 0 : 1, $1.name) }
    }

    private static func append(_ value: Double, to history: inout [Double]) {
        history.append(value)
        if history.count > historyLength { history.removeFirst(history.count - historyLength) }
    }

    private static func swap() -> Double {
        var usage = xsw_usage()
        var size = MemoryLayout<xsw_usage>.size
        return sysctlbyname("vm.swapusage", &usage, &size, nil, 0) == 0 ? Double(usage.xsu_used) : 0
    }

    /// Since the Mac started, the time it slept included.
    static var uptime: TimeInterval {
        var boot = timeval()
        var size = MemoryLayout<timeval>.size
        guard sysctlbyname("kern.boottime", &boot, &size, nil, 0) == 0, boot.tv_sec > 0 else { return ProcessInfo.processInfo.systemUptime }
        return Date().timeIntervalSince1970 - Double(boot.tv_sec)
    }

    // MARK: Changing the sound

    func setLevel(_ level: Double) {
        system?.audio.setVolume(level)
        self.level = level
    }

    func toggleMute() { system?.audio.setMuted(!isMuted) }

    func choose(_ output: AudioMonitor.Device) {
        system?.audio.setOutput(output.id)
        outputID = output.id
    }

    // MARK: Pictures

    #if DEBUG
    /// Fixed values, for pictures and for tests: nothing is read from this Mac.
    func showDemo(battery: Double = 0.82, charging: Bool = true) {
        isDemo = true
        values = [
            .battery: ReadingValue(fraction: battery, figure: Self.figure(battery), text: Self.percent(battery), isPlugged: charging),
            .wifi: ReadingValue(fraction: 0.9, figure: "90", text: "Atelier"),
            .bluetooth: ReadingValue(fraction: 0.64, dots: 2, figure: "64", text: String(localized: "\(2) devices", bundle: .module)),
            .volume: ReadingValue(fraction: 0.7, figure: "70", text: Self.percent(0.7)),
            .network: ReadingValue(fraction: 0.55, dots: 2, figure: "340K", text: SystemMath.formatRate(340_000)),
            .memory: ReadingValue(fraction: 0.48, figure: "48", text: Self.percent(0.48)),
            .processor: ReadingValue(fraction: 0.23, figure: "23", text: Self.percent(0.23)),
            .disk: ReadingValue(fraction: 0.61, figure: "61", text: SystemMath.formatBytes(389e9)),
        ]
        func wave(_ scale: Double, _ phase: Double) -> [Double] {
            (0..<60).map { step in
                let x = Double(step) / 60
                return scale * max(0.03, 0.35 + 0.3 * sin(x * 9 + phase) + 0.22 * sin(x * 23 + phase * 2) + 0.1 * sin(x * 51))
            }
        }
        processorHistory = wave(0.5, 0.4)
        downloadHistory = wave(900_000, 1.1)
        uploadHistory = wave(220_000, 3.2)
        download = 340_000
        upload = 62_000
        memory = SystemStatsModel.Memory(app: 7.1e9, wired: 2.4e9, compressed: 1.9e9, cached: 5.2e9)
        loads = [2.14, 2.41, 2.63]
        volumes = [
            Volume(id: URL(fileURLWithPath: "/"), name: "Macintosh HD", free: 389e9, total: 994e9, isInternal: true),
            Volume(id: URL(fileURLWithPath: "/Volumes/Sauvegarde"), name: "Sauvegarde", free: 1.2e12, total: 2e12, isInternal: false),
        ]
        level = 0.7
        outputs = [
            AudioMonitor.Device(id: 1, name: "MacBook Pro", transport: .builtIn),
            AudioMonitor.Device(id: 2, name: "AirPods Pro", transport: .bluetooth),
            AudioMonitor.Device(id: 3, name: "HomePod", transport: .airPlay),
        ]
        outputID = 2
        wifi.showDemo(.init(exists: true, isOn: true, isJoined: true, name: "Atelier", rssi: -52, rate: 1200, channel: "36 (5 GHz)"),
                      way: .wifi, address: "192.168.1.24", spots: [
                          .init(name: "Atelier", rssi: -52, isSecure: true, isKnown: true),
                          .init(name: "Atelier invités", rssi: -58, isSecure: true, isKnown: true),
                          .init(name: "Café du Marché", rssi: -71, isSecure: false, isKnown: false),
                          .init(name: "Voisins", rssi: -82, isSecure: true, isKnown: false),
                      ])
        bluetooth.showDemo([
            .init(id: "1", name: "AirPods Pro", symbol: "airpodspro", isConnected: true, percent: 64, detail: "G 64%  D 71%  Étui 88%"),
            .init(id: "2", name: "Magic Keyboard", symbol: "keyboard.fill", isConnected: true, percent: 82),
            .init(id: "3", name: "Magic Mouse", symbol: "magicmouse.fill", isConnected: false),
        ])
        onChange?()
    }
    #endif
}
