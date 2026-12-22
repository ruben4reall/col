import ColCore
import SwiftUI

/// The row beside the camera: a tab for every page, then Live and Settings. Pages fill the left of the camera and
/// continue on its right when they do not fit; Settings always ends the row. The battery is the Battery page's own
/// icon, drawn at the size of the others. A floating island has no camera: its pages follow one another in one run.
struct TopBar: View {
    let navigation: IslandNavigation
    let agents: AgentCenter
    let custom: CustomActivities
    let glance: Glance
    let power: PowerMonitor
    let notchWidth: CGFloat
    let openSettings: () -> Void
    @Namespace private var selection

    /// From the island's edge to the first tab, and from the camera to the tabs on either side.
    private static let edge: CGFloat = 12
    /// On a floating island, further in: its four corners are round.
    private static let roundEdge: CGFloat = 16
    private static let cameraGap: CGFloat = 10

    var body: some View {
        GeometryReader { proxy in
            let edge = notchWidth > 0 ? Self.edge : Self.roundEdge
            let span = proxy.size.width - edge * 2 - Self.cameraGap
            let pages = navigation.tabs
            let plan = notchWidth > 0
                ? TabRow.plan(pages: pages.count, buttons: buttonCount, room: (span - notchWidth) / 2)
                : TabRow.plan(pages: pages.count, buttons: buttonCount, span: span)
            let cell = plan?.cell ?? TabRow.roomyCell
            HStack(spacing: 0) {
                Group {
                    if let plan {
                        HStack(spacing: 0) {
                            ForEach(pages.prefix(plan.left)) { pageTab($0, cell: cell) }
                        }
                    } else {
                        // More pages than any row holds: the page on show by its name, which lists them all.
                        ViewThatFits(in: .horizontal) {
                            PageMenu(navigation: navigation, showsName: true, showsChevron: true)
                            PageMenu(navigation: navigation, showsName: true, showsChevron: false)
                            PageMenu(navigation: navigation, showsName: false, showsChevron: true)
                        }
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)

                // The camera sits here; nothing is drawn under it.
                Color.clear.frame(width: notchWidth + Self.cameraGap)

                HStack(spacing: 0) {
                    if let plan {
                        ForEach(pages.suffix(plan.right)) { pageTab($0, cell: cell) }
                    }
                    Spacer(minLength: 0)
                    if showsLive {
                        tab(.live, cell: cell, title: String(localized: "Live", bundle: .module)) {
                            Image(systemName: IslandRoute.live.symbol)
                        }
                    }
                    if showsBatteryAlone, let state = power.state {
                        BatteryGlyph(state: state, color: Theme.secondaryText)
                            .scaleEffect(TabRow.iconSize(in: cell) / 12.5)
                            .frame(width: cell, height: 24)
                            .help(BatteryGlyph.label(for: state))
                    }
                    BarButton(cell: cell, title: String(localized: "Col Settings", bundle: .module), action: openSettings) {
                        Image(systemName: "gearshape.fill")
                    }
                }
                .frame(maxWidth: .infinity, alignment: .trailing)
            }
            .padding(.horizontal, edge)
            .frame(width: proxy.size.width, height: proxy.size.height)
        }
    }

    private var showsLive: Bool {
        hasLive || navigation.route == .live
    }

    /// No Battery page to carry it: the battery shows on its own, before Settings.
    private var showsBatteryAlone: Bool {
        power.state != nil && !navigation.tabs.contains(where: Self.holdsBattery)
    }

    private var buttonCount: Int {
        1 + (showsLive ? 1 : 0) + (showsBatteryAlone ? 1 : 0)
    }

    private static func holdsBattery(_ page: PageLayout) -> Bool {
        page.widgets.first == .battery
    }

    private var hasLive: Bool {
        !agents.sessions.isEmpty || !custom.entries.isEmpty || glance.meetings.current != nil || MicrophoneRow.shows(glance.microphone)
    }

    @ViewBuilder private func pageTab(_ page: PageLayout, cell: CGFloat) -> some View {
        if Self.holdsBattery(page), let state = power.state {
            let selected = navigation.route == .page(page.id)
            tab(.page(page.id), cell: cell, title: "\(page.title), \(BatteryGlyph.label(for: state))") {
                BatteryGlyph(state: state, color: selected ? .white : Theme.tertiaryText)
            }
        } else {
            tab(.page(page.id), cell: cell, title: page.title) { Image(systemName: page.tabSymbol) }
        }
    }

    private func tab<Icon: View>(_ route: IslandRoute, cell: CGFloat, title: String, @ViewBuilder icon: () -> Icon) -> some View {
        TabButton(
            title: title, cell: cell, selected: navigation.route == route,
            badge: route == .live && !agents.pending.isEmpty, selection: selection, icon: icon()
        ) {
            navigation.show(route)
        }
    }
}

/// The battery as the menu bar draws it, at the size of a tab's icon: its level, green while charging, red when low.
struct BatteryGlyph: View {
    let state: PowerMonitor.State
    /// The outline's colour, as bright as the icons beside it.
    let color: Color

