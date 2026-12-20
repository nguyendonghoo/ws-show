import Foundation
// Builds samples/Demo.wsshow from samples/ for manual testing.
let root = URL(fileURLWithPath: CommandLine.arguments[1])
let samples = root.appendingPathComponent("samples")
try? FileManager.default.removeItem(at: samples.appendingPathComponent("Demo.wsshow"))
let store = try ShowStore.create(named: "Demo", in: samples)
var show = Show(name: "Gala Demo")
let sem = DispatchSemaphore(value: 0)
var items: [MediaItem] = []
Task.detached {
    items = try await Importer(store: store).importFiles(
        ["clip1.mp4", "clip2.mp4", "clip3.mp4", "clip4.mp4", "clip5.mp4", "img1.png", "music1.m4a"].map { samples.appendingPathComponent($0) }, link: false)
    sem.signal()
}
sem.wait()
show.media = items
func id(_ n: String) -> UUID { items.first { $0.name == n }!.id }
func single(_ n: String, _ s: CueSettings) -> Block { Block(id: UUID(), cells: [show.newCell(media: id(n))], isGroup: false, settings: s) }
let g = Block(id: UUID(), cells: [show.newCell(media: id("clip1")), show.newCell(media: id("clip2"))], isGroup: true, settings: CueSettings(playMode: .loop))
var c5 = single("clip5", CueSettings(playMode: .once, endAction: .next)); c5.cells[0].volume = 0.6
var c3 = single("clip3", CueSettings(playMode: .once, endAction: .returnToLoop, music: .lower)); c3.cells[0].muted = true
let pdf = try Importer(store: store).importPDF(samples.appendingPathComponent("quiz.pdf"), targetSize: CGSize(width: 1920, height: 1080), show: show)
show.media += pdf.items
let s1 = Section(id: UUID(), name: "Đón khách", collapsed: false, blocks: [g], music: nil)
let s2 = Section(id: UUID(), name: "Khai mạc", collapsed: false, blocks: [c5, c3], music: MusicLane(tracks: [id("music1")], mode: .loop, volume: 0.5))
var s3 = pdf.section; s3.name = "Quiz"
let tab1 = ScriptTab(id: UUID(), name: "Lễ chính", sections: [s1, s2, s3])
let tab2 = ScriptTab(id: UUID(), name: "Dự phòng", sections: [Section(id: UUID(), name: "Chờ", collapsed: false, blocks: [single("img1", CueSettings(playMode: .loop))], music: nil)])
show.tabs = [tab1, tab2]
try store.save(show)
print(store.folder.path)
