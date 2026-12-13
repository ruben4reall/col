import ColCore
import CoreBluetooth
import Foundation
import IOBluetooth
import Observation

/// The Bluetooth devices paired with the Mac, which are connected, and the battery of those that tell it. Read when one
/// comes or goes and when the panel opens. Nothing of it starts before the person has let Col use Bluetooth.
@MainActor
@Observable
final class BluetoothReader: NSObject {
    struct Device: Identifiable, Equatable {
        var id: String
        var name: String
        var symbol: String
        var isConnected: Bool
        /// The lowest of its batteries, in percent.
        var percent: Int?
        /// "L 80%  R 75%  Case 90%", when there is more than one.
        var detail: String?
    }

    private(set) var devices: [Device] = []
    private(set) var isOn = true
    /// On its way to being connected or let go.
    private(set) var busy: Set<String> = []
    @ObservationIgnored var onChange: (() -> Void)?
    /// A device just connected.
    @ObservationIgnored var onArrival: ((Device) -> Void)?

    @ObservationIgnored private var arrivals: IOBluetoothUserNotification?
    @ObservationIgnored private var departures: [String: IOBluetoothUserNotification] = [:]
    @ObservationIgnored private let accessories = AccessoryBatteries()
    @ObservationIgnored private var pending: Task<Void, Never>?
    @ObservationIgnored private var startedAt = Date.distantPast

    static var isAllowed: Bool { CBCentralManager.authorization == .allowedAlways }
    var isRunning: Bool { arrivals != nil }
    var connected: [Device] { devices.filter(\.isConnected) }

    func start() {
        guard arrivals == nil, Self.isAllowed else { return }
        startedAt = Date()
        arrivals = IOBluetoothDevice.register(forConnectNotifications: self, selector: #selector(arrived(_:device:)))
        accessories.start()
        refresh()
    }

    func stop() {
        pending?.cancel()
        pending = nil
        arrivals?.unregister()
        arrivals = nil
        departures.values.forEach { $0.unregister() }
        departures = [:]
        accessories.stop()
        devices = []
    }

    func refresh() {
        guard isRunning else { return }
        isOn = IOBluetoothHostController.default()?.powerState != kBluetoothHCIPowerStateOFF
        accessories.refresh()
        let paired = IOBluetoothDevice.pairedDevices() as? [IOBluetoothDevice] ?? []
        let devices = paired.compactMap(describe)
            .sorted { ($0.isConnected ? 0 : 1, $0.name.lowercased()) < ($1.isConnected ? 0 : 1, $1.name.lowercased()) }
        guard devices != self.devices else { return }
        self.devices = devices
        onChange?()
    }

    private func describe(_ device: IOBluetoothDevice) -> Device? {
        guard let address = device.addressString, let name = device.name, !name.isEmpty else { return nil }
        var found = Device(id: address, name: name, symbol: Self.symbol(of: device, name: name), isConnected: isOn && device.isConnected())
        guard found.isConnected else { return found }
        if let battery = BluetoothAccessories.battery(of: device) {
            let sides = [(String(localized: "L", bundle: .module), battery.left), (String(localized: "R", bundle: .module), battery.right),
                         (String(localized: "Case", bundle: .module), battery.caseLevel)].compactMap { side in side.1.map { (side.0, $0) } }
            found.percent = [battery.left, battery.right, battery.single].compactMap { $0 }.min() ?? battery.caseLevel
            if sides.count > 1 { found.detail = sides.map { "\($0.0) \(Self.percent($0.1))" }.joined(separator: "  ") }
        } else if let level = accessories.levels.first(where: { $0.name == name || name.contains($0.name) || $0.name.contains(name) }) {
            found.percent = level.percent
        }
        return found
    }

    nonisolated static func percent(_ value: Int) -> String { (Double(value) / 100).formatted(.percent.precision(.fractionLength(0))) }

    private static func symbol(of device: IOBluetoothDevice, name: String) -> String {
        let kind = AccessoryKind(product: name)
        if kind == .headphones { return SystemGlyphs.audioDevice(name: name, transport: .bluetooth) }
        if kind != .other { return kind.symbol }
        switch Int(device.deviceClassMajor) {
        case kBluetoothDeviceClassMajorAudio: return SystemGlyphs.audioDevice(name: name, transport: .bluetooth)
        case kBluetoothDeviceClassMajorPhone: return "iphone"
        case kBluetoothDeviceClassMajorComputer: return "laptopcomputer"
        case kBluetoothDeviceClassMajorPeripheral: return "keyboard.fill"
        case kBluetoothDeviceClassMajorWearable: return "applewatch"
        default: return AccessoryKind.other.symbol
        }
    }

    // MARK: Coming and going

    @objc private func arrived(_ notification: IOBluetoothUserNotification, device: IOBluetoothDevice) {
        let address = device.addressString ?? ""
        departures[address]?.unregister()
        departures[address] = device.register(forDisconnectNotification: self, selector: #selector(left(_:device:)))
        busy.remove(address)
        // Devices already here are told one after the other at the start: they did not just arrive.
        let isNew = Date().timeIntervalSince(startedAt) > 3
        refreshSoon(announcing: isNew ? address : nil)
    }

    @objc private func left(_ notification: IOBluetoothUserNotification, device: IOBluetoothDevice) {
        notification.unregister()
        let address = device.addressString ?? ""
        departures[address] = nil
        busy.remove(address)
        refreshSoon(announcing: nil)
    }

    /// A device tells its battery a moment after it connects.
    private func refreshSoon(announcing address: String?) {
        refresh()
        pending?.cancel()
        pending = Task { [weak self] in
            for (index, delay) in [1.0, 2.5].enumerated() {
                try? await Task.sleep(for: .seconds(delay))
                guard let self, !Task.isCancelled else { return }
                self.refresh()
                if index == 0, let address, let device = self.devices.first(where: { $0.id == address && $0.isConnected }) { self.onArrival?(device) }
            }
        }
    }

    /// Connects a device, or lets it go.
    func toggle(_ device: Device) {
        guard let target = IOBluetoothDevice(addressString: device.id), !busy.contains(device.id) else { return }
        busy.insert(device.id)
        if device.isConnected {
            target.closeConnection()
        } else {
            target.openConnection(self)
        }
        // One out of reach never answers.
        Task { [weak self] in
            try? await Task.sleep(for: .seconds(12))
            self?.busy.remove(device.id)
            self?.refresh()
        }
    }

    @objc func connectionComplete(_ device: IOBluetoothDevice!, status: IOReturn) {
        busy.remove(device?.addressString ?? "")
        refreshSoon(announcing: nil)
    }

    #if DEBUG
    func showDemo(_ devices: [Device]) { self.devices = devices }
    #endif
}
