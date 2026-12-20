import Foundation
import Observation

/// Owns the transport and drives the engines. Filled in by the engine/music/live tasks.
@MainActor
@Observable
final class Playback {
    let transport: Transport
    let music = MusicPlayer()
    @ObservationIgnored weak var model: AppModel?
    var tick = 0      // bumped after every transport change so views refresh

    init(model: AppModel) {
        self.model = model
        transport = Transport(show: model.show)
    }

    var now: TimeInterval { ProcessInfo.processInfo.systemUptime }

    func showChanged() { if let m = model { transport.update(show: m.show) }; tick += 1 }
    func selectTab(_ id: UUID) { transport.selectTab(id); tick += 1 }
    func fire(_ ref: CueRef) { execute(transport.fire(ref, now: now)) }
    func toggleLane(_ section: UUID) { }

    func execute(_ cmds: [PlayerCommand]) { tick += 1 }
}
