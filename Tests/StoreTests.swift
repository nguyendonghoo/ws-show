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
    suite("remove_deletes_only_copied_files_inside_media") {
        let fm = FileManager.default
        let parent = tmpDir()
        let store = try ShowStore.create(named: "Gala", in: parent)
        func item(_ path: String, linked: Bool = false) -> MediaItem {
            MediaItem(id: UUID(), name: "x", kind: .video, path: path, linked: linked, bookmark: nil, duration: nil)
        }
        func file(_ url: URL) throws -> URL { try Data("x".utf8).write(to: url); return url }

        let copied = try file(store.mediaDir.appendingPathComponent("a.mp4"))
        store.removeCopiedFile(for: item("media/a.mp4"))
        check(!fm.fileExists(atPath: copied.path), "copied file is deleted")

        let outside = try file(parent.appendingPathComponent("outside.mp4"))
        store.removeCopiedFile(for: item("../outside.mp4"))
        store.removeCopiedFile(for: item("media/../../outside.mp4"))
        check(fm.fileExists(atPath: outside.path), "path escaping the show is kept")

        let showFile = try file(store.showURL)
        store.removeCopiedFile(for: item("show.json"))
        check(fm.fileExists(atPath: showFile.path), "file outside media/ is kept")

        let sub = store.mediaDir.appendingPathComponent("sub")
        try fm.createDirectory(at: sub, withIntermediateDirectories: true)
        store.removeCopiedFile(for: item("media/sub"))
        store.removeCopiedFile(for: item("media"))
        check(fm.fileExists(atPath: sub.path), "folders are kept")

        let linked = try file(store.mediaDir.appendingPathComponent("l.mp4"))
        store.removeCopiedFile(for: item("media/l.mp4", linked: true))
        check(fm.fileExists(atPath: linked.path), "linked file is kept")
    }
    suite("remove_ignores_media_folder_symlinked_elsewhere") {
        let fm = FileManager.default
        let elsewhere = tmpDir()
        let victim = elsewhere.appendingPathComponent("a.mp4")
        try Data("x".utf8).write(to: victim)
        let store = try ShowStore.create(named: "Gala", in: tmpDir())
        try fm.removeItem(at: store.mediaDir)
        try fm.createSymbolicLink(at: store.mediaDir, withDestinationURL: elsewhere)
        store.removeCopiedFile(for: MediaItem(id: UUID(), name: "x", kind: .video, path: "media/a.mp4", linked: false, bookmark: nil, duration: nil))
        check(fm.fileExists(atPath: victim.path), "file behind a symlinked media/ is kept")
    }
    suite("remove_ignores_dotdot_behind_a_symlink") {
        let fm = FileManager.default
        let elsewhere = tmpDir()
        let inner = elsewhere.appendingPathComponent("inner")
        try fm.createDirectory(at: inner, withIntermediateDirectories: true)
        let victim = elsewhere.appendingPathComponent("a.mp4")
        try Data("x".utf8).write(to: victim)
        let store = try ShowStore.create(named: "Gala", in: tmpDir())
        try fm.createSymbolicLink(at: store.mediaDir.appendingPathComponent("link"), withDestinationURL: inner)
        store.removeCopiedFile(for: MediaItem(id: UUID(), name: "x", kind: .video, path: "media/link/../a.mp4", linked: false, bookmark: nil, duration: nil))
        check(fm.fileExists(atPath: victim.path), "file reached through symlink + .. is kept")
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
