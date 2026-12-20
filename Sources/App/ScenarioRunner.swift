import AppKit
import Foundation

/// Dev-only: drives the real app through operator scenarios and checks invariants.
/// Steps run from the main run loop (like real clicks), not from a Swift Task.
/// Run: WSSHOW_SCENARIO=1 WSSHOW_WINDOWED_OUTPUT=1 "build/WS Show.app/Contents/MacOS/WS Show"  → build/scenario.log
@MainActor
final class ScenarioRunner {
    enum Step {
        case act(() -> Void)
        case wait(Double)
        case check(String, live: CueRef?, cell: Int?, playing: Bool)
    }
    let model: AppModel
    var pb: Playback { model.playback! }
    var log: [String] = []
    var failures = 0
    var steps: [Step] = []
    let out: URL

    init(model: AppModel) {
        self.model = model
        out = Bundle.main.bundleURL.deletingLastPathComponent().appendingPathComponent("scenario.log")
    }

    func say(_ s: String) { log.append(s); Trace.log("SCENARIO " + s); try? log.joined(separator: "\n").write(to: out, atomically: true, encoding: .utf8) }

    func cue(_ tab: Int, _ section: String, _ block: Int = 0) -> CueRef {
        let t = model.show.tabs[tab]
        let s = t.sections.first { $0.name == section }!
        return CueRef(tab: t.id, block: s.blocks[block].id)
    }
    func name(_ r: CueRef?) -> String { pb.title(r) }

    // DSL
    func a(_ f: @escaping () -> Void) { steps.append(.act(f)) }
    func w(_ s: Double) { steps.append(.wait(s)) }
    func c(_ label: String, live: CueRef? = nil, cell: Int? = nil, playing: Bool = true) { steps.append(.check(label, live: live, cell: cell, playing: playing)) }
    func click(_ r: CueRef) { a { [unowned self] in self.say("  click \(self.name(r))"); self.pb.fire(r) } }
    func go() { a { [unowned self] in self.say("  GO"); self.pb.go() } }

