import CoreWLAN
import Foundation
import Network
import ColCore
import Observation

/// The Wi-Fi and the way out to the network, told by the system as they change; the networks around are looked for only
/// when the Wi-Fi page asks. macOS gives the networks' names to apps allowed to know where the Mac is, and to them
/// only: without it, all the rest still works.
@MainActor
@Observable
final class WiFiReader: NSObject {
    struct Status: Equatable {
        var exists = false
        var isOn = false
        var isJoined = false
        /// Nil when macOS keeps it to itself.
        var name: String?
        var rssi = 0
        /// In megabits per second.
        var rate = 0.0
        var channel: String?
    }

    struct Spot: Identifiable, Equatable, Sendable {
        var name: String
        var rssi: Int
        var isSecure: Bool
        /// Joined before: macOS has its password.
        var isKnown: Bool
        var id: String { name }
    }

    enum Joining: Equatable {
        case idle
        case joining(String)
        case asksPassword(String)
        /// The password was refused, or the network did not answer.
        case refused(String)
        case failed(String)
    }

    /// How the Mac reaches the network.
    enum Way: Equatable { case none, wifi, cable, phone, other }

    private(set) var status = Status()
    private(set) var way = Way.none
    /// The interface the traffic goes through: "en0".
    private(set) var interfaceName: String?
    private(set) var address: String?
    private(set) var spots: [Spot] = []
    private(set) var isLooking = false
    private(set) var joining = Joining.idle
    @ObservationIgnored var onChange: (() -> Void)?

    @ObservationIgnored private var path: NWPathMonitor?
    @ObservationIgnored private var events: WiFiEvents?

    var isRunning: Bool { path != nil }

    func start() {
        guard path == nil else { return }
        let path = NWPathMonitor()
        path.pathUpdateHandler = { [weak self] path in
            let way: Way = path.status != .satisfied ? .none
                : path.usesInterfaceType(.wifi) ? (path.isExpensive ? .phone : .wifi)
                : path.usesInterfaceType(.wiredEthernet) ? .cable : .other
            let name = path.availableInterfaces.first?.name
            MainActor.assumeIsolated { self?.follow(way, through: name) }
        }
        path.start(queue: .main)
        self.path = path
        let events = WiFiEvents { [weak self] in self?.refresh() }
        events.start()
        self.events = events
        refresh()
    }

    func stop() {
        path?.cancel()
        path = nil
        events?.stop()
        events = nil
        spots = []
        joining = .idle
    }

    private func follow(_ way: Way, through name: String?) {
        self.way = way
        interfaceName = way == .none ? nil : name
        address = interfaceName.flatMap(Self.address(of:))
        refresh()
        onChange?()
    }

    func refresh() {
        guard isRunning else { return }
        var status = Status()
        if let interface = CWWiFiClient.shared().interface() {
            status.exists = true
            status.isOn = interface.powerOn()
            status.rssi = interface.rssiValue()
            status.rate = interface.transmitRate()
            status.isJoined = status.isOn && status.rssi != 0 && status.rate > 0
            status.name = status.isJoined ? interface.ssid() : nil
            status.channel = interface.wlanChannel().map(Self.describe)
        }
        address = interfaceName.flatMap(Self.address(of:))
        guard status != self.status else { return }
        self.status = status
        onChange?()
    }

    private static func describe(_ channel: CWChannel) -> String {
        let band = switch channel.channelBand {
        case .band2GHz: "2.4 GHz"
        case .band5GHz: "5 GHz"
        case .band6GHz: "6 GHz"
        default: ""
        }
        return band.isEmpty ? "\(channel.channelNumber)" : "\(channel.channelNumber) (\(band))"
    }

    /// The Mac's own address on an interface, IPv4 if it has one.
    nonisolated static func address(of interface: String) -> String? {
        var pointer: UnsafeMutablePointer<ifaddrs>?
        guard getifaddrs(&pointer) == 0, let first = pointer else { return nil }
        defer { freeifaddrs(pointer) }
        var found: [Int32: String] = [:]
        for entry in sequence(first: first, next: { $0.pointee.ifa_next }) {
            guard String(cString: entry.pointee.ifa_name) == interface, let address = entry.pointee.ifa_addr else { continue }
            let family = Int32(address.pointee.sa_family)
            guard family == AF_INET || family == AF_INET6, found[family] == nil else { continue }
            var text = [CChar](repeating: 0, count: Int(NI_MAXHOST))
            guard getnameinfo(address, socklen_t(address.pointee.sa_len), &text, socklen_t(text.count), nil, 0, NI_NUMERICHOST) == 0 else { continue }
            let name = String(decoding: text.prefix { $0 != 0 }.map { UInt8(bitPattern: $0) }, as: UTF8.self)
            // A link-local address says nothing of use.
            guard !name.hasPrefix("fe80") else { continue }
            found[family] = name
        }
        return found[AF_INET] ?? found[AF_INET6]
    }

