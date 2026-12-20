import Foundation

func scriptSpecTests() {
    func lib() -> Show {
        var s = Show(name: "T")
        for (n, k) in [("clip1", MediaKind.video), ("clip2", .video), ("clip5", .video), ("img1", .image), ("img2", .image), ("music1", .audio)] {
            s.media.append(MediaItem(id: UUID(), name: n, kind: k, path: "media/\(n).x", linked: false, bookmark: nil, duration: 5))
        }
        return s
    }
    func json(_ s: String) throws -> ScriptSpec { try JSONDecoder().decode(ScriptSpec.self, from: Data(s.utf8)) }

    suite("spec_builds_groups_audio_music") {
        let spec = try json("""
        {"tabs":[{"name":"Lễ chính","sections":[
          {"name":"Đón khách","cues":[{"media":["clip1","clip2"],"mode":"loop"}],
           "music":{"tracks":["music1.m4a"],"mode":"once","volume":0.4,"muted":false,"autoStart":true}},
          {"name":"Khai mạc","cues":[{"media":[{"name":"clip5","volume":0.6}],"mode":"once","endAction":"returnToLoop","music":"lower","emergency":true},
                                     {"media":["img1","img2"],"mode":"hold"}]}]}]}
        """)
        let s = try applyScript(spec, to: lib(), replace: true)
        check(s.tabs.count == 1 && s.tabs[0].sections.count == 2, "structure")
        let g = s.tabs[0].sections[0].blocks[0]
        check(g.isGroup && g.cells.count == 2 && g.settings.playMode == .loop, "loop group")
        let lane = s.tabs[0].sections[0].music!
        check(lane.mode == .once && lane.volume == 0.4 && lane.tracks.count == 1, "music lane")
        let c5 = s.tabs[0].sections[1].blocks[0]
        check(!c5.isGroup && c5.cells[0].volume == 0.6 && c5.settings.endAction == .returnToLoop && c5.settings.music == .lower, "cue settings")
        check(s.emergencyCue?.block == c5.id, "emergency cue")
        check(s.tabs[0].sections[1].blocks[1].settings.playMode == .hold, "hold images")
    }
    suite("spec_rejects_bad_input") {
        let base = lib()
        for (bad, why) in [
            (#"{"tabs":[{"name":"A","sections":[{"name":"S","cues":[{"media":["nope"]}]}]}]}"#, "unknown media"),
            (#"{"tabs":[{"name":"A","sections":[{"name":"S","cues":[{"media":["clip1","img1"]}]}]}]}"#, "mixed kinds"),
            (#"{"tabs":[{"name":"A","sections":[{"name":"S","cues":[{"media":["clip1"],"mode":"hold"}]}]}]}"#, "hold video"),
            (#"{"tabs":[{"name":"A","sections":[{"name":"S","cues":[{"media":["music1"]}]}]}]}"#, "audio as cue"),
            (#"{"tabs":[{"name":"A","sections":[{"name":"S","cues":[],"music":{"tracks":["clip1"]}}]}]}"#, "video as music"),
        ] {
            do { _ = try applyScript(try json(bad), to: base, replace: true); check(false, "should reject: \(why)") }
            catch let e as EditError { check(!e.message.isEmpty, why) }
        }
    }
    suite("spec_append_merges_tab_by_name") {
        let s1 = try applyScript(try json(#"{"tabs":[{"name":"A","sections":[{"name":"S1","cues":[{"media":["clip1"]}]}]}]}"#), to: lib(), replace: true)
        let s2 = try applyScript(try json(#"{"tabs":[{"name":"A","sections":[{"name":"S2","cues":[{"media":["clip2"]}]}]},{"name":"B","sections":[]}]}"#), to: s1, replace: false)
        check(s2.tabs.map(\.name) == ["A", "B"] && s2.tabs[0].sections.map(\.name) == ["S1", "S2"], "merged")
    }
    suite("spec_roundtrip") {
        let spec = try json(#"{"tabs":[{"name":"A","sections":[{"name":"S","cues":[{"media":[{"name":"clip1","muted":true}],"mode":"once","transition":"fadeThroughBlack","transitionSeconds":2}],"music":{"tracks":["music1"],"volume":0.5}}]}]}"#)
        let s = try applyScript(spec, to: lib(), replace: true)
        let back = scriptSpec(from: s)
        let s2 = try applyScript(back, to: s, replace: true)
        check(scriptSpec(from: s2) == back, "stable")
        check(back.tabs[0].sections[0].cues[0].media[0].muted == true, "muted kept")
        check(s2.tabs[0].id == s.tabs[0].id && s2.tabs[0].sections[0].id == s.tabs[0].sections[0].id
              && s2.tabs[0].sections[0].blocks[0].id == s.tabs[0].sections[0].blocks[0].id,
              "replace keeps ids of unchanged tabs/sections/cues (live cue survives an agent rewrite)")
    }
    suite("spec_replace_reorder_keeps_cue_ids") {
        let spec = try json(#"{"tabs":[{"name":"A","sections":[{"name":"S","cues":[{"media":["clip1"]},{"media":["clip2"]}]}]}]}"#)
        let s = try applyScript(spec, to: lib(), replace: true)
        let swapped = try json(#"{"tabs":[{"name":"A","sections":[{"name":"S","cues":[{"media":["clip2"]},{"media":["clip1"]},{"media":["clip1"]}]}]}]}"#)
        let s2 = try applyScript(swapped, to: s, replace: true)
        let old = s.tabs[0].sections[0].blocks, new = s2.tabs[0].sections[0].blocks
        check(new[0].id == old[1].id && new[1].id == old[0].id, "cues matched by their media, not position")
        check(Set(new.map(\.id)).count == 3, "a duplicate cue gets a fresh id")
    }
}

func externalEditTransportTests() {
    suite("transport_next_survives_tab_replaced_on_disk") {
        let f = makeFixture()
        var empty = f.show; empty.tabs.insert(ScriptTab(id: UUID(), name: "Empty", sections: []), at: 0)
        let t = Transport(show: empty)
        check(t.next == nil, "empty first tab has no next")
        var edited = empty; edited.tabs.removeFirst()          // agent removed the empty tab
        t.update(show: edited)
        check(t.next == edited.cues(in: edited.tabs[0].id).first, "next falls back to first cue of the new first tab")
    }
}
