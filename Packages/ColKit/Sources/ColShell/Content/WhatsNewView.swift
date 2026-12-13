import AppKit
import SwiftUI
import WheelUI

/// What the island shows once after Col updates to a new edition: what it brings, each with the button that turns it
/// on, as nothing new starts by itself, and a link to the full list.
struct WhatsNewView: View {
    static let releaseURL = URL(string: "https://github.com/ruben4reall/col/releases/tag/v3.4.0")!

    @State private var wheelIsOn = Preferences.wheelEnabled
    @State private var iconIsOn = Preferences.oneIconEnabled
    @State private var shown = false
    private var still: Bool { NSWorkspace.shared.accessibilityDisplayShouldReduceMotion }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .firstTextBaseline) {
                Text("What’s new in Col 3.4", bundle: .module)
                    .font(.system(size: 17, weight: .semibold))
                    .foregroundStyle(.white)
                Spacer(minLength: 8)
                Link(destination: Self.releaseURL) {
                    HStack(spacing: 3) {
                        Text("See Everything", bundle: .module)
                        Image(systemName: "chevron.right").font(.system(size: 10, weight: .bold))
                    }
                    .font(Theme.Font.body)
                    .foregroundStyle(Theme.accent)
                }
                .buttonStyle(.plain)
            }
            HStack(spacing: 8) {
                tile(0, title: "File wheel", detail: "Drag a file, tap ⇧, pick a format.", isOn: wheelIsOn, pane: .wheel) {
                    Preferences.wheelEnabled = true
                    wheelIsOn = true
                } picture: {
                    WheelPicture()
                }
                tile(1, title: "One icon", detail: "Battery, Wi-Fi and volume, all in one.", isOn: iconIsOn, pane: .oneIcon) {
                    Preferences.oneIconEnabled = true
                    iconIsOn = true
                } picture: {
                    Image(nsImage: OneIconDrawing.folded(Self.face, side: 36)).foregroundStyle(.white)
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .onAppear { shown = true }
        .onDisappear { shown = false }
    }

    private static let face = OneIconFace(ring: 0.82, figure: "82", centre: .symbol("wifi", variable: 1), dots: 3)

    private func tile(_ index: Int, title: LocalizedStringKey, detail: LocalizedStringKey, isOn: Bool, pane: SettingsPane,
                      turnOn: @escaping () -> Void, @ViewBuilder picture: () -> some View) -> some View {
        HStack(alignment: .center, spacing: 8) {
            picture().frame(width: 38, height: 38)
            VStack(alignment: .leading, spacing: 2) {
                Text(title, bundle: .module)
                    .font(.system(size: 12.5, weight: .semibold))
                    .foregroundStyle(.white)
                Text(detail, bundle: .module)
                    .font(.system(size: 10, weight: .medium))
                    .foregroundStyle(Theme.secondaryText)
                    .lineLimit(2)
                    .minimumScaleFactor(0.85)
                    .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 0)
                // On, the same button leads to what can be chosen.
                Button { if isOn { SettingsWindow.shared.show(pane) } else { turnOn() } } label: {
                    Text(isOn ? "Settings…" : "Turn On", bundle: .module)
                        .font(.system(size: 11, weight: .semibold))
                        .lineLimit(1)
                        .foregroundStyle(.white)
                        .padding(.horizontal, 11)
                        .frame(height: 20)
                        .background(Capsule().fill(isOn ? AnyShapeStyle(Theme.raisedFill) : AnyShapeStyle(Theme.accent)))
                        .contentShape(Capsule())
                }
                .buttonStyle(.plain)
            }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 8)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: Theme.innerRadius + 4, style: .continuous).fill(Theme.fill))
        .opacity(shown ? 1 : 0)
        .scaleEffect(shown || still ? 1 : 0.94)
        .offset(y: shown || still ? 0 : 8)
        .animation(still ? .easeOut(duration: 0.2) : .spring(duration: 0.5, bounce: 0.25).delay(0.08 * Double(index) + 0.15), value: shown)
    }
}

/// The wheel itself, small: the petals of a picture's formats, the first one chosen.
private struct WheelPicture: View {
    private static let layout = WheelLayout(count: 7)

    var body: some View {
        Canvas { context, size in
            let scale = min(size.width, size.height) / 2 / Self.layout.radius
            // The wheel counts up from the bottom, as AppKit does.
            context.translateBy(x: size.width / 2, y: size.height / 2)
            context.scaleBy(x: scale, y: -scale)
            for index in Self.layout.petals.indices {
                context.fill(Path(Self.layout.path(index)), with: index == 0 ? .color(Theme.accent) : .color(.white.opacity(0.3)))
            }
        }
        .accessibilityHidden(true)
    }
}

/// Remembers which edition the island last introduced: a major version, or a minor one that brings something worth
/// a card (3.2, 3.4).
@MainActor
enum WhatsNew {
    private static let majorKey = "whatsNewShownForMajor"
    private static let editionKey = "whatsNewShownForEdition"
    /// The edition the card describes.
    static let edition = "3.4"

    /// The major version of the running app.
    static var currentMajor: Int {
        let version = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "0"
        return Int(version.split(separator: ".").first ?? "0") ?? 0
    }

    /// Due once per edition, for someone who already used an earlier one (the island asks only once the welcome is
    /// done): a new install has the welcome instead, which marks the edition as introduced. Col 3.0 and 3.1 noted only
    /// the major version they introduced, so they never saw this edition.
    static var isDue: Bool {
        guard currentMajor >= 3 else { return false }
        guard let shown = UserDefaults.standard.string(forKey: editionKey) else { return true }
        return shown.compare(edition, options: .numeric) == .orderedAscending
    }

    static func markShown() {
        UserDefaults.standard.set(currentMajor, forKey: majorKey)
        UserDefaults.standard.set(edition, forKey: editionKey)
    }
}
