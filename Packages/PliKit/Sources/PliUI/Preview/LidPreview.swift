import PliCore
import SwiftUI

/// The MacBook whose display folds, for the settings of the app that hosts Pli: the engine's own drawing, on the
/// screen's picture or the wallpaper. Dragging it moves its lid, `playPreview` plays it. The picture is read as it
/// appears and let go as it leaves (spec 10.9).
public struct LidPreview: View {
    private let interface: InterfaceModel

    public init(interface: InterfaceModel) {
        self.interface = interface
    }

    public var body: some View {
        TimelineView(.animation(minimumInterval: nil, paused: !interface.preview.isPlaying)) { context in
            let now = context.date.timeIntervalSinceReferenceDate
            let readout = LidReadout(interface: interface, at: now)
            ScreenEffect(interface: interface, progress: interface.previewProgress(at: now)) { image in
                MacBookHero(angle: readout.angle, screenImage: image) { interface.preview.setGhost(angle: $0.rounded()) }
            }
        }
        .accessibilityElement()
        .accessibilityLabel(Text(Strings.previewAccessibility))
        .accessibilityAddTraits(.isImage)
        .onAppear { interface.settingsDidOpen() }
        .onDisappear { interface.settingsDidClose() }
    }
}
