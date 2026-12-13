import ColCore
import Foundation
import Testing

struct OneIconTests {
    @Test func fourDotsSayAShareByQuarters() {
        #expect(OneIconMath.dots(for: 0) == 0)
        #expect(OneIconMath.dots(for: 0.03) == 1)
        #expect(OneIconMath.dots(for: 0.48) == 2)
        #expect(OneIconMath.dots(for: 0.75) == 3)
        #expect(OneIconMath.dots(for: 0.9) == 4)
        #expect(OneIconMath.dots(for: 1.4) == 4)
        #expect(ReadingValue(fraction: 0.9, isOff: true).litDots == 0)
        #expect(ReadingValue(fraction: 0.1, dots: 3).litDots == 3)
    }

    @Test func trafficIsReadByPowersOfTen() {
        #expect([0, 999, 12_000, 300_000, 2_000_000, 80_000_000].map(OneIconMath.dots(forRate:)) == [0, 0, 1, 2, 3, 4])
        #expect(OneIconMath.fraction(forRate: 500) == 0)
        #expect(abs(OneIconMath.fraction(forRate: 100_000) - 0.4) < 0.001)
        #expect(OneIconMath.fraction(forRate: 1e12) == 1)
        #expect([0, 12_300, 999_700, 3_440_000, 42_000_000].map(OneIconMath.shortRate) == ["0K", "12K", "1.0M", "3.4M", "42M"])
    }

    @Test func aWeakSignalIsWeak() {
        #expect(OneIconMath.strength(rssi: -45) == 1)
        #expect(OneIconMath.strength(rssi: -70) == 0.5)
        #expect(OneIconMath.strength(rssi: -95) == 0)
        // No signal at all is reported as zero, not as a perfect one.
        #expect(OneIconMath.strength(rssi: 0) == 0)
    }

    @Test func aWholeRingIsOnePiece() {
        #expect(OneIconRing.pieces(fraction: 1, gaps: []) == [.init(from: 0, to: 1, isLit: true)])
        #expect(OneIconRing.pieces(fraction: nil, gaps: []) == [.init(from: 0, to: 1, isLit: false)])
    }

    @Test func theRingOpensForItsFigureAndItsBoltAndStillTellsTheTruth() {
        let gaps = OneIconRing.gaps(figure: 2, bolt: true)
        for percent in [1, 9, 37, 50, 63, 90, 99] {
            let pieces = OneIconRing.pieces(fraction: Double(percent) / 100, gaps: gaps)
            for piece in pieces {
                #expect(piece.from < piece.to)
                #expect(!gaps.contains { $0.lowerBound < piece.to - 1e-9 && $0.upperBound > piece.from + 1e-9 })
            }
            let lit = pieces.filter(\.isLit).reduce(0) { $0 + $1.to - $1.from }
            let all = pieces.reduce(0) { $0 + $1.to - $1.from }
            #expect(abs(lit / all - Double(percent) / 100) < 0.03)
        }
        // A wider figure opens the ring wider.
        #expect(OneIconRing.gaps(figure: 3, bolt: false)[0].upperBound > OneIconRing.gaps(figure: 2, bolt: false)[0].upperBound)
        #expect(OneIconRing.gaps(figure: 0, bolt: false).isEmpty)
    }

    @Test func theDotsStayClearOfTheRing() {
        // In degrees on their circle: the dots are under the ring's two ends, evenly apart and centred.
        let dots = OneIconRing.dotAngles
        #expect(dots.first! - OneIconRing.start >= 20)
        #expect(OneIconRing.end + 360 - dots.last! >= 20)
        #expect((dots.first! + dots.last!) / 2 == 270)
    }

    @Test func automaticTakesAColourOnlyToSaySomething() {
        #expect(OneIconColour.automatic(.battery, ReadingValue(fraction: 0.6)) == nil)
        #expect(OneIconColour.automatic(.battery, ReadingValue(fraction: 0.6, isPlugged: true)) == .green)
        #expect(OneIconColour.automatic(.battery, ReadingValue(fraction: 0.6, isPlugged: true, isLowPower: true)) == .yellow)
        #expect(OneIconColour.automatic(.battery, ReadingValue(fraction: 0.14)) == .red)
        #expect(OneIconColour.automatic(.memory, ReadingValue(fraction: 0.5)) == nil)
        #expect(OneIconColour.automatic(.memory, ReadingValue(fraction: 0.85)) == .orange)
        #expect(OneIconColour.automatic(.volume, ReadingValue(fraction: 1)) == nil)
        #expect(OneIconColour.automatic(.battery, ReadingValue()) == nil)
    }

    @Test func aReadingIsNeverTwiceInTheMark() {
        var setup = OneIconSetup()
        setup.put(.volume, in: \.ring)
        #expect(setup.ring == .volume && setup.centre == .wifi && setup.dots == .battery)
        setup.put(nil, in: \.centre)
        #expect(setup.centre == nil)
        setup.put(.battery, in: \.centre)
        #expect(setup.centre == .battery && setup.dots == nil)
        #expect(setup.inTheMark == [.volume, .battery])
    }

    @Test func aSetupSurvivesBeingSavedAndAFutureOne() throws {
        for profile in OneIconProfile.builtIn {
            let saved = try JSONEncoder().encode(profile)
            #expect(try JSONDecoder().decode(OneIconProfile.self, from: saved) == profile)
        }
        // A slot left empty on purpose stays empty; an unknown reading, colour or key does no harm.
        let future = #"{"ring":"fan","centre":"wifi","colour":"plaid","unfolded":["wifi","fan"],"glow":3}"#
        let setup = try JSONDecoder().decode(OneIconSetup.self, from: Data(future.utf8))
        #expect(setup == OneIconSetup(ring: nil, centre: .wifi, dots: nil, unfolded: [.wifi]))
    }

    @Test func builtInProfilesAreDistinct() {
        let profiles = OneIconProfile.builtIn
        #expect(Set(profiles.map(\.id)).count == profiles.count)
        for (index, profile) in profiles.enumerated() {
            #expect(!profiles[(index + 1)...].contains { $0.setup == profile.setup })
        }
    }

    @Test func durationsReadAsThePersonWritesThem() {
        let english = Locale(identifier: "en_US")
        #expect(OneIconMath.duration(minutes: 35, locale: english) == "35 min")
        #expect(OneIconMath.duration(minutes: 185, locale: english) == "3 hr, 5 min")
        #expect(OneIconMath.uptime(seconds: 93_600, locale: english).contains("1 day"))
    }
}
