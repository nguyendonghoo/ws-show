import SwiftUI
import UniformTypeIdentifiers

struct ScriptPanel: View {
    @Environment(AppModel.self) var model

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            TabBar()
            if let tab = model.currentTab {
                ScrollView {
                    VStack(alignment: .leading, spacing: 14) {
                        ForEach(Array(tab.sections.enumerated()), id: \.element.id) { i, sec in
                            SectionView(tabID: tab.id, section: sec, index: i)
                        }
                        if model.mode == .edit {
                            Button(L("+ Add section", "+ Thêm phần")) { model.addSection(to: tab.id) }.buttonStyle(PillButton())
                        }
                    }
                    .padding(.bottom, 40)
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
            }
        }
    }
}

struct TabBar: View {
    @Environment(AppModel.self) var model
    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 6) {
                ForEach(model.show.tabs) { tab in
                    TabChip(tab: tab, selected: tab.id == model.currentTab?.id, hasLive: model.liveRef?.tab == tab.id)
                }
                if model.mode == .edit {
                    Button { model.addTab() } label: { Image(systemName: "plus") }.buttonStyle(PillButton()).help(L("Add tab", "Thêm tab"))
                }
            }
        }
        .frame(height: Theme.headerRowHeight)
    }
}

struct TabChip: View {
    @Environment(AppModel.self) var model
    let tab: ScriptTab
    let selected: Bool
    let hasLive: Bool
    @State private var name = ""
    var body: some View {
        HStack(spacing: 6) {
            if hasLive { Circle().fill(Theme.orange).frame(width: 8, height: 8) }
            if model.renaming == tab.id {
                TextField(L("Tab name", "Tên tab"), text: $name, onCommit: { model.renameTab(tab.id, name); model.renaming = nil })
                    .textFieldStyle(.plain).frame(width: 140).onAppear { name = tab.name }
            } else {
                Text(tab.name).font(Theme.display(15, weight: selected ? .bold : .medium))
            }
        }
        .foregroundStyle(selected ? Color.white : Theme.muted)
        .padding(.horizontal, 14).padding(.vertical, 8)
        .background(RoundedRectangle(cornerRadius: 10).fill(selected ? Theme.panelHi : Color.clear))
        .contentShape(Rectangle())
        .onTapGesture(count: 2) { if model.mode == .edit { model.renaming = tab.id } }
        .onTapGesture { model.viewTab = tab.id; model.playback?.selectTab(tab.id) }
        .contextMenu {
            if model.mode == .edit {
                Button(L("Rename", "Đổi tên")) { model.renaming = tab.id }
                Button(L("Move left", "Dời sang trái")) { model.moveTab(tab.id, by: -1) }
                Button(L("Move right", "Dời sang phải")) { model.moveTab(tab.id, by: 1) }
                Divider()
                Button(L("Delete tab", "Xoá tab"), role: .destructive) { model.deleteTab(tab.id) }
            }
        }
    }
}

