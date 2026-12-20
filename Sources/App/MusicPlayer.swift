import Foundation
import Observation

@MainActor
@Observable
final class MusicPlayer {
    var isPlaying = false
    var nowPlaying: String?
    var nowSection: UUID?
    func nextTrack() {}
}
