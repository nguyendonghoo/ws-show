import Foundation

func editingTests() {
    // Section: [a][b][c img][d] each single block
    func setup() -> (Section, [Cell], [UUID: MediaKind]) {
        var kinds: [UUID: MediaKind] = [:]
        var cells: [Cell] = []
        for k in [MediaKind.video, .video, .image, .video] {
            let m = UUID(); kinds[m] = k
            cells.append(Cell(id: UUID(), media: m, muted: false, volume: 1))
        }
        let blocks = cells.map { Block(id: UUID(), cells: [$0], isGroup: false, settings: Block.defaultSettings(for: [kinds[$0.media]!])) }
        return (Section(id: UUID(), name: "S", collapsed: false, blocks: blocks, music: nil), cells, kinds)
    }
    suite("group_contiguous_ok") {
        let (s, c, k) = setup()
        let r = try group(cellIDs: [c[1].id, c[0].id], in: s, kindOf: { k[$0] })
        check(r.blocks.count == 3, "a+b merged")
        check(r.blocks[0].isGroup && r.blocks[0].cells.map(\.id) == [c[0].id, c[1].id], "order kept")
        check(r.blocks[0].settings.playMode == .loop, "group loops by default")
    }
    suite("group_mixed_kind_throws") {
        let (s, c, k) = setup()
        do { _ = try group(cellIDs: [c[1].id, c[2].id], in: s, kindOf: { k[$0] }); check(false, "should throw") }
        catch { check((error as? EditError)?.message == "Chỉ gom các ô liền nhau, cùng loại (toàn video hoặc toàn hình)", "message") }
    }
    suite("group_noncontiguous_throws") {
        let (s, c, k) = setup()
        do { _ = try group(cellIDs: [c[0].id, c[3].id], in: s, kindOf: { k[$0] }); check(false, "should throw") } catch { check(true, "threw") }
    }
    suite("ungroup_splits") {
        let (s, c, k) = setup()
        let g = try group(cellIDs: [c[0].id, c[1].id], in: s, kindOf: { k[$0] })
        let u = ungroup(blockID: g.blocks[0].id, in: g, kindOf: { k[$0] })
        check(u.blocks.count == 4 && u.blocks.allSatisfy { !$0.isGroup }, "split back to singles")
        check(u.blocks[0].settings.playMode == .once, "single video once")
    }
    suite("move_cell") {
        var show = makeFixture().show
        let from = show.tabs[0].sections[0]                      // G(v1,v2)
        let cell = from.blocks[0].cells[1]
        show = moveCell(cell.id, toSection: show.tabs[0].sections[2].id, index: 0, in: show)
        check(show.tabs[0].sections[0].blocks[0].cells.count == 1, "removed from group")
        check(!show.tabs[0].sections[0].blocks[0].isGroup, "group of one becomes single")
        check(show.tabs[0].sections[2].blocks[0].cells[0].id == cell.id, "inserted at index 0 of target")
    }
}

func removeMediaTests() {
    suite("remove_media") {
        var show = makeFixture().show
        let v1 = show.tabs[0].sections[0].blocks[0].cells[0].media      // in group G(v1,v2)
        let track = UUID()
        show.media.append(MediaItem(id: track, name: "song", kind: .audio, path: "media/s.m4a", linked: false, bookmark: nil, duration: 3))
        show.tabs[0].sections[1].music = MusicLane(tracks: [track])
        check(usageCount(of: v1, in: show) == 1, "v1 used once")
        let r = removeMedia(v1, from: show)
        check(r.item(v1) == nil, "media gone")
        check(r.tabs[0].sections[0].blocks[0].cells.count == 1 && !r.tabs[0].sections[0].blocks[0].isGroup, "group shrinks to single")
        let r2 = removeMedia(track, from: r)
        check(r2.tabs[0].sections[1].music?.tracks.isEmpty == true, "removed from lane")
        let v5 = show.tabs[0].sections[1].blocks[0].cells[0].media
        check(removeMedia(v5, from: show).tabs[0].sections[1].blocks.count == 1, "empty block removed")
    }
}
