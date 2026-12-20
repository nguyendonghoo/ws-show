import Foundation

/// Effective music level: master × lane volume × duck factor of the cue on screen.
func musicGain(master: Double, lane: MusicLane, duck: MusicDuck, masterMuted: Bool) -> Double {
    if masterMuted || lane.muted { return 0 }
    let d: Double = switch duck { case .keep: 1; case .lower: 0.2; case .off: 0 }
    return master * lane.volume * d
}

/// Effective video-audio level of a cell.
func videoGain(master: Double, cell: Cell, masterMuted: Bool, blackout: Bool, blackoutMutes: Bool) -> Double {
    if masterMuted || cell.muted || (blackout && blackoutMutes) { return 0 }
    return master * cell.volume
}