    // MARK: On, off, and the networks around

    func setOn(_ on: Bool) {
        Task.detached(priority: .userInitiated) { [weak self] in
            try? CWWiFiClient.shared().interface()?.setPower(on)
            await self?.refresh()
        }
        if !on { spots = [] }
    }

    /// Looks for the networks around: a few seconds, off the main thread.
    func look() {
        guard isRunning, status.isOn, !isLooking else { return }
        isLooking = true
        Task {
            let found = await Task.detached(priority: .userInitiated) { Self.scan() }.value
            isLooking = false
            // A look that failed, as when another one is under way, keeps the last list.
            if let found { spots = found }
        }
    }

    nonisolated private static func scan() -> [Spot]? {
        guard let interface = CWWiFiClient.shared().interface(), let networks = try? interface.scanForNetworks(withName: nil) else { return nil }
        let known = Set((interface.configuration()?.networkProfiles.array as? [CWNetworkProfile] ?? []).compactMap(\.ssid))
        return merged(networks.compactMap { network in
            guard let name = network.ssid, !name.isEmpty else { return nil }
            return Spot(name: name, rssi: network.rssiValue, isSecure: !network.supportsSecurity(.none), isKnown: known.contains(name))
        })
    }

    /// One line per name, at its best strength: known networks first, then the strongest.
    nonisolated static func merged(_ spots: [Spot]) -> [Spot] {
        Dictionary(grouping: spots, by: \.name).values
            .compactMap { $0.max { $0.rssi < $1.rssi } }
            .sorted { ($0.isKnown ? 1 : 0, $0.rssi, $1.name) > ($1.isKnown ? 1 : 0, $1.rssi, $0.name) }
    }

    /// Joins a network. macOS already has the password of a known one; another asks for it, and it goes to macOS and
    /// nowhere else.
    func join(_ spot: Spot, password: String? = nil) {
        if spot.isSecure, !spot.isKnown, password == nil {
            joining = .asksPassword(spot.name)
            return
        }
        joining = .joining(spot.name)
        Task {
            let error = await Task.detached(priority: .userInitiated) { Self.associate(spot.name, password: password) }.value
            refresh()
            guard joining == .joining(spot.name) else { return }
            switch error {
            case nil: joining = .idle
            case .some where !spot.isSecure: joining = .failed(spot.name)
            case .some: joining = password == nil ? .asksPassword(spot.name) : .refused(spot.name)
            }
        }
    }

    func forgetJoining() { joining = .idle }

    nonisolated private static func associate(_ name: String, password: String?) -> (any Error)? {
        guard let interface = CWWiFiClient.shared().interface() else { return CocoaError(.featureUnsupported) }
        do {
            let strongest: (Set<CWNetwork>?) -> CWNetwork? = { $0?.filter { $0.ssid == name }.max { $0.rssiValue < $1.rssiValue } }
            guard let network = try strongest(interface.cachedScanResults()) ?? strongest(interface.scanForNetworks(withName: name)) else {
                return CocoaError(.fileNoSuchFile)
            }
            try interface.associate(to: network, password: password)
            return nil
        } catch {
            return error
        }
    }

    #if DEBUG
    /// For pictures: a network of its own.
    func showDemo(_ status: Status, way: Way, address: String, spots: [Spot]) {
        // Not a word from the real one after this.
        stop()
        self.status = status
        self.way = way
        self.address = address
        self.spots = spots
        interfaceName = "en0"
    }
    #endif
}

/// Core WLAN's events, which arrive on a thread of its own.
private final class WiFiEvents: NSObject, CWEventDelegate {
    private let changed: @MainActor () -> Void
    private static let kinds: [CWEventType] = [.powerDidChange, .ssidDidChange, .linkDidChange, .linkQualityDidChange]

    init(changed: @escaping @MainActor () -> Void) { self.changed = changed }

    @MainActor func start() {
        let client = CWWiFiClient.shared()
        client.delegate = self
        for kind in Self.kinds { try? client.startMonitoringEvent(with: kind) }
    }

    @MainActor func stop() {
        let client = CWWiFiClient.shared()
        try? client.stopMonitoringAllEvents()
        client.delegate = nil
    }

    private func tell() {
        let changed = changed
        Task { @MainActor in changed() }
    }

    func powerStateDidChangeForWiFiInterface(withName interfaceName: String) { tell() }
    func ssidDidChangeForWiFiInterface(withName interfaceName: String) { tell() }
    func linkDidChangeForWiFiInterface(withName interfaceName: String) { tell() }
    func linkQualityDidChangeForWiFiInterface(withName interfaceName: String, rssi: Int, transmitRate: Double) { tell() }
}