struct SectionView: View {
    @Environment(AppModel.self) var model
    let tabID: UUID
    let section: Section
    let index: Int
    @State private var name = ""
    @State private var targeted = false

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) {
                Button { model.toggleCollapse(section.id) } label: {
                    Image(systemName: section.collapsed ? "chevron.right" : "chevron.down").frame(width: 14)
                }.buttonStyle(PressableStyle()).foregroundStyle(Theme.muted)
                Text("\(index + 1)").font(Theme.display(13, weight: .heavy)).foregroundStyle(Theme.muted)
                if model.renaming == section.id {
                    TextField(L("Section name", "Tên phần"), text: $name, onCommit: { model.renameSection(section.id, name); model.renaming = nil })
                        .textFieldStyle(.plain).font(Theme.display(18)).onAppear { name = section.name }
                } else {
                    Text(section.name).font(Theme.display(18)).foregroundStyle(Theme.text)
                        .onTapGesture(count: 2) { if model.mode == .edit { model.renaming = section.id } }
                }
                if !section.blocks.isEmpty {
                    Button { model.playback?.fireSection(section, tab: tabID) } label: {
                        Label(L("Play section", "Chạy phần"), systemImage: "play.fill").font(Theme.body(12, weight: .bold))
                            .padding(.horizontal, 10).padding(.vertical, 5)
                            .background(Capsule().fill(Theme.green.opacity(0.85))).contentShape(Capsule())
                    }.buttonStyle(PressableStyle()).help(L("Play from the start of this section", "Chạy từ đầu phần này"))
                }
                Spacer()
                if model.mode == .edit {
                    Menu {
                        Button(L("Rename", "Đổi tên")) { model.renaming = section.id }
                        Button(section.music == nil ? L("Add music lane", "Thêm dòng nhạc nền") : L("Remove music lane", "Bỏ dòng nhạc nền")) {
                            model.setLane(section.id, section.music == nil ? MusicLane(tracks: []) : nil)
                        }
                        Button(L("Move up", "Dời lên")) { model.moveSection(section.id, by: -1) }
                        Button(L("Move down", "Dời xuống")) { model.moveSection(section.id, by: 1) }
                        Divider()
                        Button(L("Delete section", "Xoá phần"), role: .destructive) { model.deleteSection(section.id) }
                    } label: { Image(systemName: "ellipsis.circle") }
                    .menuStyle(.borderlessButton).frame(width: 28)
                }
            }
            if !section.collapsed {
                FlowLayout(spacing: 10) {
                    ForEach(section.blocks) { b in BlockView(ref: CueRef(tab: tabID, block: b.id), block: b) }
                    if section.blocks.isEmpty {
                        Text(model.mode == .edit ? L("Drop video / images / PDF here", "Kéo video / hình / PDF vào đây") : L("(empty)", "(trống)"))
                            .font(Theme.body(13)).foregroundStyle(Theme.muted)
                            .frame(width: 260, height: 68)
                            .background(RoundedRectangle(cornerRadius: 8).strokeBorder(Theme.muted.opacity(0.4), style: StrokeStyle(lineWidth: 1, dash: [5])))
                    }
                }
                MusicLaneView(section: section)
            }
        }
        .padding(12)
        .background(RoundedRectangle(cornerRadius: Theme.radiusSection).fill(targeted ? Theme.blue.opacity(0.18) : Theme.panel))
        .onDrop(of: [.fileURL, .plainText], isTargeted: $targeted) { providers in
            guard model.mode == .edit else { return false }
            handleDrop(providers, model: model, section: section.id)
            return true
        }
    }
}

@MainActor
func handleDrop(_ providers: [NSItemProvider], model: AppModel, section: UUID, lane: Bool = false) {
    for p in providers {
        if p.hasItemConformingToTypeIdentifier(UTType.fileURL.identifier) {
            _ = p.loadObject(ofClass: URL.self) { url, _ in
                guard let url else { return }
                Task { @MainActor in model.importURLs([url], into: section) }
            }
        } else {
            _ = p.loadObject(ofClass: NSString.self) { s, _ in
                guard let str = s as? String else { return }
                Task { @MainActor in
                    if str.hasPrefix("cell:"), let id = UUID(uuidString: String(str.dropFirst(5))) {
                        let n = model.locate(section: section).map { model.show.tabs[$0.0].sections[$0.1].blocks.count } ?? 0
                        model.moveCell(id, toSection: section, index: n)
                    } else if str.hasPrefix("media:"), let id = UUID(uuidString: String(str.dropFirst(6))) {
                        if model.kind(id) == .audio { model.addTracks([id], toLaneOf: section) }
                        else { model.addItems([id], to: section) }
                    }
                }
            }
        }
    }
}

struct BlockView: View {
    @Environment(AppModel.self) var model
    let ref: CueRef
    let block: Block

    var isLive: Bool { model.liveRef == ref }
    var isNext: Bool { model.nextRef == ref }
    var isSelected: Bool { model.selectedBlock == ref }