    func start() {
        let G = cue(0, "Welcome"), c5 = cue(0, "Opening", 0), c3 = cue(0, "Opening", 1), H = cue(0, "Quiz")
        let img = CueRef(tab: model.show.tabs[1].id, block: model.show.tabs[1].sections[0].blocks[0].id)
        a { [unowned self] in self.say("scenario run \(Date())")
            if self.pb.transport.blackout { self.pb.toggleBlackout() }
            if self.pb.transport.logo { self.pb.toggleLogo() } }
        w(1)
        click(G); c("01 click loop G from idle", live: G)
        w(1); click(c5); c("02 click c5 mid-loop", live: c5)
        click(c3); c("03 click c3 right after c5 settled", live: c3)
        click(G); w(0.5); click(c5); c("04 click G then c5 after 0.5s (G still fading in)", live: c5)
        w(2.6); click(c3); c("05 click c3 near end of c5", live: c3)
        click(c5); w(5.6); click(G); c("06 click G at the very end of c5 (auto-advance race)", live: G)
        click(c5); w(7); c("07 c5 ends → auto next c3", live: c3)
        w(4); c("08 c3 ends → return to loop G", live: G)
        click(H); c("09 click hold group H", live: H, cell: 0, playing: false)
        go(); c("10 GO in hold → page 2", live: H, cell: 1, playing: false)
        a { [unowned self] in self.say("  Back"); self.pb.back() }; c("11 Back in hold → page 1", live: H, cell: 0, playing: false)
        click(G); c("12 back to G", live: G)
        click(img); c("13 click other tab image", live: img, playing: false)
        click(c5); w(0.5); click(img); w(0.5); click(c3); c("14 c5→img→c3 every 0.5s", live: c3)
        for r in [c5, c3, G, H, c5, G] { click(r); w(0.15) }
        c("15 rapid clicks every 0.15s (most debounced) — screen must match live")
        for _ in 0..<5 { go(); w(0.1) }
        c("16 GO spam x5")
        click(c5); w(0.45); click(c3); w(0.45); click(G); w(0.45); click(c5); w(0.45); click(G)
        c("17 click every 0.45s (each accepted, mid-fade/mid-load)", live: G)
        a { [unowned self] in self.pb.toggleBlackout() }; click(c5); c("18 blackout on + click c5", live: c5)
        a { [unowned self] in if !self.pb.transport.blackout { self.failures += 1; self.say("FAIL  18b blackout turned off by a click") }; self.pb.toggleBlackout() }
        click(G); w(0.5); a { [unowned self] in self.pb.toggleMuteAll() }; c("19 mute all during fade", live: G)
        a { [unowned self] in if self.pb.engine.debugAudiblePlayers != 0 { self.failures += 1; self.say("FAIL  19b audio still audible after Mute all") }; self.pb.toggleMuteAll() }
        // more start / middle / end cases
        click(c3); c("20 click c3 (not preloaded) from loop", live: c3)
        w(2.3); click(c5); c("21 click c5 exactly as c3 returns to the loop", live: c5)
        click(c5); c("22 click the cue that is already live (no-op)", live: c5)
        a { [unowned self] in self.say("  section 3"); self.pb.jumpToSection(2) }; c("23 Play section 3 (Quiz)", live: H, cell: 0, playing: false)
        a { [unowned self] in self.say("  section 1"); self.pb.jumpToSection(0) }; c("24 Play section 1", live: G)
        click(c3); w(1.2); go(); c("25 GO while c3 plays → next (Quiz)", live: H, playing: false)
        click(c5); w(0.42); go(); w(0.42); go(); c("26 click c5, then GO, GO each 0.42s")
        a { [unowned self] in self.say("  Backup bg (none set → logo)"); self.pb.emergencyBackground() }
        a { [unowned self] in if !self.pb.transport.logo || !self.pb.emergencyOn { self.failures += 1; self.say("FAIL  27a no backup set: logo should come on") } }
        a { [unowned self] in self.pb.emergencyBackground() }
        a { [unowned self] in if self.pb.transport.logo { self.failures += 1; self.say("FAIL  27b second press should turn logo off") } }
        a { [unowned self] in self.model.commit { $0.emergencyCue = img } }
        click(c3); w(1.2); a { [unowned self] in self.say("  Backup bg"); self.pb.emergencyBackground() }; c("27 Backup bg on", live: img, playing: false)
        a { [unowned self] in self.say("  Backup bg again"); self.pb.emergencyBackground() }; c("28 Backup bg pressed again → back to c3", live: c3)
        // cell audio edited while a group is on air must apply at once
        click(G); c("29 G on air", live: G)
        a { [unowned self] in
            self.model.commit { s in
                for t in s.tabs.indices { for si in s.tabs[t].sections.indices { for b in s.tabs[t].sections[si].blocks.indices where s.tabs[t].sections[si].blocks[b].id == G.block {
                    s.tabs[t].sections[si].blocks[b].cells[0].muted = true } } }
            }
        }
        w(0.5)
        a { [unowned self] in
            let v = self.pb.engine.debugFirstSegmentVolume
            if v != 0 { self.failures += 1; self.say("FAIL  30 muting a cell of the live group did not reach the audio mix (volume \(v.map { "\($0)" } ?? "nil"))") } else { self.say("PASS  30 mute cell in live group") }
        }
        // audio path switching while a clip plays
        click(c5)
        w(1.5)
        a { [unowned self] in
            let outs = self.pb.devices.outputs
            self.say("  outputs: " + outs.map { "\($0.name)\($0.isDisplayAudio ? "(display)" : "")" }.joined(separator: ", "))
            guard outs.count >= 2 else { self.say("SKIP  31 needs two audio outputs"); return }
            let before = self.pb.videoDeviceUID
            for d in outs + outs.reversed() {
                self.pb.videoDeviceUID = d.uid
                RunLoop.main.run(until: Date().addingTimeInterval(1.2))
                let pl = self.pb.engine.current?.player
                let ok = pl?.audioOutputDeviceUniqueID == d.uid
                let run = outs.map { "\($0.name)=\(AudioDevices.isRunning($0.uid) ? 1 : 0)" }.joined(separator: " ")
                if !ok || !AudioDevices.isRunning(d.uid) { self.failures += 1 }
                self.say("\(ok && AudioDevices.isRunning(d.uid) ? "PASS" : "FAIL")  31 video → \(d.name): player=\(pl?.audioOutputDeviceUniqueID ?? "nil") rate=\(pl?.rate ?? -1) vol=\(pl?.volume ?? -1) running: \(run)")
            }
            self.pb.videoDeviceUID = before
        }
        // click a single clip inside a loop group / an image inside a hold group
        a { [unowned self] in self.model.mode = .live; self.say("  click cell 2 of G"); self.pb.fireCell(G, cell: 1) }
        w(1.5); c("33 click 2nd clip of loop group G from another cue", live: G, cell: 1)
        a { [unowned self] in self.say("  click cell 1 of live G"); self.pb.fireCell(G, cell: 0) }
        w(1.5); c("34 click 1st clip of the live group (jump inside)", live: G, cell: 0)
        a { [unowned self] in self.say("  click image 3 of H"); self.pb.fireCell(H, cell: 2) }
        w(1); c("35 click 3rd image of hold group", live: H, cell: 2, playing: false)
        // section editing (crashed live: exclusivity violation inside commit)
        a { [unowned self] in
            let m = self.model, tab = m.show.tabs[0], s0 = tab.sections[0].id, s1 = tab.sections[1].id
            m.toggleCollapse(s0); m.toggleCollapse(s0)
            m.renameSection(s1, tab.sections[1].name)
            m.moveSection(s1, by: -1); m.moveSection(s1, by: 1)
            m.setLane(s1, m.show.tabs[0].sections.first { $0.id == s1 }?.music)
            self.say(m.show.tabs[0].sections.map(\.id) == tab.sections.map(\.id) ? "PASS  36 section edit actions (collapse, rename, move, lane)" : "FAIL  36 section order changed")
        }
        // script rewritten on disk (MCP replace → new block ids) while a block is selected in the inspector
        a { [unowned self] in self.model.mode = .edit; self.model.selectedBlock = G }
        w(0.8)
        a { [unowned self] in
            guard let store = self.model.store, let fresh = try? applyScript(scriptSpec(from: self.model.show), to: self.model.show, replace: true) else { return }
            try? store.save(fresh)
            self.model.reloadIfChangedOnDisk()
        }
        w(1.5)
        a { [unowned self] in let ok = self.model.selectedBlock.map { self.model.show.block($0) != nil } ?? true
            if !ok { self.failures += 1 }
            self.say(ok ? "PASS  32 external rewrite with inspector open (no crash, selected cue kept or cleared)" : "FAIL  32 selection points at a removed block") }
        a { [unowned self] in self.say("DONE failures=\(self.failures)") }
        next()
    }

