import SwiftUI

struct InspectorView: View {
    @Environment(AppModel.self) var model
    let ref: CueRef

    var body: some View {
        if let block = model.show.block(ref) {
            let kinds = model.show.kinds(of: block)
            let isImage = kinds.allSatisfy { $0 == .image }
            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    Text(block.isGroup ? "Cụm \(block.cells.count) ô" : (model.show.item(block.cells.first?.media ?? UUID())?.name ?? "Ô"))
                        .font(Theme.display(16)).lineLimit(1)
                    Spacer()
                    if block.isGroup { Button("Tách cụm") { model.ungroup(ref) }.buttonStyle(PillButton()) }
                }
                row("Kiểu chạy") {
                    Picker("", selection: bind(\.playMode)) {
                        Text("Lặp").tag(PlayMode.loop); Text("1 lần").tag(PlayMode.once)
                        if isImage { Text("Dừng (bấm mới chuyển)").tag(PlayMode.hold) }
                    }.labelsHidden()
                }
                row("Chuyển cảnh") {
                    Picker("", selection: bind(\.transition)) {
                        Text("Mờ chồng").tag(TransitionKind.crossfade); Text("Mờ qua đen").tag(TransitionKind.fadeThroughBlack); Text("Cắt").tag(TransitionKind.cut)
                    }.labelsHidden()
                }
                row("Thời gian") {
                    Slider(value: bind(\.transitionSeconds), in: 0.2...5, step: 0.1)
                    Text(String(format: "%.1f s", block.settings.transitionSeconds)).monospacedDigit().frame(width: 44)
                }
                if block.settings.playMode == .once {
                    row("Chạy xong") {
                        Picker("", selection: bind(\.endAction)) {
                            Text("Đứng ở khung cuối").tag(EndAction.holdLastFrame); Text("Sang cue kế").tag(EndAction.next)
                            Text("Quay lại vòng lặp trước").tag(EndAction.returnToLoop); Text("Màn đen").tag(EndAction.black); Text("Logo").tag(EndAction.logo)
                        }.labelsHidden()
                    }
                }
                if isImage && block.settings.playMode != .hold {
                    row("Mỗi hình") {
                        Slider(value: bind(\.imageSeconds), in: 1...60, step: 1)
                        Text("\(Int(block.settings.imageSeconds)) s").monospacedDigit().frame(width: 44)
                    }
                }
                row("Nhạc nền") {
                    Picker("", selection: bind(\.music)) {
                        Text("Giữ nguyên").tag(MusicDuck.keep); Text("Hạ nhỏ").tag(MusicDuck.lower); Text("Tắt dần").tag(MusicDuck.off)
                    }.pickerStyle(.segmented).labelsHidden()
                }
                if !isImage {
                    Text("Âm thanh từng ô").font(Theme.body(12, weight: .bold)).foregroundStyle(Theme.muted)
                    ForEach(block.cells) { c in
                        HStack {
                            Text(model.show.item(c.media)?.name ?? "?").lineLimit(1).frame(width: 90, alignment: .leading)
                            Button { model.setCellAudio(c.id, muted: !c.muted) } label: {
                                Image(systemName: c.muted ? "speaker.slash.fill" : "speaker.wave.2.fill")
                            }.buttonStyle(.plain).foregroundStyle(c.muted ? Theme.coral : Theme.text)
                            Slider(value: Binding(get: { c.volume }, set: { model.setCellAudio(c.id, volume: $0) }), in: 0...1)
                            Text("\(Int((c.volume * 100).rounded()))%").monospacedDigit().frame(width: 36)
                        }
                    }
                }
            }
            .font(Theme.body(12))
            .panel()
        }
    }

    private func bind<T>(_ kp: WritableKeyPath<CueSettings, T>) -> Binding<T> {
        Binding(get: { model.show.block(ref)!.settings[keyPath: kp] },
                set: { v in model.updateBlock(ref) { $0.settings[keyPath: kp] = v } })
    }

    private func row<C: View>(_ label: String, @ViewBuilder _ c: () -> C) -> some View {
        HStack { Text(label).foregroundStyle(Theme.muted).frame(width: 80, alignment: .leading); c() }
    }
}
