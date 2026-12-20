import Foundation

enum PlayerCommand: Equatable {
    case play(cue: CueRef, itemIndex: Int, transition: TransitionKind, seconds: Double, resumeAt: Double?)
    case finishTransitionNow
    case pauseLoop(cue: CueRef)            // keep the loop player paused for a later resume
    case setBlackout(Bool), setLogo(Bool)
    case startLaneMusic(section: UUID)     // fade previous lane out, this lane in
    case stopMusic
}

/// Pure playback state machine. Returns commands; never touches AVFoundation.
final class Transport {
    static let debounce: TimeInterval = 0.4

    private(set) var show: Show
    private(set) var live: CueRef?
    private(set) var liveItemIndex = 0
    private(set) var next: CueRef?
    private(set) var blackout = false
    private(set) var logo = false
    private(set) var isTransitioning = false
    private(set) var activeTab: UUID?
    private(set) var musicSection: UUID?
    private(set) var lastLoop: (cue: CueRef, position: Double)?
    private var lastAction: TimeInterval = -.infinity

    init(show: Show) {
        self.show = show
        activeTab = show.tabs.first?.id
        if let t = activeTab { next = show.cues(in: t).first }
    }

    func update(show: Show) {
        self.show = show
        if let l = live, show.block(l) == nil { live = nil; liveItemIndex = 0 }
        if let n = next, show.block(n) == nil { next = nil }
        if let l = lastLoop, show.block(l.cue) == nil { lastLoop = nil }
        if activeTab.map({ show.tab($0) == nil }) ?? true { activeTab = show.tabs.first?.id }
        // Nothing queued and nothing on air (e.g. the script was rewritten on disk): queue the first cue again.
        if next == nil, live == nil, let t = activeTab { next = show.cues(in: t).first }
    }

    func selectTab(_ id: UUID) { if show.tab(id) != nil { activeTab = id } }

    var liveState: LiveState? {
        guard let l = live else { return nil }
        let pos = (lastLoop?.cue == l) ? lastLoop!.position : 0
        return LiveState(cue: l, itemIndex: liveItemIndex, position: pos, musicSection: musicSection, musicIndex: nil, musicPosition: nil)
    }

    // MARK: operator actions

    func go(now: TimeInterval) -> [PlayerCommand] {
        guard accept(now) else { return [] }
        var cmds = finishPendingTransition()
        if let l = live, let b = show.block(l), b.settings.playMode == .hold, liveItemIndex < b.cells.count - 1 {
            liveItemIndex += 1
            return cmds + [stepCommand(l, b)]
        }
        guard let n = next else { return cmds }
        cmds += start(n)
        return cmds
    }

    func fire(_ ref: CueRef, now: TimeInterval, force: Bool = false) -> [PlayerCommand] {
        guard ref != live, show.block(ref) != nil else { return [] }
        if force { lastAction = now } else if !accept(now) { return [] }
        return finishPendingTransition() + start(ref)
    }

    /// Start a group at one of its cells (operator clicked that cell). Images: open on that image.
    /// Videos: start at the cell's offset in the group (sum of earlier cells' durations). Works on the live cue too.
    func fireCell(_ ref: CueRef, cell: Int, now: TimeInterval) -> [PlayerCommand] {
        guard let b = show.block(ref), b.cells.indices.contains(cell), accept(now) else { return [] }
        let images = show.kinds(of: b).allSatisfy { $0 == .image }
        if images {
            if ref == live {
                liveItemIndex = cell
                return finishPendingTransition() + [stepCommand(ref, b)]
            }
            var cmds = finishPendingTransition() + start(ref)
            liveItemIndex = cell
            cmds = cmds.map { c in
                if case let .play(cue, _, tr, s, r) = c, cue == ref { return .play(cue: cue, itemIndex: cell, transition: tr, seconds: s, resumeAt: r) }
                return c
            }
            return cmds
        }
        // +0.05 s: land safely inside the clip even if the stored duration is rounded a little short
        let offset = cell == 0 ? 0 : b.cells.prefix(cell).reduce(0.05) { $0 + (show.item($1.media)?.duration ?? 0) }
        return finishPendingTransition() + start(ref, resumeAt: offset)
    }

    /// Backup background: put `ref` on air without moving NEXT, the active tab, the music or the loop memory.
    func fireOverlay(_ ref: CueRef, now: TimeInterval) -> [PlayerCommand] {
        guard ref != live, let b = show.block(ref) else { return [] }
        lastAction = now
        var cmds = finishPendingTransition()
        if let l = live, let lb = show.block(l), lb.settings.playMode == .loop, b.settings.playMode != .loop { cmds.append(.pauseLoop(cue: l)) }
        live = ref; liveItemIndex = 0
        isTransitioning = true
        cmds.append(.play(cue: ref, itemIndex: 0, transition: .crossfade, seconds: 0.3, resumeAt: nil))
        return cmds
    }

