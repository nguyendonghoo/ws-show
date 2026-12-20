import Foundation

// A plain, name-based description of the script, for agents (MCP) and round-trips.
// Media are referred to by name ("clip1"), file name ("clip1.mp4") or id.

struct CellSpec: Codable, Equatable {
    var name: String
    var muted: Bool?
    var volume: Double?

    init(name: String, muted: Bool? = nil, volume: Double? = nil) { self.name = name; self.muted = muted; self.volume = volume }
    init(from decoder: Decoder) throws {
        if let s = try? decoder.singleValueContainer().decode(String.self) { self.init(name: s); return }
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.init(name: try c.decode(String.self, forKey: .name),
                  muted: try c.decodeIfPresent(Bool.self, forKey: .muted),
                  volume: try c.decodeIfPresent(Double.self, forKey: .volume))
    }
}

struct CueSpec: Codable, Equatable {
    var media: [CellSpec]
    var mode: PlayMode?
    var transition: TransitionKind?
    var transitionSeconds: Double?
    var endAction: EndAction?
    var music: MusicDuck?
    var imageSeconds: Double?
    var emergency: Bool?
}

struct MusicSpec: Codable, Equatable {
    var tracks: [String]
    var mode: LaneMode?
    var volume: Double?
    var muted: Bool?
    var autoStart: Bool?
    var stopOnEnter: Bool?
}

struct SectionSpec: Codable, Equatable {
    var name: String
    var cues: [CueSpec]
    var music: MusicSpec?
}

struct TabSpec: Codable, Equatable {
    var name: String
    var sections: [SectionSpec]
}

struct ScriptSpec: Codable, Equatable {
    var tabs: [TabSpec]
}

/// Find a media item by id, name or file name (case-insensitive).
func findMedia(_ key: String, in show: Show) -> MediaItem? {
    let k = key.trimmingCharacters(in: .whitespaces).lowercased()
    return show.media.first { $0.id.uuidString.lowercased() == k }
        ?? show.media.first { $0.name.lowercased() == k }
        ?? show.media.first { ($0.path as NSString).lastPathComponent.lowercased() == k }
        ?? show.media.first { $0.name.lowercased() == (k as NSString).deletingPathExtension }
}

