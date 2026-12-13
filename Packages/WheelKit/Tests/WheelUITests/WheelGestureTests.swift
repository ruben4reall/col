import AppKit
import Testing
import WheelEngine
@testable import WheelUI

/// A press, and what the watch would see step after step.
private struct Hand {
    var gesture = WheelGesture()
    var time: TimeInterval = 0
    var point = CGPoint(x: 500, y: 500)
    var count = 10
    static let file = URL(fileURLWithPath: "/tmp/photo.heic")

    init(keys: WheelKeys = .standard, files: [URL] = [Hand.file], ignored: Bool = false) {
        gesture.keys = keys
        gesture.files = { files }
        gesture.isIgnored = { _ in ignored }
    }

    mutating func press(_ flags: NSEvent.ModifierFlags = []) { gesture.press(at: point, flags: flags, count: count) }

    /// The drag begins: the pasteboard's count moves, and the pointer with it.
    mutating func drag(_ flags: NSEvent.ModifierFlags = []) -> WheelGesture.Event? {
        count += 1
        point.x += 20
        return step(flags)
    }

    mutating func step(_ flags: NSEvent.ModifierFlags = [], down: Bool = true, escape: Bool = false) -> WheelGesture.Event? {
        time += 1.0 / 60
        return gesture.step(.init(time: time, buttonDown: down, location: point, flags: flags, escape: escape, count: count))
    }
}

@Suite struct WheelGestureTests {
    @Test func aKeyTappedDuringAFileDragOpensItsWheel() {
        for (flag, mode) in [(NSEvent.ModifierFlags.shift, WheelMode.convert), (.command, .tools), (.control, .actions)] {
            var hand = Hand()
            hand.press()
            #expect(hand.drag() == nil)
            #expect(hand.step(flag) == .open(mode, [Hand.file]))
            // Letting go of the key leaves the wheel open.
            #expect(hand.step() == nil)
            #expect(hand.step(down: false) == .ended)
        }
    }

    @Test func aKeyHeldBeforeTheDragOpensItsWheelExceptTheRightClicks() {
        var hand = Hand()
        hand.press(.shift)
        #expect(hand.drag(.shift) == .open(.convert, [Hand.file]))
        hand = Hand()
        hand.press(.control)
        #expect(hand.drag(.control) == nil)
    }

    @Test func anotherKeySwitchesAndTheSameKeyCloses() {
        var hand = Hand()
        hand.press()
        _ = hand.drag()
        #expect(hand.step(.shift) == .open(.convert, [Hand.file]))
        #expect(hand.step([.shift, .command]) == .open(.tools, [Hand.file]))
        #expect(hand.step() == nil)
        #expect(hand.step(.command) == .close)
        #expect(hand.step() == nil)
        #expect(hand.step(.command) == .open(.tools, [Hand.file]))
    }

    @Test func escapeClosesUntilAKeyIsTappedAgain() {
        var hand = Hand()
        hand.press()
        _ = hand.drag()
        _ = hand.step(.shift)
        #expect(hand.step(escape: true) == .close)
        #expect(hand.step(escape: true) == nil)
        #expect(hand.step() == nil)
        #expect(hand.step(.shift) == .open(.convert, [Hand.file]))
    }

    @Test func aClickATextDragAndTheDockOpenNothing() {
        // A click: the count never moves.
        var hand = Hand()
        hand.press()
        #expect(hand.step(.shift) == nil)
        // A drag of text: no files, however long it is asked.
        hand = Hand(files: [])
        hand.press()
        #expect(hand.drag(.shift) == nil)
        hand.time += WheelGesture.patience
        #expect(hand.step(.shift) == nil)
        #expect(hand.gesture.isHopeless)
        // The Dock.
        hand = Hand(ignored: true)
        hand.press()
        #expect(hand.drag(.shift) == nil)
        #expect(hand.gesture.isHopeless)
    }

    /// The pasteboard says a drag began a moment before its files are there.
    @Test func filesThatComeAMomentLateStillOpenTheWheel() {
        var hand = Hand(files: [])
        hand.press()
        #expect(hand.drag() == nil)
        #expect(!hand.gesture.isHopeless)
        hand.gesture.files = { [Hand.file] }
        #expect(hand.step(.command) == .open(.tools, [Hand.file]))
    }

    @Test @MainActor func theMiddleHoldsEveryLengthOfName() {
        for name in ["JPG", "875 ko", "Retirer le mot de passe", "Afficher dans le Finder", "Lautstärke angleichen", "Komprimieren"] {
            let (text, font) = WheelLabel.wrapped(name, width: 64)
            #expect(text.replacingOccurrences(of: "\n", with: " ") == name)
            let lines = text.components(separatedBy: "\n")
            #expect(lines.count <= 3)
            #expect(lines.allSatisfy { ($0 as NSString).size(withAttributes: [.font: font]).width <= 64 }, "\(text) at \(font.pointSize)")
        }
    }

