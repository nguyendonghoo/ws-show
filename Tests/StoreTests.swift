import Foundation

func sampleShow() -> Show {
    let v1 = MediaItem(id: UUID(), name: "clip1", kind: .video, path: "media/clip1.mp4", linked: false, bookmark: nil, duration: 6)
    var s = Show(name: "Test", media: [v1], tabs: [])
    let cell = s.newCell(media: v1.id)
    let block = Block(id: UUID(), cells: [cell], isGroup: false, settings: Block.defaultSettings(for: [.video]))
    s.tabs = [ScriptTab(id: UUID(), name: "Lễ chính", sections: [Section(id: UUID(), name: "Phần 1", collapsed: false, blocks: [block], music: nil)])]
    return s
}

func storeTests() {
    suite("roundtrip") {
        let store = try ShowStore.create(named: "Gala", in: tmpDir())
        let s = sampleShow()
        try store.save(s)
        let loaded = try store.load()
        check(loaded == s, "loaded equals saved")
        let json = try String(contentsOf: store.folder.appendingPathComponent("show.json"), encoding: .utf8)
        check(json.contains("\"formatVersion\" : 1"), "formatVersion 1")
        check(json.contains("\"media/clip1.mp4\""), "relative media path")
    }
    suite("backup_kept") {
        let store = try ShowStore.create(named: "Gala", in: tmpDir())
        var s = sampleShow(); try store.save(s)
        let first = s
        s.name = "Changed"; try store.save(s)
        let data = try Data(contentsOf: store.folder.appendingPathComponent("show.backup.json"))
        let backup = try JSONDecoder().decode(Show.self, from: data)
        check(backup == first, "backup holds previous version")
    }
    suite("load_falls_back_to_backup") {
        let store = try ShowStore.create(named: "Gala", in: tmpDir())
        var s = sampleShow(); try store.save(s)
        let first = s
        s.name = "Second"; try store.save(s)
        try Data("{\"formatVer".utf8).write(to: store.folder.appendingPathComponent("show.json"))
        let loaded = try store.load()
        check(loaded == first, "falls back to backup on corrupt show.json")
    }
    suite("create_makes_dirs") {
        let store = try ShowStore.create(named: "Gala", in: tmpDir())
        var isDir: ObjCBool = false
        check(FileManager.default.fileExists(atPath: store.mediaDir.path, isDirectory: &isDir) && isDir.boolValue, "media dir")
        check(FileManager.default.fileExists(atPath: store.thumbsDir.path), "thumbs dir")
        check(store.folder.lastPathComponent == "Gala.wsshow", "folder name")
    }
    suite("default_settings") {
        check(Block.defaultSettings(for: [.video, .video]).playMode == .loop, "2 videos loop")
        check(Block.defaultSettings(for: [.video]).playMode == .once, "1 video once")
        check(Block.defaultSettings(for: [.image]).playMode == .loop, "1 image loop")
    }
    suite("live_state_roundtrip") {
        let store = try ShowStore.create(named: "Gala", in: tmpDir())
        let ls = LiveState(cue: CueRef(tab: UUID(), block: UUID()), itemIndex: 1, position: 12.5, musicSection: UUID(), musicIndex: 0, musicPosition: 3)
        try store.saveLive(ls)
        check(store.loadLive() == ls, "live state roundtrip")
        try store.saveLive(nil)
        check(store.loadLive() == nil, "cleared")
    }
    suite("cell_defaults") {
        var s = sampleShow(); s.defaultCellMuted = true; s.defaultCellVolume = 0.5
        let c = s.newCell(media: s.media[0].id)
        check(c.muted && c.volume == 0.5, "cell takes show defaults")
    }
    suite("section_music_roundtrip") {
        let store = try ShowStore.create(named: "Gala", in: tmpDir())
        var s = sampleShow()
        s.tabs[0].sections[0].music = MusicLane(tracks: [UUID(), UUID()], mode: .once, volume: 0.7)
        try store.save(s)
        let l = try store.load().tabs[0].sections[0].music
        check(l?.tracks.count == 2 && l?.mode == .once && l?.volume == 0.7, "lane survives")
    }
}
