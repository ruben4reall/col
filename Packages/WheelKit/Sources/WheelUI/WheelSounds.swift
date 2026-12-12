import AppKit
import AVFoundation

/// The wheel's three small sounds, made here rather than shipped: a tick from petal to petal, a soft knock as the
/// wheel opens, two notes as a file lands.
@MainActor
final class WheelSounds {
    enum Sound: CaseIterable { case open, tick, drop }

    private var players: [Sound: [AVAudioPlayer]] = [:]
    private var next: [Sound: Int] = [:]

    /// Readies the players, so the first tick is on time. Called as a wheel opens.
    func prepare() {
        guard players.isEmpty else { return players.values.joined().forEach { $0.prepareToPlay() } }
        for sound in Sound.allCases {
            let data = Self.wave(sound)
            // Fast ticks overlap.
            players[sound] = (0..<(sound == .tick ? 4 : 1)).compactMap { _ in
                let player = try? AVAudioPlayer(data: data)
                player?.volume = sound == .tick ? 0.22 : 0.3
                player?.prepareToPlay()
                return player
            }
        }
    }

    func play(_ sound: Sound) {
        guard let players = players[sound], !players.isEmpty else { return }
        let i = next[sound, default: 0] % players.count
        next[sound] = i + 1
        players[i].currentTime = 0
        players[i].play()
    }

    func rest() { players.values.joined().forEach { $0.stop() } }

    /// Notes that die away, as a 16-bit mono WAV.
    static func wave(_ sound: Sound) -> Data {
        struct Note { var pitch, start, decay, level: Double }
        let notes: [Note], length: Double
        switch sound {
        case .tick:
            notes = [Note(pitch: 1650, start: 0, decay: 0.005, level: 0.6), Note(pitch: 2900, start: 0, decay: 0.0025, level: 0.3)]
            length = 0.04
        case .open:
            notes = [Note(pitch: 210, start: 0, decay: 0.022, level: 0.7), Note(pitch: 640, start: 0, decay: 0.008, level: 0.2)]
            length = 0.14
        case .drop:
            notes = [Note(pitch: 587.33, start: 0, decay: 0.05, level: 0.45), Note(pitch: 880, start: 0.07, decay: 0.08, level: 0.45)]
            length = 0.5
        }
        let rate = 44_100.0
        let samples = (0..<Int(length * rate)).map { i -> Int16 in
            let t = Double(i) / rate
            let value = notes.reduce(0.0) { sum, note in
                let u = t - note.start
                guard u >= 0 else { return sum }
                // A millisecond to come in: a note that starts at full strength clicks.
                return sum + note.level * min(1, u / 0.001) * exp(-u / note.decay) * sin(2 * .pi * note.pitch * u)
            }
            return Int16(max(-1, min(1, value)) * 32_000)
        }
        var data = Data()
        func put<T: FixedWidthInteger>(_ value: T) { withUnsafeBytes(of: value.littleEndian) { data.append(contentsOf: $0) } }
        let bytes = UInt32(samples.count * 2)
        data.append(Data("RIFF".utf8)); put(36 + bytes); data.append(Data("WAVEfmt ".utf8))
        put(UInt32(16)); put(UInt16(1)); put(UInt16(1)); put(UInt32(rate)); put(UInt32(rate) * 2); put(UInt16(2)); put(UInt16(16))
        data.append(Data("data".utf8)); put(bytes)
        samples.forEach { put($0) }
        return data
    }
}
