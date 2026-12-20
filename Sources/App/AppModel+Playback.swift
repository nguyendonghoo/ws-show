import Foundation

extension AppModel {
    var liveRef: CueRef? { _ = playback?.tick; return playback?.transport.live }
    var nextRef: CueRef? { _ = playback?.tick; return playback?.transport.next }
    var musicSectionID: UUID? { playback?.music.nowSection }

    func fire(_ ref: CueRef) { playback?.fire(ref) }
    func fireCell(_ ref: CueRef, cell: Int) { playback?.fireCell(ref, cell: cell) }

    func setEmergency(_ ref: CueRef?) { commit { $0.emergencyCue = ref } }
}
