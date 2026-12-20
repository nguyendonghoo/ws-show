import SwiftUI
import AppKit
import Observation

enum Mode: String { case edit, live }

@MainActor
@Observable
final class AppModel {
    var show = Show(name: "")
    var store: ShowStore?
    var mode: Mode = .edit { didSet { playback?.output.fenceCursor = mode == .live; if mode == .live { selection = []; selectedBlock = nil } } }
    var selection: Set<UUID> = []           // selected cell ids
    var selectedBlock: CueRef?
    var viewTab: UUID?                      // tab shown in the script panel
    var errorMessage: String?
    var renaming: UUID?                     // tab or section id being renamed
    @ObservationIgnored private var thumbCache: [UUID: NSImage] = [:]
    var playback: Playback?
    var preflight: [PreflightIssue] = []
    var preflightRunning = false
    var showPreflight = false
    var resumeOffer: LiveState?
    @ObservationIgnored let guardian = SystemGuard()
    @ObservationIgnored var onShowChanged: (() -> Void)?
    @ObservationIgnored private var watchTimer: Timer?
    @ObservationIgnored private var seenMTime: Date?

    var hasShow: Bool { store != nil }

    // MARK: show files

    func newShow() {
        let panel = NSSavePanel()
        panel.title = L("New show", "Tạo show mới")
        panel.nameFieldStringValue = "Su kien moi"
        panel.prompt = L("Create", "Tạo")
        guard panel.runModal() == .OK, let url = panel.url else { return }
        do {
            let store = try ShowStore.create(named: url.lastPathComponent.replacingOccurrences(of: ".wsshow", with: ""), in: url.deletingLastPathComponent())
            var s = Show(name: url.deletingPathExtension().lastPathComponent)
            let sec = Section(id: UUID(), name: L("Section 1", "Phần 1"), collapsed: false, blocks: [], music: nil)
            s.tabs = [ScriptTab(id: UUID(), name: L("Script", "Kịch bản"), sections: [sec])]
            try store.save(s)
            open(store: store, show: s)
        } catch { errorMessage = L("Could not create show: ", "Không tạo được show: ") + error.localizedDescription }
    }

    func openShowPanel() {
        let panel = NSOpenPanel()
        panel.title = L("Open show", "Mở show")
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.treatsFilePackagesAsDirectories = false
        guard panel.runModal() == .OK, let url = panel.url else { return }
        openShow(url)
    }

    func openShow(_ url: URL) {
        let store = ShowStore(folder: url)
        do {
            try store.ensureDirs()
            open(store: store, show: try store.load())
        } catch { errorMessage = L("Could not open show: ", "Không mở được show: ") + url.lastPathComponent }
    }

    private func open(store: ShowStore, show: Show) {
        self.store = store
        self.show = show
        viewTab = show.tabs.first?.id
        selection = []; selectedBlock = nil; thumbCache = [:]
        if ProcessInfo.processInfo.environment["WSSHOW_SHOW"] == nil {     // test runs must not replace the operator's last show
            UserDefaults.standard.set(store.folder.path, forKey: "lastShowPath")
        }
        resumeOffer = store.loadLive()
        seenMTime = showMTime()
        startWatching()
        onShowChanged?()
        guardian.beginShowAssertions()
        runPreflight(openSheetOnProblems: true)
    }

    func runPreflight(openSheetOnProblems: Bool = false) {
        guard let store, let pb = playback else { return }
        preflightRunning = true
        Task { @MainActor in
            let facts = await guardian.gatherFacts(show: show, store: store, pb: pb)
            preflight = preflightIssues(facts, show: show, english: Localizer.shared.lang == .en)
            preflightRunning = false
            if openSheetOnProblems, preflight.contains(where: { $0.severity == .error }) { showPreflight = true }
        }
    }

    var problemMedia: Set<UUID> { Set(preflight.filter { $0.severity == .error }.compactMap(\.itemID)) }

    func acceptResume() {
        guard let r = resumeOffer, let pb = playback else { return }
        resumeOffer = nil
        pb.execute([.play(cue: r.cue, itemIndex: r.itemIndex, transition: .crossfade, seconds: 1, resumeAt: r.position > 0 ? r.position : nil)])
        pb.resumeTransport(r)
    }

    func reopenLast() {
        if let p = ProcessInfo.processInfo.environment["WSSHOW_SHOW"] { openShow(URL(fileURLWithPath: p)); return }   // dev/testing
        if let p = UserDefaults.standard.string(forKey: "lastShowPath"), FileManager.default.fileExists(atPath: p) {
            openShow(URL(fileURLWithPath: p))
        }
    }

