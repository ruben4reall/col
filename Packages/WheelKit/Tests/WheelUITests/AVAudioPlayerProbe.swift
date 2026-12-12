import AVFoundation

enum AVAudioPlayerProbe {
    static func duration(of data: Data) throws -> TimeInterval { try AVAudioPlayer(data: data).duration }
}
