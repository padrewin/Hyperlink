import AVFoundation
import UserNotifications

/// What the user sees when a link is copied.
enum CopyMessage: Int, CaseIterable {
    case onScreen, notification, none
}

/// The sound, which is separate from the message.
@MainActor
enum CopySound {
    private static var player: AVAudioPlayer?

    static func play(_ name: String) {
        guard let url = Bundle.main.url(forResource: name, withExtension: "caf") else { return }
        player = try? AVAudioPlayer(contentsOf: url)
        player?.play()
    }
}