    /// Persist after every mutation.
    func commit(_ change: (inout Show) -> Void) {
        // Mutate a copy: closures read self.show (locate(...)) while editing; changing `show` in place
        // was a Swift exclusivity violation → crash on section move/rename/collapse/delete/lane edits.
        var copy = show
        change(&copy)
        show = copy
        defer { seenMTime = showMTime() }
        do { try store?.save(show) } catch { errorMessage = L("Save failed: ", "Lỗi lưu show: ") + error.localizedDescription }
        onShowChanged?()
    }

    // MARK: external edits (agent / MCP writes show.json)

    private func showMTime() -> Date? {
        guard let store else { return nil }
        return (try? store.showURL.resourceValues(forKeys: [.contentModificationDateKey]))?.contentModificationDate
    }

    private func startWatching() {
        watchTimer?.invalidate()
        watchTimer = Timer.scheduledTimer(withTimeInterval: 1, repeats: true) { [weak self] _ in
            DispatchQueue.main.async { self?.reloadIfChangedOnDisk() }
        }
    }

    func reloadIfChangedOnDisk() {
        guard let store, let m = showMTime(), m != seenMTime else { return }
        seenMTime = m
        guard let s = try? store.load(), s != show else { return }
        // Drop references to blocks that no longer exist BEFORE swapping the show, so no view reads a dangling id.
        if let b = selectedBlock, s.block(b) == nil { selectedBlock = nil }
        show = s
        thumbCache = [:]
        selection = []
        if let v = viewTab, show.tab(v) == nil { viewTab = show.tabs.first?.id }
        if let b = selectedBlock, show.block(b) == nil { selectedBlock = nil }
        if viewTab == nil { viewTab = show.tabs.first?.id }
        onShowChanged?()
    }

    // MARK: lookups

    var currentTab: ScriptTab? { viewTab.flatMap(show.tab) ?? show.tabs.first }

    func thumb(_ media: UUID) -> NSImage? {
        if let i = thumbCache[media] { return i }
        guard let store else { return nil }
        let img = NSImage(contentsOf: store.thumbsDir.appendingPathComponent("\(media).jpg"))
        thumbCache[media] = img
        return img
    }

    func kind(_ media: UUID) -> MediaKind? { show.item(media)?.kind }

    func locate(section id: UUID) -> (Int, Int)? {
        for (t, tab) in show.tabs.enumerated() { if let s = tab.sections.firstIndex(where: { $0.id == id }) { return (t, s) } }
        return nil
    }

    func locate(block ref: CueRef) -> (Int, Int, Int)? {
        guard let t = show.tabs.firstIndex(where: { $0.id == ref.tab }) else { return nil }
        for (s, sec) in show.tabs[t].sections.enumerated() {
            if let b = sec.blocks.firstIndex(where: { $0.id == ref.block }) { return (t, s, b) }
        }
        return nil
    }

    func sectionOfCell(_ cell: UUID) -> (Int, Int)? {
        for (t, tab) in show.tabs.enumerated() {
            for (s, sec) in tab.sections.enumerated() where sec.blocks.contains(where: { $0.cells.contains { $0.id == cell } }) { return (t, s) }
        }
        return nil
    }

    // MARK: tabs & sections

    func addTab() {
        let t = ScriptTab(id: UUID(), name: "Tab \(show.tabs.count + 1)", sections: [Section(id: UUID(), name: L("Section 1", "Phần 1"), collapsed: false, blocks: [], music: nil)])
        commit { $0.tabs.append(t) }
        viewTab = t.id; renaming = t.id
    }
    func renameTab(_ id: UUID, _ name: String) { commit { s in if let i = s.tabs.firstIndex(where: { $0.id == id }) { s.tabs[i].name = name } } }
    func deleteTab(_ id: UUID) {
        guard show.tabs.count > 1 else { errorMessage = L("A show needs at least one tab", "Show phải có ít nhất 1 tab"); return }
        commit { $0.tabs.removeAll { $0.id == id } }
        if viewTab == id { viewTab = show.tabs.first?.id }
    }
    func moveTab(_ id: UUID, by delta: Int) {
        commit { s in
            guard let i = s.tabs.firstIndex(where: { $0.id == id }) else { return }
            let j = max(0, min(s.tabs.count - 1, i + delta)); s.tabs.swapAt(i, j)
        }
    }