    var badge: String {
        switch block.settings.playMode { case .loop: L("LOOP", "LẶP"); case .once: L("ONCE", "1 LẦN"); case .hold: L("HOLD", "DỪNG") }
    }
    var accent: Color { isLive ? Theme.orange : (isNext ? Theme.blue : (isSelected ? Theme.peach : Color.white.opacity(block.isGroup ? 0.35 : 0))) }

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 6) {
                Text(badge).font(Theme.body(10, weight: .heavy)).fixedSize()
                    .padding(.horizontal, 6).padding(.vertical, 2)
                    .background(Capsule().fill(isLive ? Theme.orange : (isNext ? Theme.blue : Theme.panelHi)))
                if isLive { Text("LIVE").font(Theme.body(10, weight: .heavy)).foregroundStyle(Theme.orange).fixedSize() }
                else if isNext { Text(L("NEXT", "KẾ TIẾP")).font(Theme.body(10, weight: .heavy)).foregroundStyle(Color.white).fixedSize() }
            }
            .fixedSize()
            .padding(.trailing, model.mode == .edit ? 36 : 0)
            .frame(minHeight: model.mode == .edit ? 30 : 0)
            FlowLayout(spacing: 6) {
                ForEach(Array(block.cells.enumerated()), id: \.element.id) { i, c in
                    CellView(cell: c, ref: ref, index: i, live: isLive)
                }
            }
        }
        .padding(8)
        .overlay(alignment: .topTrailing) {
            if model.mode == .edit {
                Button { model.fire(ref) } label: {
                    Image(systemName: "play.fill").font(.system(size: 13, weight: .bold)).foregroundStyle(.white)
                        .frame(width: 30, height: 30).background(Circle().fill(Theme.green)).contentShape(Circle())
                }
                .buttonStyle(PressableStyle()).help(L("Play live on output", "Chạy thật lên màn chiếu")).padding(6)
            }
        }
        .background(RoundedRectangle(cornerRadius: Theme.radiusBlock).fill(Color(hex: 0x16181c)))
        .overlay(RoundedRectangle(cornerRadius: Theme.radiusBlock).stroke(accent, lineWidth: (isLive || isNext) ? 3 : 1.5))
        .background(RoundedRectangle(cornerRadius: Theme.radiusBlock).fill(isLive ? Theme.orange : (isNext ? Theme.blue : .clear)).offset(x: 6, y: 6))
        .overlay(alignment: .bottomTrailing) {
            if model.show.emergencyCue == ref {
                Text(L("BACKUP", "DỰ PHÒNG")).font(Theme.body(9, weight: .heavy)).padding(.horizontal, 5).padding(.vertical, 2)
                    .background(Capsule().fill(Theme.coral)).padding(6)
            }
        }
        .contentShape(Rectangle())
        .contextMenu {
            Button(model.show.emergencyCue == ref ? L("Unset backup background", "Bỏ nền dự phòng") : L("Set as backup background", "Đặt làm nền dự phòng")) {
                model.setEmergency(model.show.emergencyCue == ref ? nil : ref)
            }
            if model.mode == .edit && block.isGroup { Button(L("Ungroup", "Tách cụm")) { model.ungroup(ref) } }
        }
        .onTapGesture {
            if model.mode == .live { model.fire(ref) } else { model.selectedBlock = ref }
        }
    }
}

struct CellView: View {
    @Environment(AppModel.self) var model
    let cell: Cell
    let ref: CueRef
    let index: Int
    let live: Bool
    @State private var showVolume = false

    var item: MediaItem? { model.show.item(cell.media) }
    var selected: Bool { model.selection.contains(cell.id) }

