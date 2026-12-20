import Foundation

// Playback wiring is filled in by later tasks (engine, transport, music).
extension AppModel {
    var liveRef: CueRef? { playback?.transport.live }
    var nextRef: CueRef? { playback?.transport.next }
    var musicSectionID: UUID? { playback?.transport.musicSection }

    func fire(_ ref: CueRef) { playback?.fire(ref) }
}