    private func next() {
        guard !steps.isEmpty else { return }
        let s = steps.removeFirst()
        switch s {
        case .act(let f): f(); DispatchQueue.main.async { self.next() }
        case .wait(let d): DispatchQueue.main.asyncAfter(deadline: .now() + d) { self.next() }
        case let .check(label, live, cell, playing):
            DispatchQueue.main.asyncAfter(deadline: .now() + 1.6) {
                let t1 = self.pb.engine.current?.player?.currentTime().seconds ?? 0
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) {
                    self.evaluate(label, live: live, cell: cell, playing: playing, t1: t1)
                    self.next()
                }
            }
        }
    }

    private func evaluate(_ label: String, live: CueRef?, cell: Int?, playing: Bool, t1: Double) {
        var errs: [String] = []
        let e = pb.engine, t = pb.transport
        if let x = live, t.live != x { errs.append("live=\(name(t.live)) expected \(name(x))") }
        if e.current?.cue != t.live { errs.append("screen shows \(name(e.current?.cue)) but transport live=\(name(t.live))") }
        if t.isTransitioning { errs.append("transport stuck transitioning") }
        if e.debugFading || e.debugWaiting { errs.append("engine stuck fading=\(e.debugFading) waiting=\(e.debugWaiting)") }
        if e.debugLayersOnScreen != 1 { errs.append("layers on screen=\(e.debugLayersOnScreen)") }
        if let cur = e.current {
            if cur.out.opacity < 0.99 { errs.append("current opacity \(cur.out.opacity)") }
            if let p = cur.player, playing {
                let t2 = p.currentTime().seconds
                if p.rate == 0 || abs(t2 - t1) < 0.1 { errs.append("FROZEN rate=\(p.rate) tcs=\(p.timeControlStatus.rawValue) t \(String(format: "%.2f", t1))→\(String(format: "%.2f", t2))") }
            }
        } else if t.live != nil { errs.append("no current slot") }
        if playing, !e.debugPreviewHasFrame { errs.append("console preview has no picture") }
        if e.debugPlayingPlayers > 1 { errs.append("\(e.debugPlayingPlayers) players running") }
        if e.debugAudiblePlayers > 1 { errs.append("\(e.debugAudiblePlayers) players audible") }
        if let c = cell, let l = t.live {
            let idx = pb.cellProgress(l)?.index
            if idx != c { errs.append("cell on screen=\(idx.map(String.init) ?? "nil") expected \(c)") }
        }
        if errs.isEmpty { say("PASS  \(label)") } else { failures += 1; say("FAIL  \(label): " + errs.joined(separator: "; ")) }
    }
}