/// Build tabs from the spec. replace = new tabs replace all; otherwise tabs merge by name (sections appended).
/// Every problem is collected and thrown together; nothing is changed on error.
func applyScript(_ spec: ScriptSpec, to show: Show, replace: Bool) throws -> Show {
    var errors: [String] = []
    var emergency: [(tabName: String, block: UUID)] = []

    func volume(_ v: Double?, _ fallback: Double, _ where_: String) -> Double {
        guard let v else { return fallback }
        if v < 0 || v > 1 { errors.append("\(where_): volume must be 0…1 (got \(v))") }
        return min(1, max(0, v))
    }

    // replace: keep ids of tabs/sections/cues that still exist (matched by name / by media list), so a cue
    // that is live or NEXT in the app survives an agent rewriting the script mid-show.
    var usedBlockIDs = Set<UUID>()
    var built: [ScriptTab] = []
    for t in spec.tabs {
        let oldTab = replace ? show.tabs.first { $0.name == t.name } : nil
        var tab = ScriptTab(id: oldTab?.id ?? UUID(), name: t.name, sections: [])
        for s in t.sections {
            let here = "\(t.name) › \(s.name)"
            let oldSec = oldTab?.sections.first { $0.name == s.name }
            var sec = Section(id: oldSec?.id ?? UUID(), name: s.name, collapsed: oldSec?.collapsed ?? false, blocks: [], music: nil)
            for (ci, c) in s.cues.enumerated() {
                let at = "\(here) › cue \(ci + 1)"
                if c.media.isEmpty { errors.append("\(at): no media"); continue }
                var cells: [Cell] = []
                var kinds: [MediaKind] = []
                for m in c.media {
                    guard let item = findMedia(m.name, in: show) else { errors.append("\(at): unknown media \"\(m.name)\" (import it first)"); continue }
                    if item.kind == .audio { errors.append("\(at): \"\(m.name)\" is audio — put it in the section's music, not in a cue"); continue }
                    var cell = show.newCell(media: item.id)
                    if let mu = m.muted { cell.muted = mu }
                    cell.volume = volume(m.volume, cell.volume, at)
                    cells.append(cell); kinds.append(item.kind)
                }
                guard cells.count == c.media.count else { continue }
                if Set(kinds).count > 1 { errors.append("\(at): a cue must be all videos or all images"); continue }
                var settings = Block.defaultSettings(for: kinds)
                if let m = c.mode {
                    if m == .hold && kinds.first != .image { errors.append("\(at): hold mode is for images only"); continue }
                    settings.playMode = m
                }
                if let v = c.transition { settings.transition = v }
                if let v = c.transitionSeconds { settings.transitionSeconds = max(0, min(10, v)) }
                if let v = c.endAction { settings.endAction = v }
                if let v = c.music { settings.music = v }
                if let v = c.imageSeconds { settings.imageSeconds = max(1, v) }
                let mediaIDs = cells.map(\.media)
                let reuse = oldSec?.blocks.first { $0.cells.map(\.media) == mediaIDs && !usedBlockIDs.contains($0.id) }?.id
                let block = Block(id: reuse ?? UUID(), cells: cells, isGroup: cells.count > 1, settings: settings)
                usedBlockIDs.insert(block.id)
                if c.emergency == true { emergency.append((t.name, block.id)) }
                sec.blocks.append(block)
            }
            if let m = s.music {
                var lane = MusicLane(tracks: [])
                for name in m.tracks {
                    guard let item = findMedia(name, in: show) else { errors.append("\(here) › music: unknown media \"\(name)\""); continue }
                    guard item.kind == .audio else { errors.append("\(here) › music: \"\(name)\" is not audio"); continue }
                    lane.tracks.append(item.id)
                }
                if let v = m.mode { lane.mode = v }
                lane.volume = volume(m.volume, lane.volume, "\(here) › music")
                if let v = m.muted { lane.muted = v }
                if let v = m.autoStart { lane.autoStart = v }
                if let v = m.stopOnEnter { lane.stopOnEnter = v }
                sec.music = lane
            }
            tab.sections.append(sec)
        }
        built.append(tab)
    }
    if emergency.count > 1 { errors.append("only one cue can be the emergency (backup) background") }
    guard errors.isEmpty else { throw EditError(message: errors.joined(separator: "\n")) }

    var out = show
    if replace {
        out.tabs = built
    } else {
        for t in built {
            if let i = out.tabs.firstIndex(where: { $0.name == t.name }) { out.tabs[i].sections += t.sections }
            else { out.tabs.append(t) }
        }
    }
    if let e = emergency.first, let tab = out.tabs.first(where: { $0.sections.contains { $0.blocks.contains { $0.id == e.block } } }) {
        out.emergencyCue = CueRef(tab: tab.id, block: e.block)
    } else if let ec = out.emergencyCue, out.block(ec) == nil {
        out.emergencyCue = nil
    }
    return out
}

/// The show's script as a spec (names, not ids), suitable to edit and send back to applyScript.
func scriptSpec(from show: Show) -> ScriptSpec {
    func name(_ id: UUID) -> String { show.item(id)?.name ?? id.uuidString }
    return ScriptSpec(tabs: show.tabs.map { t in
        TabSpec(name: t.name, sections: t.sections.map { s in
            SectionSpec(name: s.name, cues: s.blocks.map { b in
                CueSpec(media: b.cells.map { CellSpec(name: name($0.media), muted: $0.muted, volume: $0.volume) },
                        mode: b.settings.playMode, transition: b.settings.transition, transitionSeconds: b.settings.transitionSeconds,
                        endAction: b.settings.endAction, music: b.settings.music, imageSeconds: b.settings.imageSeconds,
                        emergency: show.emergencyCue == CueRef(tab: t.id, block: b.id) ? true : nil)
            }, music: s.music.map { l in
                MusicSpec(tracks: l.tracks.map(name), mode: l.mode, volume: l.volume, muted: l.muted, autoStart: l.autoStart, stopOnEnter: l.stopOnEnter)
            })
        })
    })
}
