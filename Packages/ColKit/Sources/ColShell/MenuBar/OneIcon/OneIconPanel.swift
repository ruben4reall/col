import AppKit
import ColCore
import Observation
import SwiftUI

/// Where the panel stands: on its list, or on a reading's page.
@MainActor
@Observable
final class OneIconPanelModel {
    var page: MacReading?
    /// Forward into a page, or back to the list: the way the content slides.
    var goesForward = true
    @ObservationIgnored var close: () -> Void = {}

    init(page: MacReading?) { self.page = page }

    func show(_ reading: MacReading?) {
        goesForward = reading != nil
        withAnimation(NSWorkspace.shared.accessibilityDisplayShouldReduceMotion ? nil : .spring(duration: 0.3, bounce: 0)) { page = reading }
    }
}

/// The panel under the icon: it takes the keyboard without taking the front from the app in use, as the system's own do,
/// and leaves at a click anywhere else, at Esc, or when the Space changes.
@MainActor
final class OneIconPanelController {
    private let model: OneIconPanelModel
    private let panel = OneIconPanelWindow()
    private let onClose: () -> Void
    private var monitors: [Any] = []
    private var observers: [(NotificationCenter, NSObjectProtocol)] = []
    private var anchor = CGRect.zero
    private var screen: NSScreen?
    private var isClosing = false
    static let width: CGFloat = 308

    var reading: MacReading? { model.page }

    init(icon: OneIcon, reading: MacReading?, onClose: @escaping () -> Void) {
        model = OneIconPanelModel(page: reading)
        self.onClose = onClose
        model.close = { [weak self] in self?.close() }
        let view = OneIconPanelView(icon: icon, model: model) { [weak self] height in self?.resize(to: height) }
        let host = NSHostingView(rootView: view)
        host.sizingOptions = []
        panel.setContent(host)
        panel.onCancel = { [weak self] in
            guard let self else { return }
            if self.model.page != nil { self.model.show(nil) } else { self.close() }
        }
    }

    func show(_ reading: MacReading) { model.show(reading) }

    func open(under icon: CGRect, on screen: NSScreen?) {
        anchor = icon
        self.screen = screen
        panel.setFrame(frame(height: 240), display: false)
        panel.alphaValue = 0
        // The content says its height as it lays out: the panel shows at its size, never resizing under the eyes.
        panel.contentView?.layoutSubtreeIfNeeded()
        panel.orderFrontRegardless()
        panel.makeKey()
        NSAnimationContext.runAnimationGroup { context in
            context.duration = 0.12
            panel.animator().alphaValue = 1
        }
        let outside: NSEvent.EventTypeMask = [.leftMouseDown, .rightMouseDown, .otherMouseDown]
        if let monitor = NSEvent.addGlobalMonitorForEvents(matching: outside, handler: { [weak self] _ in
            MainActor.assumeIsolated { self?.clickedElsewhere() }
        }) { monitors.append(monitor) }
        if let monitor = NSEvent.addLocalMonitorForEvents(matching: outside, handler: { [weak self] event in
            MainActor.assumeIsolated { if let self, event.window !== self.panel, event.window?.level != .popUpMenu { self.clickedElsewhere() } }
            return event
        }) { monitors.append(monitor) }
        let workspace = NSWorkspace.shared.notificationCenter
        observers.append((workspace, workspace.addObserver(forName: NSWorkspace.activeSpaceDidChangeNotification, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.close() }
        }))
    }

    /// A click on the icon itself is the icon's to answer: it closes the panel or turns its page.
    private func clickedElsewhere() {
        guard !anchor.insetBy(dx: -2, dy: -6).contains(NSEvent.mouseLocation) else { return }
        close()
    }

    func close() {
        guard !isClosing else { return }
        isClosing = true
        monitors.forEach(NSEvent.removeMonitor)
        monitors = []
        observers.forEach { $0.0.removeObserver($0.1) }
        observers = []
        let panel = panel
        NSAnimationContext.runAnimationGroup { context in
            context.duration = 0.1
            panel.animator().alphaValue = 0
        } completionHandler: {
            MainActor.assumeIsolated {
                panel.orderOut(nil)
                panel.emptyWhenClosed()
            }
        }
        onClose()
    }

    private func resize(to height: CGFloat) {
        guard !isClosing, abs(panel.frame.height - height) > 0.5 else { return }
        let frame = frame(height: height)
        guard panel.isVisible, panel.alphaValue == 1, !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion else {
            return panel.setFrame(frame, display: true)
        }
        NSAnimationContext.runAnimationGroup { context in
            context.duration = 0.26
            context.timingFunction = CAMediaTimingFunction(controlPoints: 0.2, 0.9, 0.3, 1)
            panel.animator().setFrame(frame, display: true)
        }
    }

    /// Centred under the icon, kept on its screen, hanging just below the menu bar.
    private func frame(height: CGFloat) -> CGRect {
        let visible = screen?.frame ?? anchor
        var x = anchor.midX - Self.width / 2
        x = min(max(x, visible.minX + 8), visible.maxX - Self.width - 8)
        return CGRect(x: x.rounded(), y: anchor.minY - 6 - height, width: Self.width, height: height)
    }
}

