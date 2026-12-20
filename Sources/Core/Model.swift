import Foundation

enum MediaKind: String, Codable { case video, image, audio }
enum PlayMode: String, Codable { case loop, once, hold }          // hold: image groups only, manual step
enum TransitionKind: String, Codable { case cut, crossfade, fadeThroughBlack }
enum EndAction: String, Codable { case next, returnToLoop, holdLastFrame, black, logo }
enum MusicDuck: String, Codable { case keep, lower, off }
enum LaneMode: String, Codable { case once, loop }

struct MediaItem: Codable, Identifiable, Hashable {
    var id: UUID
    var name: String
    var kind: MediaKind
    var path: String            // "media/x.mp4" (copied) or absolute path (linked)
    var linked: Bool
    var bookmark: Data?
    var duration: Double?
}

/// One media placed in the script. The same media can appear in several cells with different audio.
struct Cell: Codable, Identifiable, Hashable {
    var id: UUID
    var media: UUID
    var muted: Bool
    var volume: Double
}

struct CueSettings: Codable, Hashable {
    var playMode: PlayMode
    var transition: TransitionKind = .crossfade
    var transitionSeconds: Double = 1.0
    var endAction: EndAction = .holdLastFrame
    var music: MusicDuck = .keep
    var imageSeconds: Double = 5
}

struct Block: Codable, Identifiable, Hashable {
    var id: UUID
    var cells: [Cell]
    var isGroup: Bool
    var settings: CueSettings

    static func defaultSettings(for kinds: [MediaKind]) -> CueSettings {
        if kinds.count > 1 { return CueSettings(playMode: .loop) }
        return CueSettings(playMode: kinds.first == .video ? .once : .loop)
    }
}

struct MusicLane: Codable, Hashable {
    var tracks: [UUID]
    var mode: LaneMode = .loop
    var volume: Double = 1.0
    var muted = false
    var autoStart = true
    var stopOnEnter = false
}

struct Section: Codable, Identifiable, Hashable {
    var id: UUID
    var name: String
    var collapsed: Bool
    var blocks: [Block]
    var music: MusicLane?
}

struct ScriptTab: Codable, Identifiable, Hashable {
    var id: UUID
    var name: String
    var sections: [Section]
}

struct Show: Codable, Equatable {
    var formatVersion = 1
    var name: String
    var media: [MediaItem]
    var tabs: [ScriptTab]
    var blackoutMutesVideo = true
    var defaultCellMuted = false
    var defaultCellVolume = 1.0
    var emergencyCue: CueRef?

    init(name: String, media: [MediaItem] = [], tabs: [ScriptTab] = []) {
        self.name = name; self.media = media; self.tabs = tabs
    }
}

struct CueRef: Codable, Hashable {
    var tab: UUID
    var block: UUID
}

struct LiveState: Codable, Equatable {
    var cue: CueRef
    var itemIndex: Int
    var position: Double
    var musicSection: UUID?
    var musicIndex: Int?
    var musicPosition: Double?
}

extension Show {
    func item(_ id: UUID) -> MediaItem? { media.first { $0.id == id } }

    func newCell(media: UUID) -> Cell {
        Cell(id: UUID(), media: media, muted: defaultCellMuted, volume: defaultCellVolume)
    }

    func tab(_ id: UUID) -> ScriptTab? { tabs.first { $0.id == id } }

    func block(_ ref: CueRef) -> Block? {
        tab(ref.tab)?.sections.lazy.flatMap(\.blocks).first { $0.id == ref.block }
    }

    /// Section containing the block.
    func section(of ref: CueRef) -> Section? {
        tab(ref.tab)?.sections.first { $0.blocks.contains { $0.id == ref.block } }
    }

    /// Cues of a tab in play order (sections → blocks).
    func cues(in tab: UUID) -> [CueRef] {
        self.tab(tab)?.sections.flatMap { s in s.blocks.map { CueRef(tab: tab, block: $0.id) } } ?? []
    }

    func kinds(of block: Block) -> [MediaKind] { block.cells.compactMap { item($0.media)?.kind } }
}