    /// Leave the backup background: back to `ref` at the image / position it was on; NEXT stays what it was.
    func returnFromOverlay(to ref: CueRef, itemIndex: Int, position: Double?, now: TimeInterval) -> [PlayerCommand] {
        guard show.block(ref) != nil else { return [] }
        lastAction = now
        let keepNext = next, keepTab = activeTab
        var cmds = finishPendingTransition() + start(ref, resumeAt: position)
        next = keepNext; activeTab = keepTab
        liveItemIndex = itemIndex
        isTransitioning = true
        cmds = cmds.map { c in
            if case let .play(cue, _, _, _, r) = c, cue == ref { return .play(cue: cue, itemIndex: itemIndex, transition: .crossfade, seconds: 0.3, resumeAt: r) }
            return c
        }
        return cmds
    }

    func back(now: TimeInterval) -> [PlayerCommand] {
        guard let l = live, let b = show.block(l), b.settings.playMode == .hold, liveItemIndex > 0, accept(now) else { return [] }
        let cmds = finishPendingTransition()
        liveItemIndex -= 1
        return cmds + [stepCommand(l, b)]
    }

    func moveNext(by delta: Int) {
        guard let tab = activeTab else { return }
        let cues = show.cues(in: tab)
        guard !cues.isEmpty else { return }
        let base: Int
        if let n = next, let i = cues.firstIndex(of: n) { base = i }
        else if let l = live, let i = cues.firstIndex(of: l) { base = i }
        else { base = -1 }
        next = cues[max(0, min(cues.count - 1, base + delta))]
    }

    func jumpToSection(_ index: Int, now: TimeInterval) -> [PlayerCommand] {
        guard let tab = activeTab.flatMap(show.tab), tab.sections.indices.contains(index),
              let first = tab.sections[index].blocks.first else { return [] }
        return fire(CueRef(tab: tab.id, block: first.id), now: now)
    }

    func toggleBlackout() -> [PlayerCommand] { blackout.toggle(); return [.setBlackout(blackout)] }
    func toggleLogo() -> [PlayerCommand] { logo.toggle(); return [.setLogo(logo)] }

    // MARK: engine reports

    func itemEnded(position: Double, now: TimeInterval) -> [PlayerCommand] {
        lastAction = now
        guard let l = live, let b = show.block(l), b.settings.playMode != .hold else { return [] }
        switch b.settings.endAction {
        case .next:
            guard let n = next else { return [] }
            return finishPendingTransition() + start(n)
        case .returnToLoop:
            if let loop = lastLoop, loop.cue != l, show.block(loop.cue) != nil {
                return finishPendingTransition() + start(loop.cue, resumeAt: loop.position)
            }
            blackout = true
            return [.setBlackout(true)]
        case .holdLastFrame: return []
        case .black: blackout = true; return [.setBlackout(true)]
        case .logo: logo = true; return [.setLogo(true)]
        }
    }

    func loopPosition(_ pos: Double) {
        if let l = live, lastLoop?.cue == l { lastLoop = (l, pos) }
    }

    func transitionFinished() { isTransitioning = false }

    /// Music was stopped or switched by hand.
    func musicStopped() { musicSection = nil }
    func musicStarted(section: UUID) { musicSection = section }

    // MARK: internals

    private func accept(_ now: TimeInterval) -> Bool {
        if now - lastAction < Self.debounce { return false }
        lastAction = now
        return true
    }

    private func finishPendingTransition() -> [PlayerCommand] {
        guard isTransitioning else { return [] }
        isTransitioning = false
        return [.finishTransitionNow]
    }

    private func stepCommand(_ ref: CueRef, _ b: Block) -> PlayerCommand {
        .play(cue: ref, itemIndex: liveItemIndex, transition: b.settings.transition, seconds: b.settings.transitionSeconds, resumeAt: nil)
    }

    private func start(_ ref: CueRef, resumeAt: Double? = nil) -> [PlayerCommand] {
        guard let b = show.block(ref) else { return [] }
        var cmds: [PlayerCommand] = []
        if let l = live, let lb = show.block(l), lb.settings.playMode == .loop, b.settings.playMode != .loop {
            cmds.append(.pauseLoop(cue: l))
        }
        live = ref
        liveItemIndex = 0
        activeTab = ref.tab
        if b.settings.playMode == .loop {
            lastLoop = (ref, resumeAt ?? 0)
        }
        let cues = show.cues(in: ref.tab)
        if let i = cues.firstIndex(of: ref) { next = i + 1 < cues.count ? cues[i + 1] : nil }
        let secs = b.settings.transition == .cut ? 0 : b.settings.transitionSeconds
        isTransitioning = secs > 0
        cmds.append(.play(cue: ref, itemIndex: 0, transition: b.settings.transition, seconds: secs, resumeAt: resumeAt))
        if let sec = show.section(of: ref), let lane = sec.music {
            if lane.stopOnEnter {
                if musicSection != nil { musicSection = nil; cmds.append(.stopMusic) }
            } else if lane.autoStart, musicSection != sec.id {
                musicSection = sec.id
                cmds.append(.startLaneMusic(section: sec.id))
            }
        }
        return cmds
    }
}
