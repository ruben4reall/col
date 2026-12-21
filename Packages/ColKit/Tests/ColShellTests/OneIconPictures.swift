import AppKit
import ColCore
@testable import ColShell
import SwiftUI
import Testing

/// Draws the one icon to files, to look at it without a menu bar: only when `COL_PICTURES` names a folder.
@MainActor
struct OneIconPictures {
    nonisolated private static let folder = ProcessInfo.processInfo.environment["COL_PICTURES"].map { URL(fileURLWithPath: $0) }

    private func paint(_ rows: [[NSImage]], scale: CGFloat, dark: Bool, to name: String) throws {
        let folder = try #require(Self.folder)
        let pad: CGFloat = 8
        let width = rows.map { $0.reduce(pad) { $0 + $1.size.width + pad } }.max() ?? 0
        let height = rows.reduce(pad) { $0 + ($1.map(\.size.height).max() ?? 0) + pad }
        let bitmap = try #require(NSBitmapImageRep(
            bitmapDataPlanes: nil, pixelsWide: Int(width * scale), pixelsHigh: Int(height * scale), bitsPerSample: 8, samplesPerPixel: 4,
            hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0))
        bitmap.size = NSSize(width: width, height: height)
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: bitmap)
        (dark ? NSColor(srgbRed: 0.13, green: 0.15, blue: 0.25, alpha: 1) : NSColor(srgbRed: 0.86, green: 0.9, blue: 0.95, alpha: 1)).setFill()
        NSRect(x: 0, y: 0, width: width, height: height).fill()
        NSAppearance(named: dark ? .darkAqua : .aqua)?.performAsCurrentDrawingAppearance {
            var y = height - pad
            for row in rows {
                y -= row.map(\.size.height).max() ?? 0
                var x = pad
                for image in row {
                    let rect = NSRect(x: x, y: y, width: image.size.width, height: image.size.height)
                    if image.isTemplate {
                        // As the menu bar tints it.
                        let layer = NSImage(size: image.size, flipped: false) { area in
                            image.draw(in: area)
                            (dark ? NSColor.white : NSColor.black).setFill()
                            area.fill(using: .sourceIn)
                            return true
                        }
                        layer.draw(in: rect)
                    } else {
                        image.draw(in: rect)
                    }
                    x += image.size.width + pad
                }
                y -= pad
            }
        }
        NSGraphicsContext.restoreGraphicsState()
        try #require(bitmap.representation(using: .png, properties: [:])).write(to: folder.appendingPathComponent(name))
    }

    @Test(.enabled(if: folder != nil)) func marks() throws {
        func model(_ battery: Double, _ charging: Bool) -> MacReadings {
            let model = MacReadings()
            model.showDemo(battery: battery, charging: charging)
            return model
        }
        let usual = model(0.9, true), low = model(0.12, false), half = model(0.63, false), full = model(1, true)
        let profiles = OneIconProfile.builtIn.map(\.setup)
        let colours = OneIconColour.allCases.map { colour in
            var setup = OneIconSetup()
            setup.colour = colour
            return setup
        }
        var bare = OneIconSetup(ring: nil, centre: .wifi, dots: nil), noDots = OneIconSetup(dots: nil)
        bare.showsFigure = false
        noDots.showsFigure = false
        let odd = [bare, noDots, OneIconSetup(ring: .volume, centre: .battery, dots: .bluetooth), OneIconSetup(ring: .disk, centre: .bluetooth, dots: .network),
                   OneIconSetup(ring: .network, centre: .processor, dots: .memory), OneIconSetup(ring: nil, centre: nil, dots: nil)]
        for dark in [true, false] {
            func draw(_ setup: OneIconSetup, _ model: MacReadings, _ side: CGFloat = 20) -> NSImage {
                OneIconDrawing.folded(OneIconComposer.face(setup, readings: model), side: side)
            }
            let segments = OneIconComposer.segments(MacReading.allCases, from: usual)
            let few = OneIconComposer.segments([.network, .volume, .wifi, .battery], from: half)
            let face = OneIconComposer.face(OneIconSetup(), readings: usual)
            let steps: [CGFloat] = [0, 0.2, 0.4, 0.6, 0.8, 1]
            func moment(_ reading: MacReading, _ symbol: String? = nil) -> NSImage {
                OneIconDrawing.folded(OneIconComposer.moment(reading, symbol: symbol, setup: OneIconSetup(), readings: usual), side: 20)
            }
            // Row by row: in one expression, older compilers give up on the types.
            var states: [NSImage] = [usual, half, low, full].map { draw(OneIconSetup(), $0) }
            states += profiles.map { draw($0, usual) }
            var sizes: [NSImage] = OneIconSize.allCases.map { draw(OneIconSetup(), usual, CGFloat($0.side)) }
            sizes += [moment(.volume), moment(.battery), moment(.bluetooth, "airpodspro")]
            var rows: [[NSImage]] = [states, colours.map { draw($0, half) }, odd.map { draw($0, usual) }, sizes]
            rows.append([OneIconDrawing.unfolded(segments, face: face, side: 20, progress: 1, highlighted: .memory)])
            for step in steps {
                rows.append([OneIconDrawing.unfolded(few, face: face, side: 20, progress: step, highlighted: nil)])
            }
            try paint(rows, scale: 6, dark: dark, to: "marks-\(dark ? "dark" : "light").png")
            try paint(Array(rows.prefix(5)), scale: 2, dark: dark, to: "marks-\(dark ? "dark" : "light")-true.png")
        }
    }

    /// A view laid out and drawn in a window that never shows.
    private func shoot(_ view: some View, width: CGFloat, height: CGFloat?, dark: Bool, to name: String, wait: TimeInterval = 0.4) async throws {
        let folder = try #require(Self.folder)
        let host = NSHostingView(rootView: view)
        let window = NSWindow(contentRect: NSRect(x: -9000, y: -9000, width: width, height: height ?? 900), styleMask: .borderless, backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.appearance = NSAppearance(named: dark ? .darkAqua : .aqua)
        window.contentView = host
        try await Task.sleep(for: .seconds(wait))
        let size = NSSize(width: width, height: height ?? host.fittingSize.height)
        window.setContentSize(size)
        host.layoutSubtreeIfNeeded()
        try await Task.sleep(for: .seconds(0.1))
        let bitmap = try #require(host.bitmapImageRepForCachingDisplay(in: host.bounds))
        host.cacheDisplay(in: host.bounds, to: bitmap)
        try #require(bitmap.representation(using: .png, properties: [:])).write(to: folder.appendingPathComponent(name))
        window.contentView = nil
        window.close()
    }

    @Test(.enabled(if: folder != nil)) func panel() async throws {
        let icon = OneIcon.shared
        icon.readings.showDemo()
        for dark in [true, false] {
            let pages: [MacReading?] = [nil] + MacReading.allCases.map { $0 }
            for page in pages {
                let view = OneIconPanelView(icon: icon, model: OneIconPanelModel(page: page)) { _ in }
                    .background(dark ? Color(red: 0.15, green: 0.155, blue: 0.17) : Color(red: 0.955, green: 0.96, blue: 0.97))
                try await shoot(view, width: OneIconPanelController.width, height: nil, dark: dark, to: "panel-\(page?.rawValue ?? "list")-\(dark ? "dark" : "light").png")
            }
        }
    }

    /// The battery page with this Mac's own figures, apps and advice: the apps come after a few seconds of watching.
    @Test(.enabled(if: folder != nil)) func batteryPage() async throws {
        let icon = OneIcon.shared
        icon.readings.showDemo()
        for dark in [true, false] {
            let view = OneIconPanelView(icon: icon, model: OneIconPanelModel(page: .battery)) { _ in }
                .background(dark ? Color(red: 0.15, green: 0.155, blue: 0.17) : Color(red: 0.955, green: 0.96, blue: 0.97))
            try await shoot(view, width: OneIconPanelController.width, height: nil, dark: dark, to: "battery-\(dark ? "dark" : "light").png", wait: 3)
        }
        try await shoot(BatteryPane().background(Color(nsColor: .windowBackgroundColor)), width: 720, height: 1500, dark: true, to: "battery-settings.png", wait: 3)
    }

    /// A session's page in the island, from events as Claude Code sends them; `COL_TRANSCRIPT` names a transcript to read.
    @Test(.enabled(if: folder != nil)) func agentPage() async throws {
        let agents = AgentCenter()
        let transcript = ProcessInfo.processInfo.environment["COL_TRANSCRIPT"]
        func send(_ event: String, tool: String? = nil, input: [String: JSONValue]? = nil, id: String? = nil, helper: String? = nil) {
            agents.receive(HookEvent(sessionID: "s", event: event, cwd: NSHomeDirectory() + "/Projets/islet", toolName: tool, toolInput: input,
                                     agent: .claude, agentID: helper, toolUseID: id, transcriptPath: transcript, permissionMode: "auto"), origin: nil) { _ in }
        }
        send("SessionStart")
        send("UserPromptSubmit")
        send("PreToolUse", tool: "Read", input: ["file_path": .string(NSHomeDirectory() + "/Projets/islet/README.md")], id: "1")
        send("PostToolUse", tool: "Read", input: ["file_path": .string(NSHomeDirectory() + "/Projets/islet/README.md")], id: "1")
        let edit: [String: JSONValue] = ["file_path": .string(NSHomeDirectory() + "/Projets/islet/Packages/ColKit/Sources/ColShell/Content/LivePage.swift")]
        send("PreToolUse", tool: "Edit", input: edit, id: "2")
        send("PostToolUse", tool: "Edit", input: edit, id: "2")
        send("PreToolUse", tool: "Bash", input: ["command": .string("swift test --filter AgentCenterTests")], id: "3", helper: "a1")
        send("PostToolUse", tool: "Bash", input: ["command": .string("swift test --filter AgentCenterTests")], id: "3", helper: "a1")
        send("PreToolUse", tool: "Bash", input: ["command": .string("git push -u origin fix/agents-detail")], id: "4")
        if transcript != nil { try await Task.sleep(for: .seconds(1)) }
        let session = try #require(agents.session("s"))
        let view = AgentDetail(session: session, agents: agents, requests: [], card: { _, _ in AnyView(EmptyView()) }, back: {})
            .padding(EdgeInsets(top: 10, leading: 20, bottom: 18, trailing: 20))
            .frame(width: 560)
            .background(Color.black)
            .environment(\.colorScheme, .dark)
        try await shoot(view, width: 560, height: nil, dark: true, to: "agent-page.png", wait: 1)
    }

    @Test(.enabled(if: folder != nil)) func settings() async throws {
        OneIcon.shared.readings.showDemo()
        UserDefaults.standard.setVolatileDomain(["oneIcon.enabled": true], forName: UserDefaults.argumentDomain)
        try await shoot(OneIconPane().background(Color(nsColor: .windowBackgroundColor)), width: 720, height: 1900, dark: true, to: "settings-dark.png", wait: 1)
    }
}
