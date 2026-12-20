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
                    Text(block.isGroup ? L("Group of \(block.cells.count)", "Cụm \(block.cells.count) ô") : (model.show.item(block.cells.first?.media ?? UUID())?.name ?? L("Cell", "Ô")))
                        .font(Theme.display(16)).lineLimit(1)
                    Spacer()
                    if block.isGroup { Button(L("Ungroup", "Tách cụm")) { model.ungroup(ref) }.buttonStyle(PillButton()) }
                }
                row(L("Play mode", "Kiểu chạy")) {
                    Picker("", selection: bind(\.playMode)) {
                        Text(L("Loop", "Lặp")).tag(PlayMode.loop); Text(L("Once", "1 lần")).tag(PlayMode.once)
                        if isImage { Text(L("Hold (manual advance)", "Dừng (bấm mới chuyển)")).tag(PlayMode.hold) }
                    }.labelsHidden()
                }
                row(L("Transition", "Chuyển cảnh")) {
                    Picker("", selection: bind(\.transition)) {
                        Text(L("Crossfade", "Mờ chồng")).tag(TransitionKind.crossfade); Text(L("Fade through black", "Mờ qua đen")).tag(TransitionKind.fadeThroughBlack); Text(L("Cut", "Cắt")).tag(TransitionKind.cut)
                    }.labelsHidden()
                }
                row(L("Duration", "Thời gian")) {
                    Slider(value: bind(\.transitionSeconds), in: 0.2...5, step: 0.1)
                    Text(String(format: "%.1f s", block.settings.transitionSeconds)).monospacedDigit().frame(width: 44)
                }
                if block.settings.playMode == .once {
                    row(L("When done", "Chạy xong")) {
                        Picker("", selection: bind(\.endAction)) {
                            Text(L("Hold last frame", "Đứng ở khung cuối")).tag(EndAction.holdLastFrame); Text(L("Go to next cue", "Sang cue kế")).tag(EndAction.next)
                            Text(L("Return to previous loop", "Quay lại vòng lặp trước")).tag(EndAction.returnToLoop); Text(L("Blackout", "Màn đen")).tag(EndAction.black); Text(L("Logo", "Logo")).tag(EndAction.logo)
                        }.labelsHidden()
                    }
                }
                if isImage && block.settings.playMode != .hold {
                    row(L("Per image", "Mỗi hình")) {
                        Slider(value: bind(\.imageSeconds), in: 1...60, step: 1)
                        Text("\(Int(block.settings.imageSeconds)) s").monospacedDigit().frame(width: 44)
                    }
                }
                row(L("Music", "Nhạc nền")) {
                    Picker("", selection: bind(\.music)) {
                        Text(L("Keep", "Giữ nguyên")).tag(MusicDuck.keep); Text(L("Lower", "Hạ nhỏ")).tag(MusicDuck.lower); Text(L("Fade out", "Tắt dần")).tag(MusicDuck.off)
                    }.pickerStyle(.segmented).labelsHidden()
                }
                if !isImage {
                    Text(L("Per-cell audio", "Âm thanh từng ô")).font(Theme.body(12, weight: .bold)).foregroundStyle(Theme.muted)
                    ForEach(block.cells) { c in
                        HStack {
                            Text(model.show.item(c.media)?.name ?? "?").lineLimit(1).frame(width: 90, alignment: .leading)
                            Button { model.setCellAudio(c.id, muted: !c.muted) } label: {
                                Image(systemName: c.muted ? "speaker.slash.fill" : "speaker.wave.2.fill")
                            }.buttonStyle(PressableStyle()).foregroundStyle(c.muted ? Theme.coral : Theme.text)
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
        // The block can vanish under the view (script rewritten on disk / by an agent): fall back instead of crashing.
        Binding(get: { (model.show.block(ref)?.settings ?? CueSettings(playMode: .once))[keyPath: kp] },
                set: { v in model.updateBlock(ref) { $0.settings[keyPath: kp] = v } })
    }

    private func row<C: View>(_ label: String, @ViewBuilder _ c: () -> C) -> some View {
        HStack { Text(label).foregroundStyle(Theme.muted).frame(width: 80, alignment: .leading); c() }
    }
}