    var body: some View {
        VStack(alignment: .leading, spacing: 3) {
            ZStack(alignment: .bottomTrailing) {
                Group {
                    if let img = model.thumb(cell.media) { Image(nsImage: img).resizable().aspectRatio(contentMode: .fill) }
                    else { Rectangle().fill(Theme.panelHi).overlay(Image(systemName: item?.kind == .image ? "photo" : "film").foregroundStyle(Theme.muted)) }
                }
                .frame(width: 120, height: 68).clipped()
                .clipShape(RoundedRectangle(cornerRadius: 6))
                if item?.kind == .video {
                    Button { model.setCellAudio(cell.id, muted: !cell.muted) } label: {
                        HStack(spacing: 2) {
                            Image(systemName: cell.muted ? "speaker.slash.fill" : "speaker.wave.2.fill")
                            if !cell.muted { Text("\(Int((cell.volume * 100).rounded()))%") }
                        }
                        .font(Theme.body(10, weight: .bold))
                        .padding(.horizontal, 5).padding(.vertical, 2)
                        .background(Capsule().fill(cell.muted ? Theme.coral.opacity(0.85) : Color.black.opacity(0.65)))
                        .foregroundStyle(.white)
                    }
                    .buttonStyle(PressableStyle()).padding(4)
                    .help(L("Click: mute/unmute · Right-click: volume", "Bấm: bật/tắt tiếng gốc · Chuột phải: chỉnh âm lượng"))
                    .contextMenu { Button(L("Volume…", "Chỉnh âm lượng…")) { showVolume = true } }
                    .popover(isPresented: $showVolume) { CellVolumePopover(cellID: cell.id) }
                }
                if model.mode == .live, model.show.block(ref)?.isGroup == true,
                   !(live && model.playback?.cellProgress(ref)?.index == index) {
                    Image(systemName: "play.fill").font(.system(size: 10, weight: .bold)).foregroundStyle(.white)
                        .frame(width: 22, height: 22).background(Circle().fill(Theme.green.opacity(0.9)))
                        .padding(4).frame(width: 120, height: 68, alignment: .topLeading)
                        .allowsHitTesting(false)
                        .help(L("Click the clip to play from here", "Bấm vào clip để phát từ clip này"))
                }
                if live, let p = model.playback?.cellProgress(ref), p.index == index {
                    RoundedRectangle(cornerRadius: 6).stroke(Theme.orange, lineWidth: 3).frame(width: 120, height: 68)
                    if let f = p.fraction {
                        // playback timeline of this clip
                        ZStack(alignment: .leading) {
                            Rectangle().fill(Color.black.opacity(0.75))
                            Rectangle().fill(Color.white).frame(width: 120 * f)
                        }
                        .frame(width: 120, height: 7)
                        .frame(maxHeight: .infinity, alignment: .bottom)
                        .frame(width: 120, height: 68)
                        .clipShape(RoundedRectangle(cornerRadius: 6))
                    }
                }
            }
            .overlay(RoundedRectangle(cornerRadius: 6).stroke(model.problemMedia.contains(cell.media) ? Theme.coral : (selected ? Theme.peach : .clear), lineWidth: 2))
            Text(item?.name ?? "?").font(Theme.body(11)).foregroundStyle(Theme.muted).lineLimit(1).frame(width: 120, alignment: .leading)
        }
        .contentShape(Rectangle())
        .onTapGesture {
            if model.mode == .live {
                // in a group: play from this clip / open on this image
                if model.show.block(ref)?.isGroup == true { model.fireCell(ref, cell: index) } else { model.fire(ref) }
                return
            }
            let flags = NSEvent.modifierFlags
            if flags.contains(.command) || flags.contains(.shift) {
                if selected { model.selection.remove(cell.id) } else { model.selection.insert(cell.id) }
            } else { model.selection = [cell.id] }
            model.selectedBlock = ref
        }
        .onDrag { NSItemProvider(object: "cell:\(cell.id.uuidString)" as NSString) }
    }
}

struct CellVolumePopover: View {
    @Environment(AppModel.self) var model
    let cellID: UUID
    var body: some View {
        let c = model.cell(cellID)
        VStack(alignment: .leading, spacing: 10) {
            Toggle(L("Original sound", "Tiếng gốc"), isOn: Binding(get: { !(c?.muted ?? false) }, set: { model.setCellAudio(cellID, muted: !$0) }))
            HStack {
                Slider(value: Binding(get: { c?.volume ?? 1 }, set: { model.setCellAudio(cellID, volume: $0) }), in: 0...1)
                Text("\(Int(((c?.volume ?? 1) * 100).rounded()))%").monospacedDigit().frame(width: 44)
            }
        }
        .padding(14).frame(width: 260)
    }
}

