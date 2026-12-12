import CoreGraphics
import Foundation
import ImageIO
import Testing
import UniformTypeIdentifiers
@testable import ColClockFaces

struct ClockSettingsTests {
    private func date(_ text: String) -> Date {
        let formatter = ISO8601DateFormatter()
        return formatter.date(from: text)!
    }

    private let utc = TimeZone(identifier: "UTC")!

    // MARK: The file

    @Test func everythingChosenComesBack() throws {
        var settings = ClockSettings()
        settings.face = .pilot
        settings.colour = .salmon
        settings.glow = .orange
        settings.night = .never
        settings.showsDate = false
        var picture = ClockPicture(id: "one")
        picture.shape = .full
        picture.dials = [.init(shows: .week, x: 0, y: 0.2)]
        settings.picture = picture
        let read = try JSONDecoder().decode(ClockSettings.self, from: JSONEncoder().encode(settings))
        #expect(read == settings)
    }

    @Test func aFileFromAnotherVersionKeepsWhatItShares() throws {
        let file = #"{"face":"sundial","colour":"green","night":4,"showsSeconds":false,"later":[1,2]}"#
        let read = try JSONDecoder().decode(ClockSettings.self, from: Data(file.utf8))
        #expect(read.face == .quiet && read.colour == .green && read.night == .automatic && !read.showsSeconds && read.showsDate)
    }

    @Test func aPicturesPlaceStaysWithinReason() throws {
        let file = #"{"id":"one","shape":"hexagon","zoom":900,"reach":-3,"x":12,"dials":"none"}"#
        let read = try JSONDecoder().decode(ClockPicture.self, from: Data(file.utf8))
        #expect(read.shape == .cased && read.zoom == 4 && read.reach == 0.1 && read.x == 4 && read.y == 0 && read.dials.isEmpty)
    }

    @Test func thePictureIsTheOneChosenOrElseTheFirst() {
        var settings = ClockSettings()
        #expect(settings.picture == nil)
        settings.picture = ClockPicture(id: "one")
        settings.picture = ClockPicture(id: "two")
        #expect(settings.pictures.map(\.id) == ["one", "two"] && settings.picture?.id == "two")
        settings.pictureID = "gone"
        #expect(settings.picture?.id == "one")
        settings.picture?.zoom = 2
        #expect(settings.pictures.count == 2 && settings.pictures[0].zoom == 2)
    }

    // MARK: Time

    @Test func theLightsGoOutFromEightToSeven() {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = utc
        func night(_ text: String) -> Bool { ClockNight.automatic.isNight(at: date(text), calendar: calendar) }
        #expect(!night("2026-12-12T19:59:59Z") && night("2026-12-12T20:00:00Z"))
        #expect(night("2026-12-12T06:59:59Z") && !night("2026-12-12T07:00:00Z"))
        #expect(ClockNight.always.isNight(at: date("2026-12-12T12:00:00Z")) && !ClockNight.never.isNight(at: date("2026-12-12T00:00:00Z")))
    }

    @Test func theHandsStandWhereTheTimeSays() {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = utc
        let three = ClockTime(date("2026-12-12T15:00:00Z"), calendar: calendar)
        #expect(abs(three.hourAngle - .pi / 2) < 1e-9 && three.minuteAngle == 0 && three.secondAngle == 0)
        let half = ClockTime(date("2026-12-12T06:30:30Z"), calendar: calendar)
        #expect(abs(half.secondAngle - .pi) < 1e-6)
        #expect(abs(half.minuteAngle - 30.5 / 60 * 2 * .pi) < 1e-6)
        #expect(abs(half.hourAngle - (6 + 30.5 / 60) / 12 * 2 * .pi) < 1e-6)
    }

    @Test func midnightAndNoonAreTwelveOnATwelveHourClock() {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = utc
        let midnight = ClockTime(date("2026-12-12T00:05:00Z"), calendar: calendar), noon = ClockTime(date("2026-12-12T12:05:00Z"), calendar: calendar)
        #expect(ClockText.hour(midnight, padded: false, twelve: true) == "12" && ClockText.hour(noon, padded: false, twelve: true) == "12")
        #expect(ClockText.hour(midnight, padded: true, twelve: false) == "00" && ClockText.hour(noon, padded: true, twelve: false) == "12")
    }

    @Test func theSmallDialsFollowTheCalendar() {
        func turn(_ shows: ClockPicture.Dial.Shows, _ text: String) -> Double {
            ClockPicture.Dial(shows: shows, x: 0, y: 0).turn(at: date(text), in: utc)
        }
        // Saturday 12 December 2026, in week 50, two years after a leap year.
        let day = "2026-12-12T10:09:00Z"
        #expect(turn(.weekday, day) == 6.0 / 7 && turn(.date, day) == 12.0 / 31 && turn(.month, day) == 11.0 / 12)
        #expect(turn(.week, day) == 50.0 / 52 && turn(.leap, day) == 0.5)
        // What stands at twelve.
        #expect(turn(.weekday, "2026-12-13T10:00:00Z") == 0 && turn(.date, "2026-12-31T10:00:00Z") == 0)
        #expect(turn(.month, "2028-01-09T10:00:00Z") == 0 && turn(.leap, "2028-01-09T10:00:00Z") == 0)
        // A year of 53 weeks: the last one stands with the first.
        #expect(turn(.week, "2026-12-31T10:00:00Z") == 1.0 / 52)
    }

