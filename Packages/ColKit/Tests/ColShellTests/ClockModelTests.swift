import ColClockFaces
import Foundation
import Testing
@testable import ColShell

@MainActor
struct ClockModelTests {
    private func withStore(_ body: (ClockStore) throws -> Void) throws {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("col-clock-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: folder) }
        try body(ClockStore(folder: folder))
    }

    @Test func aChoiceIsWrittenAtOnce() throws {
        try withStore { store in
            let model = ClockModel(store: store)
            model.choose(.flip)
            model.settings.colour = .green
            #expect(store.load().face == .flip && store.load().colour == .green)
        }
    }

    @Test func aDragIsWrittenWhenItEndsAndStaysInReach() throws {
        try withStore { store in
            var settings = ClockSettings()
            settings.face = .picture
            settings.picture = ClockPicture(id: "one")
            try store.save(settings)
            let model = ClockModel(store: store)
            model.move(by: CGSize(width: 80, height: 0))
            model.move(by: CGSize(width: 160, height: -10_000))
            #expect(model.settings.picture?.x == 1 && model.settings.picture?.y == 4)
            #expect(store.load().picture?.x == 0)
            model.settle()
            #expect(store.load().picture?.x == 1)
        }
    }

    @Test func removingThePictureShownGoesBackToTheSimpleClock() throws {
        try withStore { store in
            var settings = ClockSettings()
            settings.face = .picture
            settings.picture = ClockPicture(id: "one")
            try store.save(settings)
            let model = ClockModel(store: store)
            model.remove(ClockPicture(id: "one"))
            #expect(model.settings.face == .quiet && model.settings.pictures.isEmpty && store.load().pictures.isEmpty)
        }
    }

    @Test func everyFaceGetsItsThumbnail() async throws {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("col-clock-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: folder) }
        let model = ClockModel(store: ClockStore(folder: folder))
        await model.drawThumbnails()
        #expect(Set(model.thumbnails.keys) == Set(ClockModel.drawn.map(\.rawValue)))
        model.release()
        #expect(model.thumbnails.isEmpty)
    }

    @Test func aFileThatIsNoPictureIsSaidSo() throws {
        try withStore { store in
            let model = ClockModel(store: store)
            model.add(URL(fileURLWithPath: "/nowhere.png"))
            #expect(model.failed && model.settings.pictures.isEmpty)
        }
    }
}
