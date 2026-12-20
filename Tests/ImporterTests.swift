import Foundation

let samplesDir = URL(fileURLWithPath: FileManager.default.currentDirectoryPath).appendingPathComponent("samples")

func blocking<T>(_ f: @escaping () async throws -> T) throws -> T {
    var result: Result<T, Error>!
    let sem = DispatchSemaphore(value: 0)
    Task.detached { do { result = .success(try await f()) } catch { result = .failure(error) }; sem.signal() }
    sem.wait()
    return try result.get()
}

func importerTests() {
    suite("copy_import") {
        let store = try ShowStore.create(named: "Imp", in: tmpDir())
        let items = try blocking { try await Importer(store: store).importFiles([samplesDir.appendingPathComponent("clip1.mp4")], link: false) }
        check(items.count == 1 && items[0].kind == .video && !items[0].linked, "video item")
        check(FileManager.default.fileExists(atPath: store.url(for: items[0]).path), "copied into media/")
        check(items[0].path.hasPrefix("media/"), "relative path")
        check(abs((items[0].duration ?? 0) - 6) < 0.3, "duration ≈ 6")
        check(FileManager.default.fileExists(atPath: store.thumbsDir.appendingPathComponent("\(items[0].id).jpg").path), "thumbnail")
    }
    suite("link_import") {
        let store = try ShowStore.create(named: "Imp", in: tmpDir())
        let items = try blocking { try await Importer(store: store).importFiles([samplesDir.appendingPathComponent("music1.m4a")], link: true) }
        check(items[0].linked && items[0].bookmark != nil && items[0].kind == .audio, "linked audio with bookmark")
        check((try? FileManager.default.contentsOfDirectory(atPath: store.mediaDir.path))?.isEmpty == true, "nothing copied")
    }
    suite("pdf_split") {
        let store = try ShowStore.create(named: "Imp", in: tmpDir())
        let show = Show(name: "x")
        let r = try Importer(store: store).importPDF(samplesDir.appendingPathComponent("quiz.pdf"), targetSize: CGSize(width: 1920, height: 1080), show: show)
        check(r.items.count == 3 && r.items.allSatisfy { $0.kind == .image }, "3 image items")
        check(r.items.allSatisfy { FileManager.default.fileExists(atPath: store.url(for: $0).path) }, "pngs written")
        check(r.section.name == "quiz" && r.section.blocks.count == 1, "one section named quiz")
        let b = r.section.blocks[0]
        check(b.isGroup && b.settings.playMode == .hold && b.settings.transitionSeconds == 0.5 && b.cells.count == 3, "hold group 0.5s")
    }
    suite("space_check") {
        let store = try ShowStore.create(named: "Imp", in: tmpDir())
        var imp = Importer(store: store); imp.freeSpace = { _ in 0.0000001 }
        do {
            _ = try blocking { try await imp.importFiles([samplesDir.appendingPathComponent("clip1.mp4")], link: false) }
            check(false, "should throw")
        } catch ImportError.notEnoughSpace { check(true, "throws notEnoughSpace") }
    }
    suite("unsupported") {
        let store = try ShowStore.create(named: "Imp", in: tmpDir())
        let bad = tmpDir().appendingPathComponent("x.webm"); try Data([0]).write(to: bad)
        do { _ = try blocking { try await Importer(store: store).importFiles([bad], link: false) }; check(false, "should throw") }
        catch ImportError.unsupported(let n) { check(n == "x.webm", "unsupported name") }
    }
}