    func addSection(to tab: UUID) {
        let sec = Section(id: UUID(), name: L("Section ", "Phần ") + "\((show.tab(tab)?.sections.count ?? 0) + 1)", collapsed: false, blocks: [], music: nil)
        commit { s in if let i = s.tabs.firstIndex(where: { $0.id == tab }) { s.tabs[i].sections.append(sec) } }
        renaming = sec.id
    }
    func renameSection(_ id: UUID, _ name: String) { commit { s in if let (t, i) = locate(section: id) { s.tabs[t].sections[i].name = name } } }
    func toggleCollapse(_ id: UUID) { commit { s in if let (t, i) = locate(section: id) { s.tabs[t].sections[i].collapsed.toggle() } } }
    func deleteSection(_ id: UUID) { commit { s in if let (t, i) = locate(section: id) { s.tabs[t].sections.remove(at: i) } } }
    func moveSection(_ id: UUID, by delta: Int) {
        commit { s in
            guard let (t, i) = locate(section: id) else { return }
            let j = max(0, min(s.tabs[t].sections.count - 1, i + delta)); s.tabs[t].sections.swapAt(i, j)
        }
    }

    // MARK: cells & blocks

    func addItems(_ ids: [UUID], to section: UUID, at index: Int? = nil) {
        commit { s in
            guard let (t, i) = locate(section: section) else { return }
            let blocks = ids.compactMap { id -> Block? in
                guard let item = s.item(id), item.kind != .audio else { return nil }
                return Block(id: UUID(), cells: [s.newCell(media: id)], isGroup: false, settings: Block.defaultSettings(for: [item.kind]))
            }
            let n = s.tabs[t].sections[i].blocks.count
            s.tabs[t].sections[i].blocks.insert(contentsOf: blocks, at: min(index ?? n, n))
        }
    }

    func groupSelection() {
        guard let (t, i) = selection.first.flatMap(sectionOfCell) else { return }
        do {
            let sec = try group(cellIDs: Array(selection), in: show.tabs[t].sections[i], kindOf: kind)
            commit { $0.tabs[t].sections[i] = sec }
            selection = []
        } catch is EditError { errorMessage = L("Only group adjacent cells of one kind (all video or all images)", "Chỉ gom các ô liền nhau, cùng loại (toàn video hoặc toàn hình)") } catch {}
    }

    func ungroup(_ ref: CueRef) {
        guard let (t, s, _) = locate(block: ref) else { return }
        let sec = WSShow.ungroup(blockID: ref.block, in: show.tabs[t].sections[s], kindOf: kind)
        commit { $0.tabs[t].sections[s] = sec }
    }

    func moveCell(_ cell: UUID, toSection: UUID, index: Int) {
        let new = WSShow.moveCell(cell, toSection: toSection, index: index, in: show)
        commit { $0 = new }
    }

    func deleteSelection() {
        let ids = selection
        commit { s in
            for t in s.tabs.indices { for i in s.tabs[t].sections.indices {
                for b in s.tabs[t].sections[i].blocks.indices {
                    s.tabs[t].sections[i].blocks[b].cells.removeAll { ids.contains($0.id) }
                    if s.tabs[t].sections[i].blocks[b].cells.count <= 1 { s.tabs[t].sections[i].blocks[b].isGroup = false }
                }
                s.tabs[t].sections[i].blocks.removeAll { $0.cells.isEmpty }
            } }
        }
        selection = []
    }

    func updateBlock(_ ref: CueRef, _ change: (inout Block) -> Void) {
        guard let (t, s, b) = locate(block: ref) else { return }
        commit { change(&$0.tabs[t].sections[s].blocks[b]) }
    }

    func setCellAudio(_ cell: UUID, muted: Bool? = nil, volume: Double? = nil) {
        commit { s in
            for t in s.tabs.indices { for i in s.tabs[t].sections.indices { for b in s.tabs[t].sections[i].blocks.indices {
                if let c = s.tabs[t].sections[i].blocks[b].cells.firstIndex(where: { $0.id == cell }) {
                    if let muted { s.tabs[t].sections[i].blocks[b].cells[c].muted = muted }
                    if let volume { s.tabs[t].sections[i].blocks[b].cells[c].volume = max(0, min(1, volume)) }
                }
            } } }
        }
    }

    func cell(_ id: UUID) -> Cell? {
        for t in show.tabs { for s in t.sections { for b in s.blocks { if let c = b.cells.first(where: { $0.id == id }) { return c } } } }
        return nil
    }

    // MARK: music lanes

