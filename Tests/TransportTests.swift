import Foundation

/// T: S1[G(v1,v2) loop] (lane L1), S2[c5 once→next, c6 once→returnToLoop] (lane L2), S3[H(p1,p2,p3) hold], S4[c7 once] (lane stopOnEnter)
struct Fixture {
    var show: Show
    let tab: UUID
    let G, c5, c6, H, c7: CueRef
    let S1, S2, S3, S4: UUID
}

func makeFixture() -> Fixture {
    func media(_ k: MediaKind) -> MediaItem { MediaItem(id: UUID(), name: "m", kind: k, path: "media/m", linked: false, bookmark: nil, duration: 6) }
    let v1 = media(.video), v2 = media(.video), v5 = media(.video), v6 = media(.video), v7 = media(.video)
    let p1 = media(.image), p2 = media(.image), p3 = media(.image)
    var show = Show(name: "T", media: [v1, v2, v5, v6, v7, p1, p2, p3])
    func blk(_ items: [MediaItem], _ s: CueSettings, group: Bool) -> Block {
        Block(id: UUID(), cells: items.map { show.newCell(media: $0.id) }, isGroup: group, settings: s)
    }
    let g = blk([v1, v2], CueSettings(playMode: .loop), group: true)
    let b5 = blk([v5], CueSettings(playMode: .once, endAction: .next), group: false)
    let b6 = blk([v6], CueSettings(playMode: .once, endAction: .returnToLoop), group: false)
    let h = blk([p1, p2, p3], CueSettings(playMode: .hold, transitionSeconds: 0.5), group: true)
    let b7 = blk([v7], CueSettings(playMode: .once), group: false)
    let s1 = Section(id: UUID(), name: "P1", collapsed: false, blocks: [g], music: MusicLane(tracks: [UUID()]))
    let s2 = Section(id: UUID(), name: "P2", collapsed: false, blocks: [b5, b6], music: MusicLane(tracks: [UUID()]))
    let s3 = Section(id: UUID(), name: "P3", collapsed: false, blocks: [h], music: nil)
    let s4 = Section(id: UUID(), name: "P4", collapsed: false, blocks: [b7], music: MusicLane(tracks: [], stopOnEnter: true))
    let tab = ScriptTab(id: UUID(), name: "Main", sections: [s1, s2, s3, s4])
    let other = ScriptTab(id: UUID(), name: "Other", sections: [])
    show.tabs = [tab, other]
    let r = { (b: Block) in CueRef(tab: tab.id, block: b.id) }
    return Fixture(show: show, tab: tab.id, G: r(g), c5: r(b5), c6: r(b6), H: r(h), c7: r(b7), S1: s1.id, S2: s2.id, S3: s3.id, S4: s4.id)
}

func plays(_ cmds: [PlayerCommand]) -> [(CueRef, Int, Double?)] {
    cmds.compactMap { if case let .play(c, i, _, _, r) = $0 { return (c, i, r) }; return nil }
}