    @Test func aWheelTurnedOffHasNoKey() {
        var hand = Hand(keys: WheelKeys([.convert: .option]))
        hand.press()
        _ = hand.drag()
        #expect(hand.step(.shift) == nil)
        #expect(hand.step(.command) == nil)
        #expect(hand.step(.option) == .open(.convert, [Hand.file]))
    }

    @Test func theDockIsWhereItTakesRoom() {
        let frame = CGRect(x: 0, y: 0, width: 1000, height: 800)
        let bottom = CGRect(x: 0, y: 70, width: 1000, height: 700)
        #expect(DockArea.contains(CGPoint(x: 500, y: 30), frame: frame, visible: bottom, edge: nil))
        #expect(!DockArea.contains(CGPoint(x: 500, y: 90), frame: frame, visible: bottom, edge: nil))
        let left = CGRect(x: 70, y: 0, width: 930, height: 770)
        #expect(DockArea.contains(CGPoint(x: 20, y: 400), frame: frame, visible: left, edge: "left"))
        #expect(!DockArea.contains(CGPoint(x: 500, y: 3), frame: frame, visible: left, edge: "left"))
    }
}

@Suite struct WheelLayoutTests {
    @Test func everyPetalIsHitWhereItsLabelIs() {
        for count in 1...20 {
            let layout = WheelLayout(count: count)
            #expect(layout.petals.count == count)
            for i in 0..<count { #expect(layout.index(at: layout.labelCentre(i)) == i, "petal \(i) of \(count)") }
        }
    }

    @Test func theHoleAndTheOutsideAreNobodys() {
        for count in [1, 7, 8, 13] {
            let layout = WheelLayout(count: count)
            #expect(layout.index(at: .zero) == nil)
            #expect(layout.index(at: CGPoint(x: 30, y: 10)) == nil)
            #expect(layout.index(at: CGPoint(x: layout.radius + 20, y: 0)) == nil)
        }
    }

    @Test func theFirstPetalIsAtTheTopAndTheRestFollowClockwise() {
        let layout = WheelLayout(count: 8)
        #expect(layout.index(at: CGPoint(x: 0, y: 90)) == 0)
        #expect(layout.index(at: CGPoint(x: 90, y: 0)) == 2)
        #expect(layout.index(at: CGPoint(x: 0, y: -90)) == 4)
    }

    @Test func petalsKeepInsideTheGlassAndApart() {
        for count in 2...16 {
            let layout = WheelLayout(count: count)
            let paths = (0..<count).map { layout.path($0) }
            for (i, path) in paths.enumerated() {
                let box = path.boundingBoxOfPath
                #expect(max(abs(box.minX), abs(box.maxX), abs(box.minY), abs(box.maxY)) <= layout.radius)
                #expect(path.contains(layout.labelCentre(i)))
                for (j, other) in paths.enumerated() where j != i { #expect(!other.contains(layout.labelCentre(i))) }
            }
        }
    }

    @Test @MainActor func theGlassStaysOnTheScreen() {
        let layout = WheelLayout(count: 8)
        let screen = CGRect(x: 0, y: 0, width: 1440, height: 870)
        for point in [CGPoint(x: 2, y: 2), CGPoint(x: 1439, y: 869), CGPoint(x: 700, y: 400)] {
            let frame = WheelController.frame(around: point, layout: layout, within: screen)
            let glass = CGRect(x: frame.midX - layout.radius, y: frame.midY - layout.radius, width: layout.radius * 2, height: layout.radius * 2)
            #expect(screen.contains(glass))
        }
        let free = WheelController.frame(around: CGPoint(x: 700, y: 400), layout: layout, within: screen)
        #expect(abs(free.midX - 700) <= 1 && abs(free.midY - 400) <= 1)
    }
}

@Suite struct WheelDropTests {
    @Test @MainActor func neverAMove() {
        #expect(WheelDropView.operation(among: .every) == .generic)
        #expect(WheelDropView.operation(among: [.copy, .move]) == .copy)
        #expect(WheelDropView.operation(among: .link) == .link)
        #expect(WheelDropView.operation(among: .move) == [])
    }

    @Test @MainActor func soundsArePlayableAndGentle() throws {
        for sound in WheelSounds.Sound.allCases {
            let data = WheelSounds.wave(sound)
            let player = try AVAudioPlayerProbe.duration(of: data)
            #expect(player > 0.02 && player < 0.6)
        }
    }
}
