import Observation
import SwiftUI

@MainActor
@Observable
final class IslandContentModel {
    var isPresented = false
    var notchWidth: CGFloat = 180
    var notchHeight: CGFloat = 32
    /// Below 1, pages are laid out larger and drawn at this scale (IslandSize.contentScale).
    var pageScale: CGFloat = 1
}

/// Everything the island's content needs, handed down once.
@MainActor
struct IslandServices {
    let media: MediaController
    let lyrics: LyricsModel
    let ai: AIAppsModel
    let agents: AgentCenter
    let custom: CustomActivities
    let navigation: IslandNavigation
    let power: PowerMonitor
    /// The battery page: the last week, the charge limit, health.
    let battery: BatteryCareModel
    let shelf: ShelfModel
    let clipboard: ClipboardMonitor
    let timer: TimerModel
    let picker: ColorPickerModel
    let mirror: MirrorModel
    let calendar: CalendarModel
    let stats: SystemStatsModel
    let device: DeviceCardModel
    let audio: AudioMonitor
    let awake: KeepAwake
    /// Weather, Pomodoro, the next meeting, the microphone's mute and the accessories' batteries.
    let glance: Glance
    let openSettings: () -> Void
    /// Widgets pushed by programs and devices, and read from addresses.
    var widgets: WidgetCenter = WidgetCenter(file: nil, definitions: [])

    /// The same models with pages of their own, for a second island such as the one in the settings; agents of its own
    /// too when given, for an example that must not reach the real ones.
    func with(navigation: IslandNavigation, agents: AgentCenter? = nil) -> IslandServices {
        IslandServices(
            media: media, lyrics: lyrics, ai: ai, agents: agents ?? self.agents, custom: custom, navigation: navigation, power: power, battery: battery, shelf: shelf,
            clipboard: clipboard, timer: timer, picker: picker, mirror: mirror, calendar: calendar, stats: stats,
            device: device, audio: audio, awake: awake, glance: glance, openSettings: openSettings, widgets: widgets
        )
    }
}

/// The open island: the top row beside the camera, then the current page. The content materialises from a blur as
/// the island opens and fades out quickly as it closes, so the outline always leads the motion.
struct IslandContentView: View {
    let model: IslandContentModel
    let services: IslandServices

    var body: some View {
        VStack(spacing: 0) {
            TopBar(
                navigation: services.navigation,
                agents: services.agents,
                custom: services.custom,
                glance: services.glance,
                power: services.power,
                notchWidth: model.notchWidth,
                openSettings: services.openSettings
            )
            .frame(height: model.notchHeight)
            .opacity(model.isPresented && ![.greeting, .device, .souffleur, .menuBarAccess, .whatsNew, .update, .wheel].contains(services.navigation.route) ? 1 : 0)
            .animation(model.isPresented ? .easeOut(duration: 0.3).delay(0.12) : .easeOut(duration: 0.1), value: model.isPresented)

            ScaledPage(scale: model.pageScale) { page }
                .padding(Theme.inset)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .opacity(model.isPresented ? 1 : 0)
                .blur(radius: model.isPresented ? 0 : 8)
                .scaleEffect(model.isPresented ? 1 : 0.94, anchor: .top)
                .animation(
                    model.isPresented ? .spring(duration: 0.45, bounce: 0.2).delay(0.06) : .easeOut(duration: 0.12),
                    value: model.isPresented
                )
        }
        .environment(\.colorScheme, .dark)
    }

    @ViewBuilder private var page: some View {
        let direction = CGFloat(services.navigation.direction)
        ZStack {
            switch services.navigation.route {
            case .page(let id):
                if let layout = services.navigation.deck.page(id) {
                    PageView(page: layout, services: services)
                        .transition(slide(direction))
                        .id(id)
                }
            case .live:
                LivePage(agents: services.agents, custom: services.custom, glance: services.glance)
                    .transition(slide(direction))
            case .drop:
                ShelfPage(shelf: services.shelf)
                    .transition(.opacity)
            case .greeting:
                GreetingView(ready: services.navigation.greetsReady)
                    .transition(.opacity)
            case .device:
                DeviceCardView(model: services.device)
                    .transition(.opacity)
            case .souffleur:
                SouffleurNoteView()
                    .transition(.opacity)
            case .menuBarAccess:
                MenuBarAccessNoteView()
                    .transition(.opacity)
            case .whatsNew:
                WhatsNewView()
                    .transition(.opacity)
            case .update:
                UpdateNoteView(note: .shared)
                    .transition(.opacity)
            case .wheel:
                WheelCardView(wheel: .shared)
                    .transition(.opacity)
            }
        }
    }

    private func slide(_ direction: CGFloat) -> AnyTransition {
        .asymmetric(
            insertion: .offset(x: 60 * direction).combined(with: .opacity),
            removal: .offset(x: -60 * direction).combined(with: .opacity)
        )
    }
}

/// Lays its content out in the room it would have at full size, then draws it at `scale`, from the top left corner.
private struct ScaledPage<Content: View>: View {
    let scale: CGFloat
    @ViewBuilder let content: Content

    var body: some View {
        if scale == 1 {
            content
        } else {
            GeometryReader { proxy in
                content
                    .frame(width: proxy.size.width / scale, height: proxy.size.height / scale)
                    .scaleEffect(scale, anchor: .topLeading)
            }
        }
    }
}