    var body: some View {
        HStack(spacing: 1) {
            ZStack(alignment: .leading) {
                RoundedRectangle(cornerRadius: 2.5, style: .continuous)
                    .strokeBorder(color, lineWidth: 1.2)
                RoundedRectangle(cornerRadius: 1.2, style: .continuous)
                    .fill(fill)
                    .frame(width: max(1.5, 11.6 * state.level))
                    .padding(2)
                if state.onAdapter {
                    Image(systemName: "bolt.fill")
                        .font(.system(size: 6.5, weight: .black))
                        .foregroundStyle(.white)
                        .shadow(color: .black.opacity(0.6), radius: 0.5)
                        .frame(maxWidth: .infinity)
                }
            }
            .frame(width: 15.6, height: 8.5)
            Capsule().fill(color).frame(width: 1.4, height: 3)
        }
        .accessibilityElement()
        .accessibilityLabel(Text(verbatim: Self.label(for: state)))
    }

    private var fill: Color {
        if state.onAdapter || state.isCharging { return RGBA.green.color }
        return state.level <= 0.2 ? RGBA.red.color : color
    }

    /// "27%, charging", for the tab's name on hover and VoiceOver.
    static func label(for state: PowerMonitor.State) -> String {
        let percent = state.level.formatted(.percent.precision(.fractionLength(0)))
        return state.isCharging ? String(localized: "\(percent), charging", bundle: .module) : percent
    }
}

/// When the tabs no longer fit beside the camera: the page on show, by its symbol and name, opening the list of pages,
/// as an app's title opens its views on iPhone. Swiping still moves from page to page.
private struct PageMenu: View {
    let navigation: IslandNavigation
    let showsName: Bool
    /// The small arrow that says a list opens; left out first when the name would not fit with it.
    let showsChevron: Bool
    @State private var hovering = false

    var body: some View {
        let current = navigation.currentPage
        Menu {
            ForEach(navigation.tabs) { page in
                Button { navigation.show(.page(page.id)) } label: {
                    Label(page.title, systemImage: navigation.route == .page(page.id) ? "checkmark" : page.tabSymbol)
                }
            }
        } label: {
            HStack(spacing: 5) {
                Image(systemName: current?.tabSymbol ?? IslandRoute.live.symbol)
                    .font(.system(size: 11, weight: .semibold))
                if showsName {
                    Text(verbatim: current?.title ?? String(localized: "Live", bundle: .module))
                        .font(.system(size: 11.5, weight: .semibold))
                        .lineLimit(1)
                }
                if showsChevron {
                    Image(systemName: "chevron.down")
                        .font(.system(size: 7.5, weight: .bold))
                        .foregroundStyle(Theme.tertiaryText)
                }
            }
            .foregroundStyle(.white)
            .padding(.horizontal, 8)
            .frame(height: 22)
            .background(Capsule().fill(hovering ? Theme.raisedFill : Theme.fill))
            .contentShape(Capsule())
            .fixedSize()
        }
        .menuStyle(.button)
        .buttonStyle(.plain)
        .menuIndicator(.hidden)
        .fixedSize()
        .onHover { hovering = $0 }
        .animation(.easeOut(duration: 0.15), value: hovering)
        .help(Text("Pages", bundle: .module))
    }
}

/// A page tab: the selected one sits on a capsule that slides between tabs; others brighten under the pointer.
private struct TabButton<Icon: View>: View {
    let title: String
    let cell: CGFloat
    let selected: Bool
    let badge: Bool
    let selection: Namespace.ID
    let icon: Icon
    let action: () -> Void
    @State private var hovering = false

    var body: some View {
        Button(action: action) {
            ZStack(alignment: .topTrailing) {
                icon
                    // Symbols and the drawn battery shrink alike in a tight row.
                    .font(.system(size: 12.5, weight: .semibold))
                    .scaleEffect(TabRow.iconSize(in: cell) / 12.5)
                    .foregroundStyle(selected ? .white : (hovering ? Theme.secondaryText : Theme.tertiaryText))
                    .frame(width: cell, height: 24)
                    .background {
                        if selected {
                            Capsule().fill(Theme.raisedFill).matchedGeometryEffect(id: "tab", in: selection)
                        } else if hovering {
                            Capsule().fill(Color.white.opacity(0.06))
                        }
                    }
                if badge {
                    Circle().fill(Color.orange).frame(width: 6, height: 6).offset(x: -2, y: 2)
                }
            }
            // The whole height of the row answers: easier to hit, the more so with a finger.
            .frame(maxHeight: .infinity)
            .contentShape(Rectangle())
        }
        .buttonStyle(PressableStyle())
        .onHover { hovering = $0 }
        .animation(.easeOut(duration: 0.15), value: hovering)
        .help(Text(verbatim: title))
        .accessibilityLabel(Text(verbatim: title))
    }
}

/// A button of the top row that is not a page, such as Settings: a tab's size, a tab's hover.
private struct BarButton<Icon: View>: View {
    let cell: CGFloat
    let title: String
    let action: () -> Void
    @ViewBuilder let icon: Icon
    @State private var hovering = false

    var body: some View {
        Button(action: action) {
            icon
                .font(.system(size: TabRow.iconSize(in: cell), weight: .semibold))
                .foregroundStyle(hovering ? Color.white : Theme.secondaryText)
                .frame(width: cell, height: 24)
                .background { if hovering { Capsule().fill(Color.white.opacity(0.06)) } }
                .frame(maxHeight: .infinity)
                .contentShape(Rectangle())
        }
        .buttonStyle(PressableStyle())
        .onHover { hovering = $0 }
        .animation(.easeOut(duration: 0.15), value: hovering)
        .help(Text(verbatim: title))
        .accessibilityLabel(Text(verbatim: title))
    }
}
