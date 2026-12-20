import Foundation

struct EditError: Error { let message: String }

private let groupRuleMessage = "Chỉ gom các ô liền nhau, cùng loại (toàn video hoặc toàn hình)"

/// Merge the selected cells (contiguous, same kind, whole blocks) into one group block.
func group(cellIDs: [UUID], in section: Section, kindOf: (UUID) -> MediaKind?) throws -> Section {
    let ids = Set(cellIDs)
    let touched = section.blocks.indices.filter { section.blocks[$0].cells.contains { ids.contains($0.id) } }
    guard touched.count >= 1, ids.count >= 2,
          touched.last! - touched.first! + 1 == touched.count,                                   // contiguous blocks
          touched.allSatisfy({ section.blocks[$0].cells.allSatisfy { ids.contains($0.id) } })    // whole blocks
    else { throw EditError(message: groupRuleMessage) }
    let cells = touched.flatMap { section.blocks[$0].cells }
    let kinds = Set(cells.compactMap { kindOf($0.media) })
    guard kinds.count == 1, kinds.first != .audio else { throw EditError(message: groupRuleMessage) }
    var s = section
    let block = Block(id: UUID(), cells: cells, isGroup: true, settings: Block.defaultSettings(for: cells.compactMap { kindOf($0.media) }))
    s.blocks.replaceSubrange(touched.first!...touched.last!, with: [block])
    return s
}

/// Split a group back into single-cell blocks.
func ungroup(blockID: UUID, in section: Section, kindOf: (UUID) -> MediaKind?) -> Section {
    guard let i = section.blocks.firstIndex(where: { $0.id == blockID }) else { return section }
    var s = section
    let singles = section.blocks[i].cells.map { c in
        Block(id: UUID(), cells: [c], isGroup: false, settings: Block.defaultSettings(for: [kindOf(c.media) ?? .video]))
    }
    s.blocks.replaceSubrange(i...i, with: singles)
    return s
}

/// Move a cell out of its block into a new single block at `index` of the target section.
func moveCell(_ cellID: UUID, toSection target: UUID, index: Int, in show: Show) -> Show {
    var s = show
    var moved: Cell?
    for t in s.tabs.indices {
        for si in s.tabs[t].sections.indices {
            for bi in s.tabs[t].sections[si].blocks.indices {
                if let ci = s.tabs[t].sections[si].blocks[bi].cells.firstIndex(where: { $0.id == cellID }) {
                    moved = s.tabs[t].sections[si].blocks[bi].cells.remove(at: ci)
                    if s.tabs[t].sections[si].blocks[bi].cells.count == 1 { s.tabs[t].sections[si].blocks[bi].isGroup = false }
                    s.tabs[t].sections[si].blocks.removeAll { $0.cells.isEmpty }
                    break
                }
            }
        }
    }
    guard let cell = moved else { return show }
    for t in s.tabs.indices {
        if let si = s.tabs[t].sections.firstIndex(where: { $0.id == target }) {
            let kind = s.item(cell.media)?.kind ?? .video
            let b = Block(id: UUID(), cells: [cell], isGroup: false, settings: Block.defaultSettings(for: [kind]))
            let n = s.tabs[t].sections[si].blocks.count
            s.tabs[t].sections[si].blocks.insert(b, at: max(0, min(index, n)))
        }
    }
    return s
}

/// How many script cells and lane tracks use this media.
func usageCount(of media: UUID, in show: Show) -> Int {
    show.tabs.flatMap(\.sections).reduce(0) { n, s in
        n + s.blocks.flatMap(\.cells).filter { $0.media == media }.count + (s.music?.tracks.filter { $0 == media }.count ?? 0)
    }
}

/// Remove a media item from the library and every place that uses it.
func removeMedia(_ media: UUID, from show: Show) -> Show {
    var s = show
    s.media.removeAll { $0.id == media }
    for t in s.tabs.indices {
        for i in s.tabs[t].sections.indices {
            for b in s.tabs[t].sections[i].blocks.indices {
                s.tabs[t].sections[i].blocks[b].cells.removeAll { $0.media == media }
                if s.tabs[t].sections[i].blocks[b].cells.count <= 1 { s.tabs[t].sections[i].blocks[b].isGroup = false }
            }
            s.tabs[t].sections[i].blocks.removeAll { $0.cells.isEmpty }
            s.tabs[t].sections[i].music?.tracks.removeAll { $0 == media }
        }
    }
    if let e = s.emergencyCue, s.block(e) == nil { s.emergencyCue = nil }
    return s
}
