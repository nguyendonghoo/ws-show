import Foundation
import AVFoundation
import AppKit
import PDFKit
import UniformTypeIdentifiers

enum ImportError: Error, Equatable {
    case notEnoughSpace(neededGB: Double, freeGB: Double)
    case unsupported(String)
}

struct Importer {
    let store: ShowStore
    var freeSpace: (URL) -> Double = Importer.freeDiskGB

    static let videoExt: Set<String> = ["mp4", "mov", "m4v"]
    static let imageExt: Set<String> = ["jpg", "jpeg", "png", "heic"]
    static let audioExt: Set<String> = ["mp3", "m4a", "aac", "wav", "aiff", "aif"]

    static func kind(of url: URL) -> MediaKind? {
        let e = url.pathExtension.lowercased()
        if videoExt.contains(e) { return .video }
        if imageExt.contains(e) { return .image }
        if audioExt.contains(e) { return .audio }
        return nil
    }

    static func freeDiskGB(at url: URL) -> Double {
        let v = try? url.resourceValues(forKeys: [.volumeAvailableCapacityForImportantUsageKey])
        return Double(v?.volumeAvailableCapacityForImportantUsage ?? 0) / 1e9
    }

    func importFiles(_ urls: [URL], link: Bool) async throws -> [MediaItem] {
        for u in urls where Self.kind(of: u) == nil { throw ImportError.unsupported(u.lastPathComponent) }
        if !link {
            let bytes = urls.reduce(0.0) { $0 + Double((try? $1.resourceValues(forKeys: [.fileSizeKey]).fileSize) ?? 0) }
            let needed = bytes / 1e9 + 0.5     // keep 0.5 GB headroom
            let free = freeSpace(store.folder)
            if needed > free { throw ImportError.notEnoughSpace(neededGB: needed, freeGB: free) }
        }
        var out: [MediaItem] = []
        for u in urls {
            let kind = Self.kind(of: u)!
            let id = UUID()
            var item = MediaItem(id: id, name: u.deletingPathExtension().lastPathComponent, kind: kind, path: "", linked: link, bookmark: nil, duration: nil)
            if link {
                item.path = u.path
                item.bookmark = try? u.bookmarkData(options: [], includingResourceValuesForKeys: nil, relativeTo: nil)
            } else {
                let dest = uniqueURL(in: store.mediaDir, name: u.lastPathComponent)
                try FileManager.default.copyItem(at: u, to: dest)
                item.path = "media/" + dest.lastPathComponent
            }
            let src = store.url(for: item)
            if kind != .image {
                let asset = AVURLAsset(url: src)
                if let d = try? await asset.load(.duration), d.isNumeric { item.duration = d.seconds }
            }
            writeThumb(for: item, from: src)
            out.append(item)
        }
        return out
    }

    /// Split a PDF into PNG pages and build a new section with one hold-mode image group.
    func importPDF(_ url: URL, targetSize: CGSize, show: Show) throws -> (items: [MediaItem], section: Section) {
        guard let doc = PDFDocument(url: url), doc.pageCount > 0 else { throw ImportError.unsupported(url.lastPathComponent) }
        let base = url.deletingPathExtension().lastPathComponent
        var items: [MediaItem] = []
        for i in 0..<doc.pageCount {
            guard let page = doc.page(at: i) else { continue }
            let bounds = page.bounds(for: .mediaBox)
            let scale = min(targetSize.width / bounds.width, targetSize.height / bounds.height)
            let w = Int(bounds.width * scale), h = Int(bounds.height * scale)
            guard let ctx = CGContext(data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: 0,
                                      space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { continue }
            ctx.setFillColor(CGColor(gray: 1, alpha: 1)); ctx.fill(CGRect(x: 0, y: 0, width: w, height: h))
            ctx.scaleBy(x: scale, y: scale)
            ctx.translateBy(x: -bounds.minX, y: -bounds.minY)
            page.draw(with: .mediaBox, to: ctx)
            guard let cg = ctx.makeImage() else { continue }
            let dest = uniqueURL(in: store.mediaDir, name: String(format: "%@-p%02d.png", base, i + 1))
            let rep = NSBitmapImageRep(cgImage: cg)
            try rep.representation(using: .png, properties: [:])?.write(to: dest)
            let item = MediaItem(id: UUID(), name: "\(base) – trang \(i + 1)", kind: .image, path: "media/" + dest.lastPathComponent, linked: false, bookmark: nil, duration: nil)
            writeThumb(for: item, from: dest)
            items.append(item)
        }
        var settings = CueSettings(playMode: .hold)
        settings.transitionSeconds = 0.5
        let block = Block(id: UUID(), cells: items.map { show.newCell(media: $0.id) }, isGroup: true, settings: settings)
        return (items, Section(id: UUID(), name: base, collapsed: false, blocks: [block], music: nil))
    }

    func thumbURL(_ id: UUID) -> URL { store.thumbsDir.appendingPathComponent("\(id).jpg") }

    private func writeThumb(for item: MediaItem, from src: URL) {
        var cg: CGImage?
        switch item.kind {
        case .video:
            let gen = AVAssetImageGenerator(asset: AVURLAsset(url: src))
            gen.appliesPreferredTrackTransform = true
            gen.maximumSize = CGSize(width: 320, height: 320)
            cg = try? gen.copyCGImage(at: CMTime(seconds: 1, preferredTimescale: 600), actualTime: nil)
        case .image:
            if let s = CGImageSourceCreateWithURL(src as CFURL, nil) {
                cg = CGImageSourceCreateThumbnailAtIndex(s, 0, [kCGImageSourceCreateThumbnailFromImageAlways: true,
                                                                kCGImageSourceThumbnailMaxPixelSize: 320,
                                                                kCGImageSourceCreateThumbnailWithTransform: true] as CFDictionary)
            }
        case .audio: return
        }
        guard let cg else { return }
        let rep = NSBitmapImageRep(cgImage: cg)
        try? rep.representation(using: .jpeg, properties: [.compressionFactor: 0.75])?.write(to: thumbURL(item.id))
    }

    private func uniqueURL(in dir: URL, name: String) -> URL {
        var u = dir.appendingPathComponent(name)
        let base = (name as NSString).deletingPathExtension, ext = (name as NSString).pathExtension
        var n = 2
        while FileManager.default.fileExists(atPath: u.path) { u = dir.appendingPathComponent("\(base)-\(n).\(ext)"); n += 1 }
        return u
    }
}
