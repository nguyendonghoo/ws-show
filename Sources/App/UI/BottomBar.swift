import SwiftUI

struct BottomBar: View {
    @Environment(AppModel.self) var model
    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 8) {
                Text("THƯ VIỆN").font(Theme.body(11, weight: .heavy)).foregroundStyle(Theme.muted)
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 6) {
                        ForEach(model.show.media) { m in LibraryChip(item: m) }
                    }
                }
                if model.mode == .edit {
                    Menu("+ Thêm file/PDF") {
                        Button("Thêm file (chép vào show)") { model.importPanel(into: nil, link: false) }
                        Button("Liên kết file gốc (không chép)") { model.importPanel(into: nil, link: true) }
                    }.menuStyle(.borderlessButton).fixedSize()
                }
            }
        }
        .panel()
    }
}

struct LibraryChip: View {
    @Environment(AppModel.self) var model
    let item: MediaItem
    var body: some View {
        HStack(spacing: 4) {
            if let img = model.thumb(item.id) {
                Image(nsImage: img).resizable().aspectRatio(contentMode: .fill).frame(width: 36, height: 22).clipShape(RoundedRectangle(cornerRadius: 4))
            } else {
                Image(systemName: item.kind == .audio ? "music.note" : (item.kind == .image ? "photo" : "film")).frame(width: 22)
            }
            Text(item.name).font(Theme.body(11)).lineLimit(1)
            if item.linked { Image(systemName: "link").font(.system(size: 9)).foregroundStyle(Theme.muted) }
        }
        .padding(.horizontal, 6).padding(.vertical, 4)
        .background(RoundedRectangle(cornerRadius: 8).fill(Theme.panelHi))
        .onDrag { NSItemProvider(object: "media:\(item.id.uuidString)" as NSString) }
        .help("Kéo vào một phần (hoặc dòng nhạc nền)")
    }
}
