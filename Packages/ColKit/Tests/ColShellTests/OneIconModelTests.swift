import ColCore
@testable import ColShell
import Testing

@MainActor
struct OneIconModelTests {
    private func model(battery: Double = 0.82, charging: Bool = false) -> MacReadings {
        let model = MacReadings()
        model.showDemo(battery: battery, charging: charging)
        return model
    }

    @Test func samplesOnlyWhatShows() {
        #expect(MacReadings.interval(for: [], watched: false) == nil)
        #expect(MacReadings.interval(for: [], watched: true) == nil)
        // These tell by themselves when they change.
        #expect(MacReadings.interval(for: [.battery, .wifi, .volume, .bluetooth], watched: true) == nil)
        #expect(MacReadings.interval(for: [.battery, .network], watched: true) == 1)
        #expect(MacReadings.interval(for: [.network, .disk], watched: false) == 3)
        #expect(MacReadings.interval(for: [.memory, .disk], watched: false) == 10)
        #expect(MacReadings.interval(for: [.disk], watched: false) == 60)
    }

    /// Control Centre's preferences and Col's memory, in the test's hands.
    private final class FakeBar {
        var settings: [String: Int] = [:]
        var former: [String: Int] = [:]
        @MainActor var icons: ReplacedIcons {
            ReplacedIcons(store: .init(read: { self.settings[$0] }, write: { self.settings[$0] = $1 },
                                       former: { self.former }, remember: { self.former = $0 }))
        }
    }

    @Test func takesOutMacIconsAndPutsThemBackAsTheyWere() {
        let bar = FakeBar()
        bar.settings = ["WiFi": 18, "Bluetooth": 24]
        bar.icons.replace([.battery, .wifi, .bluetooth, .memory])
        #expect(bar.settings == ["Battery": 24, "WiFi": 24, "Bluetooth": 24])
        // Again, as after a crash and a new launch: what was there before is not forgotten.
        bar.icons.replace([.battery, .wifi, .bluetooth])
        #expect(bar.former == ["Battery": ReplacedIcons.unset, "WiFi": 18])
        // One the icon no longer shows comes back alone.
        bar.icons.replace([.battery])
        #expect(bar.settings == ["Battery": 24, "WiFi": 18, "Bluetooth": 24])
        bar.icons.replace([])
        // Bluetooth was out before Col: it stays out.
        #expect(bar.settings == ["WiFi": 18, "Bluetooth": 24])
        #expect(bar.former.isEmpty)
    }

    @Test func leavesAnIconThePersonBroughtBack() {
        let bar = FakeBar()
        bar.icons.replace([.volume])
        bar.settings["Sound"] = 18
        bar.icons.replace([.volume])
        #expect(bar.settings["Sound"] == 18)
        bar.icons.replace([])
        #expect(bar.settings["Sound"] == 18)
    }

    @Test func listsEachNetworkOnce() {
        let spots = WiFiReader.merged([
            .init(name: "Cafe", rssi: -50, isSecure: false, isKnown: false),
            .init(name: "Home", rssi: -80, isSecure: true, isKnown: true),
            .init(name: "Home", rssi: -61, isSecure: true, isKnown: true),
            .init(name: "Next door", rssi: -70, isSecure: true, isKnown: false),
        ])
        #expect(spots.map(\.name) == ["Home", "Cafe", "Next door"])
        #expect(spots.first?.rssi == -61)
    }

    @Test func drawsWhatItsSlotsSay() {
        let face = OneIconComposer.face(OneIconSetup(), readings: model(charging: true))
        #expect(face.ring == 0.82)
        #expect(face.figure == "82")
        #expect(face.showsBolt)
        #expect(face.dots == 3)
        #expect(!face.stops.isEmpty)

        var bare = OneIconSetup(showsFigure: false, showsBolt: false)
        bare.put(nil, in: \.centre)
        bare.put(nil, in: \.dots)
        let plain = OneIconComposer.face(bare, readings: model(charging: true))
        #expect(plain.figure == nil && !plain.showsBolt && plain.centre == nil && plain.dots == nil)
    }

    /// With every slot emptied there is still something to click.
    @Test func neverDrawsNothing() {
        let setup = OneIconSetup(ring: nil, centre: nil, dots: nil)
        #expect(OneIconComposer.face(setup, readings: model()).ring == 0)
    }

    @Test func keepsLongFiguresOutOfTheRing() {
        // "340K" does not fit in the ring's opening.
        #expect(OneIconComposer.face(OneIconSetup(ring: .network), readings: model()).figure == nil)
        #expect(OneIconComposer.face(OneIconSetup(), readings: model(battery: 1)).figure == "100")
    }

    @Test func unfoldsIntoItsReadingsInOrder() {
        let segments = OneIconComposer.segments([.network, .volume, .battery], from: model())
        #expect(segments.map(\.reading) == [.network, .volume, .battery])
        let frames = OneIconDrawing.frames(of: segments, side: 20)
        #expect(zip(frames, frames.dropFirst()).allSatisfy { $0.frame.maxX <= $1.frame.minX })
        for (segment, place) in zip(segments, frames) {
            #expect(OneIconDrawing.reading(at: place.frame.midX, of: segments, side: 20) == segment.reading)
        }
    }

    @Test func aMomentTakesTheRingAndTheCentre() {
        let face = OneIconComposer.moment(.volume, symbol: "airpodspro", setup: OneIconSetup(), readings: model(charging: true))
        #expect(face.ring == 0.7)
        #expect(face.figure == "70")
        #expect(!face.showsBolt)
        #expect(face.centre == .symbol("airpodspro"))
    }
}
