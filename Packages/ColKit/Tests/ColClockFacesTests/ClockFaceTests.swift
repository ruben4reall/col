import AppKit
import Testing
@testable import ColClockFaces

@MainActor
struct ClockFaceTests {
    private static let time = Calendar.current.date(from: DateComponents(year: 2026, month: 12, day: 12, hour: 10, minute: 9, second: 36))!

    private func draw(_ settings: ClockSettings, art: ClockArt? = nil, night: Bool = false, size: CGSize = CGSize(width: 320, height: 200)) -> CGImage? {
        let view = ClockFaceView(frame: CGRect(origin: .zero, size: size), settings: settings, art: art)
        view.lighting = night ? .night : .day
        view.heldTime = Self.time
        return view.picture(scale: 1)
    }

    /// The mean light of an image, 0 to 1, or of a part of it given in parts of its size, from its upper left.
    private func light(_ image: CGImage, in part: CGRect = CGRect(x: 0, y: 0, width: 1, height: 1)) -> Double {
        let width = image.width, height = image.height
        let context = CGContext(data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width, space: CGColorSpaceCreateDeviceGray(), bitmapInfo: 0)!
        context.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))
        let bytes = context.data!.assumingMemoryBound(to: UInt8.self)
        var sum = 0.0, count = 0.0
        for y in Int(part.minY * Double(height))..<Int(part.maxY * Double(height)) {
            for x in Int(part.minX * Double(width))..<Int(part.maxX * Double(width)) {
                sum += Double(bytes[y * width + x]) / 255
                count += 1
            }
        }
        return sum / max(count, 1)
    }

    @Test(arguments: ClockFace.allCases.filter { $0 != .picture })
    func everyFaceDrawsByDayAndDimsByNight(_ face: ClockFace) throws {
        var settings = ClockSettings()
        settings.face = face
        let day = try #require(draw(settings)), night = try #require(draw(settings, night: true))
        #expect(light(day) > 0.01)
        #expect(light(night) > 0.001 && light(night) < light(day))
    }

    @Test(arguments: ClockColour.allCases)
    func everyColourDraws(_ colour: ClockColour) throws {
        for face in ClockFace.allCases where face.hasColour {
            var settings = ClockSettings()
            settings.face = face
            settings.colour = colour
            #expect(light(try #require(draw(settings))) > 0.01)
        }
    }

    @Test(arguments: ClockPicture.Shape.allCases)
    func aPictureDrawsInEveryShape(_ shape: ClockPicture.Shape) throws {
        var settings = ClockSettings(), picture = ClockPicture(id: "one")
        settings.face = .picture
        picture.shape = shape
        settings.picture = picture
        let art = ClockArt(picture: .init(day: Pictures.disc(side: 400)))
        let day = try #require(draw(settings, art: art)), night = try #require(draw(settings, art: art, night: true))
        #expect(light(day) > 0.1 && light(night) < light(day) / 2)
    }

    /// A photograph that comes with its night and its hands shows them, and nothing of the day's.
    @Test func aPhotographBringsItsOwnNight() throws {
        var settings = ClockSettings(), picture = ClockPicture(id: "one")
        settings.face = .picture
        picture.shape = .full
        settings.picture = picture
        let clear = Pictures.draw(40, 40) { _ in }
        let art = ClockArt(picture: .init(day: Pictures.plain(width: 320, height: 200), night: Pictures.plain(width: 320, height: 200, gray: 0.2)),
                           hands: ["hour": .init(day: clear, night: clear), "minute": .init(day: clear, night: clear)])
        #expect(abs(light(try #require(draw(settings, art: art))) - 0.9) < 0.05)
        let dark = light(try #require(draw(settings, art: art, night: true)))
        // Grays move a little between colour spaces.
        #expect(dark > 0.1 && dark < 0.3)
    }

    /// The hands of a photograph turn about its middle: at ten past ten the hour hand is on the left, the minute hand on
    /// the right, and nothing hangs below.
    @Test func thePhotographsHandsTellTheTime() throws {
        var settings = ClockSettings(), picture = ClockPicture(id: "one")
        settings.face = .picture
        picture.shape = .full
        settings.picture = picture
        func hand(_ length: CGFloat) -> CGImage {
            Pictures.draw(200, 200) {
                $0.setFillColor(CGColor(gray: 1, alpha: 1))
                $0.fill(CGRect(x: 96, y: 100, width: 8, height: length))
            }
        }
        let art = ClockArt(picture: .init(day: Pictures.plain(width: 320, height: 200, gray: 0)), hands: ["hour": .init(day: hand(50)), "minute": .init(day: hand(80))])
        let image = try #require(draw(settings, art: art))
        let upperLeft = light(image, in: CGRect(x: 0, y: 0, width: 0.48, height: 0.48)), upperRight = light(image, in: CGRect(x: 0.52, y: 0, width: 0.48, height: 0.48))
        let below = light(image, in: CGRect(x: 0, y: 0.56, width: 1, height: 0.44))
        #expect(upperLeft > 0.01 && upperRight > upperLeft && below < 0.002)
    }

    @Test func withoutItsPictureTheFaceStillDraws() {
        var settings = ClockSettings()
        settings.face = .picture
        #expect(draw(settings) != nil)
    }
}