    // MARK: The folder

    private func withStore(_ body: (ClockStore) throws -> Void) throws {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("col-clock-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: folder) }
        try body(ClockStore(folder: folder))
    }

    private func write(_ image: CGImage, to url: URL, as type: UTType = .png, properties: [CFString: Any] = [:]) throws {
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        let destination = try #require(CGImageDestinationCreateWithURL(url as CFURL, type.identifier as CFString, 1, nil))
        CGImageDestinationAddImage(destination, image, properties as CFDictionary)
        #expect(CGImageDestinationFinalize(destination))
    }

    @Test func settingsAreReadBackAndTheirStampChanges() throws {
        try withStore { store in
            #expect(store.load() == ClockSettings() && store.stamp == [nil, nil])
            var settings = ClockSettings()
            settings.face = .flip
            try store.save(settings)
            #expect(store.load() == settings && store.stamp[0] != nil)
            try Data("not json".utf8).write(to: store.folder.appendingPathComponent("clock.json"))
            #expect(store.load() == ClockSettings())
        }
    }

    @Test func aPicturesNameNeverLeavesTheFolder() {
        let store = ClockStore(folder: URL(fileURLWithPath: "/tmp/clock"))
        for name in ["../../../etc", "/etc/passwd", "..", "a/../../b"] {
            #expect(store.folder(of: name).standardizedFileURL.path.hasPrefix("/tmp/clock/Pictures"))
        }
    }

    @Test func removingANamelessPictureRemovesNothing() throws {
        try withStore { store in
            try write(Pictures.disc(side: 20), to: store.folder(of: "one").appendingPathComponent("picture.heic"))
            store.remove("..")
            store.remove("")
            #expect(FileManager.default.fileExists(atPath: store.folder(of: "one").path))
        }
    }

    @Test func anAddedPictureForgetsWhereItWasTaken() throws {
        try withStore { store in
            let photo = store.folder.appendingPathComponent("photo.jpg")
            try write(Pictures.plain(width: 60, height: 40), to: photo, as: .jpeg, properties: [
                kCGImagePropertyGPSDictionary: [kCGImagePropertyGPSLatitude: 46.3, kCGImagePropertyGPSLatitudeRef: "N"],
            ])
            let added = try store.add(photo)
            #expect(added.shape == .cased && added.name == "photo")
            let kept = store.folder(of: added.id).appendingPathComponent("picture.heic")
            let source = try #require(CGImageSourceCreateWithURL(kept as CFURL, nil))
            let properties = try #require(CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any])
            #expect(properties[kCGImagePropertyGPSDictionary] == nil)
            let art = try #require(store.art(for: added))
            #expect(art.picture.day.width == 60 && art.picture.night == nil && !art.hasHands)
            #expect(store.art(for: added, side: 30)?.picture.day.width == 30)
        }
    }

    @Test func aClockAlreadyCutOutHangsOnTheWall() throws {
        try withStore { store in
            let cut = store.folder.appendingPathComponent("cut.png")
            try write(Pictures.disc(side: 80), to: cut)
            #expect(try store.add(cut).shape == .free)
        }
    }

    @Test func whatIsNotAPictureIsRefused() throws {
        try withStore { store in
            try FileManager.default.createDirectory(at: store.folder, withIntermediateDirectories: true)
            let text = store.folder.appendingPathComponent("text.png")
            try Data("not a picture".utf8).write(to: text)
            #expect(throws: ClockStore.PictureError.self) { try store.add(text) }
        }
    }

    @Test func handsComeWithTheirPicture() throws {
        try withStore { store in
            var picture = ClockPicture(id: "one")
            picture.dials = [.init(shows: .date, x: 0.3, y: 0)]
            let folder = store.folder(of: "one")
            for name in ["picture", "picture-night", "hour", "minute", "minute-night", "date", "weekday"] {
                try write(Pictures.disc(side: name.hasPrefix("picture") ? 100 : 50), to: folder.appendingPathComponent(name + ".heic"))
            }
            let art = try #require(store.art(for: picture, side: 50))
            #expect(art.hasHands && art.picture.night != nil)
            // The weekday has no dial here: its hand is left alone.
            #expect(Set(art.hands.keys) == ["hour", "minute", "date"])
            #expect(art.hands["hour"]?.night == nil && art.hands["minute"]?.night != nil)
            // The hands keep the picture's scale.
            #expect(art.picture.day.width == 50 && art.hands["hour"]?.day.width == 25)
        }
    }
}

/// Small pictures to test with.
enum Pictures {
    static func draw(_ width: Int, _ height: Int, _ body: (CGContext) -> Void) -> CGImage {
        let context = CGContext(data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0, space: CGColorSpace(name: CGColorSpace.sRGB)!,
                                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
        body(context)
        return context.makeImage()!
    }

    static func disc(side: Int) -> CGImage {
        draw(side, side) {
            $0.setFillColor(CGColor(gray: 0.9, alpha: 1))
            $0.fillEllipse(in: CGRect(x: 0, y: 0, width: side, height: side))
        }
    }

    static func plain(width: Int, height: Int, gray: CGFloat = 0.9) -> CGImage {
        draw(width, height) {
            $0.setFillColor(CGColor(gray: gray, alpha: 1))
            $0.fill(CGRect(x: 0, y: 0, width: width, height: height))
        }
    }
}
