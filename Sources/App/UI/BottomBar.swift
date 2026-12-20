import SwiftUI

struct BottomBar: View {
    @Environment(AppModel.self) var model
    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 8) {
                Text(L("LIBRARY", "THƯ VIỆN")).font(Theme.body(11, weight: .heavy)).foregroundStyle(Theme.muted)
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 6) { ForEach(model.show.media) { m in LibraryChip(item: m) } }
                }
                if model.mode == .edit {
                    Menu(L("+ Add file/PDF", "+ Thêm file/PDF")) {
                        Button(L("Add files (copy into show)", "Thêm file (chép vào show)")) { model.importPanel(into: nil, link: false) }
                        Button(L("Link original files (no copy)", "Liên kết file gốc (không chép)")) { model.importPanel(into: nil, link: true) }
                    }.menuStyle(.borderlessButton).fixedSize()
                }
            }
            if let pb = model.playback { AudioBar(pb: pb) }
        }
        .panel()
    }
}

struct AudioBar: View {
    @Bindable var pb: Playback
    var body: some View {
        HStack(spacing: 14) {
            HStack(spacing: 6) {
                Image(systemName: pb.allMuted ? "speaker.slash.fill" : "film").foregroundStyle(pb.allMuted ? Theme.coral : Theme.text)
                Text("Video").font(Theme.body(12, weight: .bold))
                Slider(value: $pb.videoVolume, in: 0...1).frame(width: 110)
                Text("\(Int((pb.videoVolume * 100).rounded()))%").font(Theme.body(11)).monospacedDigit().frame(width: 34)
            }
            HStack(spacing: 6) {
                Image(systemName: "music.note").foregroundStyle(Theme.yellow)
                Text(L("Music", "Nhạc nền")).font(Theme.body(12, weight: .bold))
                Slider(value: $pb.musicVolume, in: 0...1).frame(width: 110)
                Text("\(Int((pb.musicVolume * 100).rounded()))%").font(Theme.body(11)).monospacedDigit().frame(width: 34)
                Button { pb.music.playPause() } label: { Image(systemName: pb.music.isPlaying ? "pause.fill" : "play.fill") }.buttonStyle(PressableStyle()).help("N")
                Button { pb.music.nextTrack() } label: { Image(systemName: "forward.end.fill") }.buttonStyle(PressableStyle())
                Text(pb.music.nowPlaying.map { name in "\(name) · \(sectionName(pb.music.nowSection))" } ?? "—")
                    .font(Theme.body(11)).foregroundStyle(Theme.muted).lineLimit(1).frame(maxWidth: 200, alignment: .leading)
            }
            Spacer()
            DevicePicker(label: "Video →", uid: $pb.videoDeviceUID, devices: pb.devices.outputs)
            DevicePicker(label: L("Music →", "Nhạc →"), uid: $pb.musicDeviceUID, devices: pb.devices.outputs)
            Menu(L("Test tone", "Thử tiếng")) {
                Button(L("Video path", "Đường video")) { MusicPlayer.testTone(deviceUID: pb.videoDeviceUID) }
                Button(L("Music path", "Đường nhạc nền")) { MusicPlayer.testTone(deviceUID: pb.musicDeviceUID) }
            }.menuStyle(.borderlessButton).fixedSize()
        }
        .overlay(alignment: .top) {
            if !pb.lostDevices.isEmpty {
                Text(L("⚠︎ AUDIO DEVICE LOST: ", "⚠︎ MẤT THIẾT BỊ ÂM THANH: ") + pb.lostDevices.joined(separator: ", ") + L(" — that path is muted", " — đã tắt tiếng đường này"))
                    .font(Theme.body(13, weight: .heavy)).foregroundStyle(.white)
                    .padding(.horizontal, 14).padding(.vertical, 8)
                    .background(RoundedRectangle(cornerRadius: 8).fill(Theme.coral))
                    .offset(y: -44)
            }
        }
    }

    func sectionName(_ id: UUID?) -> String {
        guard let id, let m = pb.model, let (t, i) = m.locate(section: id) else { return "" }
        return m.show.tabs[t].sections[i].name
    }
}

struct DevicePicker: View {
    let label: String
    @Binding var uid: String?
    let devices: [AudioDevice]
    var body: some View {
        let cur = devices.first { $0.uid == uid }
        Menu {
            ForEach(devices) { d in
                Button((d.isDisplayAudio ? "📺 " : "") + d.name + (d.uid == uid ? "  ✓" : "")) { uid = d.uid; MusicPlayer.testTone(deviceUID: d.uid) }   // audible confirmation on the new path
            }
        } label: {
            HStack(spacing: 4) {
                Circle().fill(cur == nil ? Theme.coral : (cur!.isDisplayAudio ? Theme.yellow : Theme.green)).frame(width: 7, height: 7)
                Text("\(label) \(cur?.name ?? L("none", "chưa có"))").font(Theme.body(11, weight: .semibold)).lineLimit(1)
            }
        }
        .menuStyle(.borderlessButton).fixedSize()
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
        .background(RoundedRectangle(cornerRadius: 6).fill(Theme.panelHi))
        .onDrag { NSItemProvider(object: "media:\(item.id.uuidString)" as NSString) }
        .contextMenu {
            if model.mode == .edit {
                Button(L("Delete from show", "Xoá khỏi show"), role: .destructive) { model.deleteMedia(item.id) }
            }
        }
        .help(L("Drag into a section (or a music lane)", "Kéo vào một phần (hoặc dòng nhạc nền)"))
    }
}