func transportTests() {
    suite("backup_overlay_keeps_next") {
        let f = makeFixture(); let t = Transport(show: f.show)
        _ = t.fire(f.c5, now: 0); t.transitionFinished()
        let nextBefore = t.next
        let on = plays(t.fireOverlay(f.c7, now: 1))
        check(on.count == 1 && t.live == f.c7, "backup goes on air")
        check(t.next == nextBefore, "NEXT unchanged while backup is on")
        let back = plays(t.returnFromOverlay(to: f.c5, itemIndex: 0, position: 3.5, now: 2))
        check(back.count == 1 && back[0].0 == f.c5 && back[0].2 == 3.5, "returns to the cue where it was")
        check(t.next == nextBefore, "NEXT still the same after returning")
    }
    suite("fire_cell") {
        let f = makeFixture(); let t = Transport(show: f.show)
        let p = plays(t.fireCell(f.G, cell: 1, now: 0))
        check(p.count == 1 && p[0].0 == f.G && abs((p[0].2 ?? 0) - 6.05) < 0.001, "video group starts at cell 2 (offset = cell 1 duration)")
        let again = plays(t.fireCell(f.G, cell: 0, now: 5))
        check(again.count == 1 && (again[0].2 ?? -1) == 0, "clicking a cell of the live group jumps inside it")
        let h = plays(t.fireCell(f.H, cell: 2, now: 10))
        check(h.count == 1 && h[0].1 == 2 && t.liveItemIndex == 2, "image hold group opens on the clicked image")
        _ = t.go(now: 15)
        check(t.live == f.c7, "GO after the last image moves on")
        let h2 = plays(t.fireCell(f.H, cell: 0, now: 20)); _ = plays(t.fireCell(f.H, cell: 1, now: 25))
        check(h2.count == 1 && t.liveItemIndex == 1, "clicking another image of the live hold group steps to it")
    }
    suite("go_sequence") {
        let f = makeFixture(); let t = Transport(show: f.show)
        check(t.next == f.G, "initial next is first cue")
        check(plays(t.go(now: 0)).first?.0 == f.G, "go 1 plays G"); t.transitionFinished()
        check(plays(t.go(now: 1)).first?.0 == f.c5, "go 2 plays c5"); t.transitionFinished()
        let p = plays(t.go(now: 2))
        check(p.first?.0 == f.c6 && p.first?.1 == 0, "go 3 plays c6 item 0")
        check(t.next == f.H, "next moves to H")
    }
    suite("debounce") {
        let f = makeFixture(); let t = Transport(show: f.show)
        _ = t.go(now: 0); t.transitionFinished()
        check(t.go(now: 0.2).isEmpty, "second press within 400ms ignored")
        check(plays(t.go(now: 0.5)).first?.0 == f.c5, "later press advances")
    }
    suite("go_during_transition") {
        let f = makeFixture(); let t = Transport(show: f.show)
        _ = t.go(now: 0)
        check(t.isTransitioning, "transitioning after go")
        let c = t.go(now: 1)
        check(c.first == .finishTransitionNow, "finish transition first")
        check(plays(c).first?.0 == f.c5, "then play next")
    }
    suite("fire_live_noop") {
        let f = makeFixture(); let t = Transport(show: f.show)
        _ = t.fire(f.c5, now: 0)
        check(t.fire(f.c5, now: 5).isEmpty, "firing live cue does nothing")
    }
    suite("fire_sets_next") {
        let f = makeFixture(); let t = Transport(show: f.show)
        _ = t.fire(f.c6, now: 0)
        check(t.next == f.H, "next = cue after fired")
    }
    suite("auto_advance_consumes_next") {
        let f = makeFixture(); let t = Transport(show: f.show)
        _ = t.fire(f.c5, now: 0); t.transitionFinished()
        check(plays(t.itemEnded(position: 6, now: 10)).first?.0 == f.c6, "auto advance to c6")
        check(t.next == f.H, "pointer consumed")
        check(t.go(now: 10.1).isEmpty, "GO right after auto-advance is debounced")
        check(t.live == f.c6, "still on c6")
    }
    suite("next_follows_pointer") {
        let f = makeFixture(); let t = Transport(show: f.show)
        _ = t.fire(f.c5, now: 0)
        t.moveNext(by: 1)
        check(t.next == f.H, "moved pointer to H")
        check(plays(t.itemEnded(position: 6, now: 10)).first?.0 == f.H, "auto advance follows pointer")
    }
    suite("return_to_loop_resumes") {
        let f = makeFixture(); let t = Transport(show: f.show)
        _ = t.fire(f.G, now: 0); t.transitionFinished()
        t.loopPosition(3.2)
        let c = t.go(now: 1)
        check(c.firstIndex(of: .pauseLoop(cue: f.G)) != nil, "pauses loop")
        if let pi = c.firstIndex(of: .pauseLoop(cue: f.G)), let pl = c.firstIndex(where: { if case .play = $0 { return true }; return false }) {
            check(pi < pl, "pause before play")
        }
        _ = t.fire(f.c6, now: 2); t.transitionFinished()
        let p = plays(t.itemEnded(position: 6, now: 10))
        check(p.first?.0 == f.G && p.first?.1 == 0 && p.first?.2 == 3.2, "resumes G at 3.2")
    }
    suite("return_to_loop_none_goes_black") {
        let f = makeFixture(); let t = Transport(show: f.show)
        _ = t.fire(f.c6, now: 0)
        check(t.itemEnded(position: 6, now: 10) == [.setBlackout(true)], "no loop → blackout")
        check(t.blackout, "blackout state on")
    }
    suite("hold_steps") {
        let f = makeFixture(); let t = Transport(show: f.show)
        _ = t.fire(f.H, now: 0)
        check(t.liveItemIndex == 0, "starts at 0")
        _ = t.go(now: 1); check(t.liveItemIndex == 1, "go → 1")
        _ = t.back(now: 2); check(t.liveItemIndex == 0, "back → 0")
        _ = t.go(now: 3); _ = t.go(now: 4); check(t.liveItemIndex == 2, "→ 2")
        check(plays(t.go(now: 5)).first?.0 == f.c7, "past last image → next cue")
        check(t.back(now: 6).isEmpty, "back on non-hold cue is no-op")
    }
    suite("hold_transition_default") {
        let f = makeFixture(); let t = Transport(show: f.show)
        _ = t.fire(f.H, now: 0)
        let c = t.go(now: 1)
        check(c.contains(.play(cue: f.H, itemIndex: 1, transition: .crossfade, seconds: 0.5, resumeAt: nil)), "image step crossfade 0.5")
    }
    suite("blackout_logo_overlay") {
        let f = makeFixture(); let t = Transport(show: f.show)
        check(t.toggleBlackout() == [.setBlackout(true)], "blackout on")
        check(plays(t.go(now: 0)).count == 1 && t.blackout, "go plays, blackout stays")
        var sh = f.show
        sh.tabs[0].sections[1].blocks[0].settings.endAction = .logo
        t.update(show: sh)
        _ = t.fire(f.c5, now: 1)
        check(t.itemEnded(position: 6, now: 9) == [.setLogo(true)], "endAction logo")
        check(t.logo, "logo state on")
    }
    suite("jump_section") {
        let f = makeFixture(); let t = Transport(show: f.show)
        check(plays(t.jumpToSection(1, now: 0)).first?.0 == f.c5, "section index 1 → c5")
        check(t.jumpToSection(9, now: 5).isEmpty, "out of range no-op")
    }
    suite("select_tab_keeps_live") {
        let f = makeFixture(); let t = Transport(show: f.show)
        _ = t.fire(f.G, now: 0)
        t.selectTab(f.show.tabs[1].id)
        check(t.live == f.G && t.activeTab == f.show.tabs[1].id, "live unchanged")
    }
    suite("lane_starts_on_enter") {
        let f = makeFixture(); let t = Transport(show: f.show)
        check(t.fire(f.c5, now: 0).contains(.startLaneMusic(section: f.S2)), "entering S2 starts its lane")
        check(!t.fire(f.c6, now: 1).contains { if case .startLaneMusic = $0 { return true }; return false }, "same section no restart")
    }
    suite("no_lane_keeps_music") {
        let f = makeFixture(); let t = Transport(show: f.show)
        _ = t.fire(f.c5, now: 0)
        let c = t.fire(f.H, now: 1)
        check(!c.contains(.stopMusic) && !c.contains { if case .startLaneMusic = $0 { return true }; return false }, "no music command")
        check(t.musicSection == f.S2, "music continues")
    }
    suite("lane_stop_on_enter") {
        let f = makeFixture(); let t = Transport(show: f.show)
        _ = t.fire(f.c5, now: 0)
        check(t.fire(f.c7, now: 1).contains(.stopMusic), "stopOnEnter stops music")
        check(t.musicSection == nil, "no music section")
    }
    suite("update_drops_deleted") {
        let f = makeFixture(); let t = Transport(show: f.show)
        _ = t.fire(f.c6, now: 0)
        check(t.next == f.H, "precondition")
        var sh = f.show; sh.tabs[0].sections[2].blocks = []
        t.update(show: sh)
        check(t.next == nil, "deleted next dropped")
    }
}