    func setLane(_ section: UUID, _ lane: MusicLane?) { commit { s in if let (t, i) = locate(section: section) { s.tabs[t].sections[i].music = lane } } }
    func updateLane(_ section: UUID, _ change: (inout MusicLane) -> Void) {
        commit { s in if let (t, i) = locate(section: section), s.tabs[t].sections[i].music != nil { change(&s.tabs[t].sections[i].music!) } }
    }
    func addTracks(_ ids: [UUID], toLaneOf section: UUID) {
        let audio = ids.filter { kind($0) == .audio }
        guard !audio.isEmpty else { return }
        commit { s in
            guard let (t, i) = locate(section: section) else { return }
            if s.tabs[t].sections[i].music == nil { s.tabs[t].sections[i].music = MusicLane(tracks: []) }
            s.tabs[t].sections[i].music!.tracks += audio
        }
    }

    // MARK: library

    func deleteMedia(_ id: UUID) {
        guard mode == .edit, let item = show.item(id) else { return }
        let used = usageCount(of: id, in: show)
        if used > 0 {
            let a = NSAlert()
            a.messageText = L("Delete \"\(item.name)\"?", "Xoá \"\(item.name)\"?")
            a.informativeText = L("It is used in \(used) place(s) in the script. Those cells will be removed too.",
                                  "File đang dùng ở \(used) chỗ trong kịch bản. Các ô đó sẽ bị xoá theo.")
            a.addButton(withTitle: L("Cancel", "Huỷ"))
            a.addButton(withTitle: L("Delete", "Xoá"))
            guard a.runModal() == .alertSecondButtonReturn else { return }
        }
        commit { $0 = removeMedia(id, from: $0) }
        selection = []; selectedBlock = nil
        if let store {
            if !item.linked { try? FileManager.default.removeItem(at: store.url(for: item)) }
            try? FileManager.default.removeItem(at: store.thumbsDir.appendingPathComponent("\(id).jpg"))
        }
        thumbCache[id] = nil
    }

    // MARK: import

    func importURLs(_ urls: [URL], into section: UUID?, link: Bool = false) {
        guard let store else { return }
        let pdfs = urls.filter { $0.pathExtension.lowercased() == "pdf" }
        let files = urls.filter { $0.pathExtension.lowercased() != "pdf" }
        let importer = Importer(store: store)
        for pdf in pdfs {
            do {
                let size = NSScreen.screens.dropFirst().first?.frame.size ?? CGSize(width: 1920, height: 1080)
                let scale = NSScreen.screens.dropFirst().first?.backingScaleFactor ?? 1
                let r = try importer.importPDF(pdf, targetSize: CGSize(width: size.width * scale, height: size.height * scale), show: show)
                let tabID = viewTab ?? show.tabs.first?.id
                commit { s in
                    s.media += r.items
                    if let t = s.tabs.firstIndex(where: { $0.id == tabID }) { s.tabs[t].sections.append(r.section) }
                }
            } catch { errorMessage = L("Cannot read PDF: ", "Không đọc được PDF: ") + pdf.lastPathComponent }
        }
        guard !files.isEmpty else { return }
        Task { @MainActor in
            do {
                let items = try await importer.importFiles(files, link: link)
                commit { $0.media += items }
                if let section {
                    addItems(items.filter { $0.kind != .audio }.map(\.id), to: section)
                    addTracks(items.filter { $0.kind == .audio }.map(\.id), toLaneOf: section)
                }
            } catch ImportError.notEnoughSpace(let need, let free) {
                errorMessage = String(format: L("Not enough disk space: need %.1f GB, %.1f GB free. Try \"Link original files\".", "Không đủ dung lượng: cần %.1f GB, còn %.1f GB. Thử \"Liên kết file gốc\"."), need, free)
            } catch ImportError.unsupported(let name) {
                errorMessage = L("Unsupported format: ", "Định dạng không hỗ trợ: ") + name + " (mp4/mov/m4v, jpg/png/heic, mp3/m4a/wav/aiff, pdf)"
            } catch { errorMessage = L("Import failed: ", "Lỗi nhập file: ") + error.localizedDescription }
        }
    }

    func importPanel(into section: UUID?, link: Bool) {
        let panel = NSOpenPanel()
        panel.title = link ? L("Link original files (no copy)", "Liên kết file gốc (không chép)") : L("Add files to show", "Thêm file vào show")
        panel.allowsMultipleSelection = true
        panel.allowedContentTypes = [.movie, .mpeg4Movie, .quickTimeMovie, .image, .audio, .pdf]
        guard panel.runModal() == .OK else { return }
        importURLs(panel.urls, into: section, link: link)
    }
}