/// The panel's window, on the system's glass where there is some, on its menus' material before.
private final class OneIconPanelWindow: NSPanel {
    var onCancel: (() -> Void)?

    init() {
        super.init(contentRect: .zero, styleMask: [.nonactivatingPanel, .borderless, .fullSizeContentView], backing: .buffered, defer: true)
        isFloatingPanel = true
        level = .popUpMenu
        collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .ignoresCycle, .transient]
        hidesOnDeactivate = false
        becomesKeyOnlyIfNeeded = false
        backgroundColor = .clear
        isOpaque = false
        hasShadow = true
        isMovable = false
        animationBehavior = .none
    }

    func setContent(_ view: NSView) {
        if #available(macOS 26, *) {
            let glass = NSGlassEffectView()
            glass.cornerRadius = 22
            glass.contentView = view
            contentView = glass
        } else {
            let material = NSVisualEffectView()
            material.material = .menu
            material.state = .active
            material.blendingMode = .behindWindow
            let radius: CGFloat = 12
            material.maskImage = NSImage(size: NSSize(width: radius * 2 + 1, height: radius * 2 + 1), flipped: false) { rect in
                NSBezierPath(roundedRect: rect, xRadius: radius, yRadius: radius).fill()
                return true
            }
            material.maskImage?.capInsets = NSEdgeInsets(top: radius, left: radius, bottom: radius, right: radius)
            view.frame = material.bounds
            view.autoresizingMask = [.width, .height]
            material.addSubview(view)
            contentView = material
        }
    }

    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { false }
    override func constrainFrameRect(_ frameRect: NSRect, to screen: NSScreen?) -> NSRect { frameRect }
    override func cancelOperation(_ sender: Any?) { onCancel?() }
}

// MARK: The list

extension MacReading {
    var tint: Color {
        switch self {
        case .battery: .green
        case .wifi: .blue
        case .bluetooth: .indigo
        case .volume: .pink
        case .network: .teal
        case .memory: .purple
        case .processor: .orange
        case .disk: .gray
        }
    }

    /// The reading's symbol in a tile: the Bluetooth rune is not among the system's symbols, AppKit has it.
    @ViewBuilder func tile(size: CGFloat = 26, symbol: String? = nil) -> some View {
        if self == .bluetooth, let rune = NSImage(named: NSImage.bluetoothTemplateName) {
            Image(nsImage: rune)
                .resizable()
                .scaledToFit()
                .foregroundStyle(.white)
                .frame(height: size * 0.56)
                .frame(width: size, height: size)
                .background(RoundedRectangle(cornerRadius: size * 0.27, style: .continuous).fill(tint.gradient))
        } else {
            IconTile(symbol: symbol ?? self.symbol, tint: tint, size: size)
        }
    }
}

struct OneIconPanelView: View {
    let icon: OneIcon
    @Bindable var model: OneIconPanelModel
    let onHeight: (CGFloat) -> Void

    var body: some View {
        VStack(spacing: 0) {
            if let page = model.page {
                OneIconPage(reading: page, icon: icon, model: model)
                    .transition(slide(model.goesForward ? 1 : -1))
            } else {
                OneIconList(icon: icon, model: model)
                    .transition(slide(-1))
            }
        }
        .frame(width: OneIconPanelController.width)
        .fixedSize(horizontal: false, vertical: true)
        .background(GeometryReader { geometry in
            Color.clear
                .onAppear { onHeight(geometry.size.height) }
                .onChange(of: geometry.size.height) { _, height in onHeight(height) }
        })
        .frame(maxHeight: .infinity, alignment: .top)
        .clipped()
        .font(.system(size: 13))
    }