struct MusicLaneView: View {
    @Environment(AppModel.self) var model
    let section: Section
    @State private var targeted = false

    var body: some View {
        if let lane = section.music {
            HStack(spacing: 10) {
                Image(systemName: "music.note").foregroundStyle(Theme.yellow)
                let playing = model.musicSectionID == section.id && (model.playback?.music.isPlaying ?? false)
                Button { model.playback?.toggleLane(section.id) } label: { Image(systemName: playing ? "pause.fill" : "play.fill") }
                    .buttonStyle(PressableStyle())
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 4) {
                        ForEach(Array(lane.tracks.enumerated()), id: \.offset) { i, t in
                            Text(model.show.item(t)?.name ?? "?").font(Theme.body(11, weight: .semibold))
                                .padding(.horizontal, 8).padding(.vertical, 3)
                                .background(Capsule().fill(Theme.panelHi))
                                .contextMenu {
                                    if model.mode == .edit {
                                        Button(L("Remove track", "Bỏ bài này")) { model.updateLane(section.id) { $0.tracks.remove(at: i) } }
                                    }
                                }
                        }
                        if lane.tracks.isEmpty {
                            Text(lane.stopOnEnter ? L("Stop music when entering this section", "Dừng nhạc khi vào phần này") : L("Drop music files here", "Kéo file nhạc vào đây"))
                                .font(Theme.body(11)).foregroundStyle(Theme.muted)
                        }
                    }
                }
                Spacer(minLength: 0)
                Picker("", selection: Binding(get: { lane.mode }, set: { v in model.updateLane(section.id) { $0.mode = v } })) {
                    Text(L("Once", "1 lần")).tag(LaneMode.once); Text(L("Loop", "Lặp")).tag(LaneMode.loop)
                }.pickerStyle(.segmented).frame(width: 110).labelsHidden()
                Button { model.updateLane(section.id) { $0.muted.toggle() } } label: {
                    Image(systemName: lane.muted ? "speaker.slash.fill" : "speaker.wave.2.fill")
                }.buttonStyle(PressableStyle()).foregroundStyle(lane.muted ? Theme.coral : Theme.text)
                Slider(value: Binding(get: { lane.volume }, set: { v in model.updateLane(section.id) { $0.volume = v } }), in: 0...1).frame(width: 90)
                Text("\(Int((lane.volume * 100).rounded()))%").font(Theme.body(11)).monospacedDigit().frame(width: 34)
                Button { model.playback?.music.nextTrack() } label: { Image(systemName: "forward.end.fill") }.buttonStyle(PressableStyle())
                Toggle(L("Auto", "Tự phát"), isOn: Binding(get: { lane.autoStart }, set: { v in model.updateLane(section.id) { $0.autoStart = v } }))
                    .toggleStyle(.switch).controlSize(.mini).font(Theme.body(11))
                    .help(L("Auto-play on section enter", "Tự phát khi vào phần"))
                if model.mode == .edit {
                    Menu { Toggle(L("Stop music on enter", "Dừng nhạc khi vào phần"), isOn: Binding(get: { lane.stopOnEnter }, set: { v in model.updateLane(section.id) { $0.stopOnEnter = v } })) }
                    label: { Image(systemName: "ellipsis") }.menuStyle(.borderlessButton).frame(width: 22)
                }
            }
            .font(Theme.body(12))
            .padding(.horizontal, 10).padding(.vertical, 6)
            .background(RoundedRectangle(cornerRadius: 10).fill(targeted ? Theme.yellow.opacity(0.2) : Theme.yellow.opacity(0.07)))
            .onDrop(of: [.fileURL, .plainText], isTargeted: $targeted) { providers in
                guard model.mode == .edit else { return false }
                handleDrop(providers, model: model, section: section.id, lane: true); return true
            }
        } else if model.mode == .edit {
            Button(L("+ Music", "+ Nhạc nền")) { model.setLane(section.id, MusicLane(tracks: [])) }
                .buttonStyle(PressableStyle()).font(Theme.body(12, weight: .semibold)).foregroundStyle(Theme.yellow.opacity(0.8))
        }
    }
}
