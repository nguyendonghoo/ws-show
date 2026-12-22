import Foundation

enum StoreError: Error { case unreadable(String) }

final class ShowStore {
    let folder: URL
    var mediaDir: URL { folder.appendingPathComponent("media") }
    var thumbsDir: URL { folder.appendingPathComponent("thumbs") }
    var showURL: URL { folder.appendingPathComponent("show.json") }
    private var backupURL: URL { folder.appendingPathComponent("show.backup.json") }
    private var liveURL: URL { folder.appendingPathComponent("live-state.json") }

    init(folder: URL) { self.folder = folder }

    static func create(named name: String, in parent: URL) throws -> ShowStore {
        let folder = parent.appendingPathComponent("\(name).wsshow")
        let store = ShowStore(folder: folder)
        try store.ensureDirs()
        return store
    }

    func ensureDirs() throws {
        let fm = FileManager.default
        for d in [folder, mediaDir, thumbsDir] { try fm.createDirectory(at: d, withIntermediateDirectories: true) }
    }

    private static let encoder: JSONEncoder = {
        let e = JSONEncoder(); e.outputFormatting = [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]; return e
    }()

    func load() throws -> Show {
        if let s = try? decode(showURL) { return s }
        if let s = try? decode(backupURL) { return s }
        throw StoreError.unreadable(showURL.path)
    }

    private func decode(_ url: URL) throws -> Show {
        try JSONDecoder().decode(Show.self, from: Data(contentsOf: url))
    }

    func save(_ show: Show) throws {
        let fm = FileManager.default
        // Keep the previous good version as backup (only if it still decodes).
        if fm.fileExists(atPath: showURL.path), (try? decode(showURL)) != nil {
            let data = try Data(contentsOf: showURL)
            try data.write(to: backupURL, options: .atomic)
        }
        try Self.encoder.encode(show).write(to: showURL, options: .atomic)
    }

    func saveLive(_ s: LiveState?) throws {
        if let s { try Self.encoder.encode(s).write(to: liveURL, options: .atomic) }
        else { try? FileManager.default.removeItem(at: liveURL) }
    }

    func loadLive() -> LiveState? {
        guard let d = try? Data(contentsOf: liveURL) else { return nil }
        return try? JSONDecoder().decode(LiveState.self, from: d)
    }

    /// show.json may come from someone else, so its paths are untrusted: only a plain file that really
    /// sits in this show's media folder is ever deleted (no "..", no folders, no symlinked media/).
    func removeCopiedFile(for item: MediaItem) {
        guard !item.linked else { return }
        let file = url(for: item)
        let realMedia = folder.resolvingSymlinksInPath().appendingPathComponent("media")
        var isDirectory: ObjCBool = false
        guard file.deletingLastPathComponent().resolvingSymlinksInPath().path == realMedia.path,
              FileManager.default.fileExists(atPath: file.path, isDirectory: &isDirectory), !isDirectory.boolValue
        else { return }
        try? FileManager.default.removeItem(at: file)
    }

    func url(for item: MediaItem) -> URL {
        if item.linked {
            if let bm = item.bookmark {
                var stale = false
                if let u = try? URL(resolvingBookmarkData: bm, options: [.withoutUI], relativeTo: nil, bookmarkDataIsStale: &stale) { return u }
            }
            return URL(fileURLWithPath: item.path)
        }
        return folder.appendingPathComponent(item.path)
    }
}