    private func slide(_ side: CGFloat) -> AnyTransition {
        .asymmetric(insertion: .offset(x: 36 * side).combined(with: .opacity), removal: .opacity)
    }
}

private struct OneIconList: View {
    let icon: OneIcon
    let model: OneIconPanelModel

    var body: some View {
        VStack(spacing: 0) {
            VStack(spacing: 1) {
                ForEach(MacReading.allCases.filter(Preferences.oneIconPanelShows)) { reading in
                    if reading == .volume, icon.readings.level != nil {
                        VolumeRow(readings: icon.readings) { model.show(.volume) }
                    } else {
                        PanelRow(action: { model.show(reading) }) {
                            reading.tile()
                            Text(reading.title)
                            Spacer(minLength: 8)
                            Text(icon.readings[reading].text)
                                .foregroundStyle(.secondary)
                                .monospacedDigit()
                                .lineLimit(1)
                                .truncationMode(.tail)
                            Chevron()
                        }
                        .accessibilityElement(children: .combine)
                        .accessibilityAddTraits(.isButton)
                    }
                }
            }
            .padding(6)
            PanelDivider()
            HStack(spacing: 8) {
                Menu {
                    ForEach(icon.profiles) { profile in
                        Button { icon.use(profile) } label: {
                            if icon.current?.id == profile.id { Label(profile.title, systemImage: "checkmark") } else { Text(profile.title) }
                        }
                    }
                } label: {
                    if let current = icon.current { Text(current.title) } else { Text("My own", bundle: .module) }
                }
                .menuStyle(.borderlessButton)
                .fixedSize()
                .help(Text("Profile", bundle: .module))
                Spacer()
                Button {
                    model.close()
                    SettingsWindow.shared.show(.oneIcon)
                } label: {
                    Image(systemName: "gearshape")
                        .frame(width: 24, height: 24)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .foregroundStyle(.secondary)
                .help(Text("Icon Settings…", bundle: .module))
                .accessibilityLabel(Text("Icon Settings…", bundle: .module))
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 7)
        }
    }
}

/// The volume, set right in the list: the tile mutes, the slider sets, the rest of the row opens the page.
private struct VolumeRow: View {
    let readings: MacReadings
    let open: () -> Void

    var body: some View {
        PanelRow(action: open) {
            Button { readings.toggleMute() } label: {
                MacReading.volume.tile(symbol: SystemGlyphs.volume(level: readings.level ?? 0, muted: readings.isMuted))
            }
            .buttonStyle(.plain)
            .help(Text(readings.isMuted ? "Unmute" : "Mute", bundle: .module))
            .accessibilityLabel(Text(readings.isMuted ? "Unmute" : "Mute", bundle: .module))
            LevelSlider(readings: readings)
            Text(readings[.volume].text)
                .foregroundStyle(.secondary)
                .monospacedDigit()
                .lineLimit(1)
                .fixedSize()
                .frame(minWidth: 36, alignment: .trailing)
            Chevron()
        }
    }
}

struct LevelSlider: View {
    let readings: MacReadings

    var body: some View {
        Slider(value: Binding(get: { readings.isMuted ? 0 : readings.level ?? 0 }, set: { readings.setLevel($0) }), in: 0...1) {
            Text("Volume", bundle: .module)
        }
        .labelsHidden()
        .controlSize(.small)
        .tint(.pink)
    }
}

// MARK: Pieces

struct Chevron: View {
    var body: some View {
        Image(systemName: "chevron.forward")
            .font(.system(size: 10, weight: .semibold))
            .foregroundStyle(.tertiary)
            .accessibilityHidden(true)
    }
}

struct PanelDivider: View {
    var body: some View {
        Rectangle()
            .fill(Color.primary.opacity(0.1))
            .frame(height: 1)
            .padding(.horizontal, 14)
    }
}

/// A row of the panel: the whole of it answers, and it lights under the pointer.
struct PanelRow<Content: View>: View {
    var action: (() -> Void)?
    @ViewBuilder let content: () -> Content
    @State private var isHovered = false

    var body: some View {
        HStack(spacing: 9) { content() }
            .padding(.horizontal, 8)
            .padding(.vertical, 5)
            .frame(maxWidth: .infinity, minHeight: 36, alignment: .leading)
            .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(Color.primary.opacity(isHovered && action != nil ? 0.09 : 0)))
            .contentShape(Rectangle())
            .onHover { isHovered = $0 }
            .onTapGesture { action?() }
    }
}
