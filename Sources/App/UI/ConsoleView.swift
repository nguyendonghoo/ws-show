import SwiftUI

struct ConsoleView: View {
    @Environment(AppModel.self) var model
    var body: some View {
        ZStack {
            Theme.background.ignoresSafeArea()
            if model.hasShow {
                VStack(spacing: 12) {
                    HeaderBar()
                    HStack(alignment: .top, spacing: 14) {
                        ScriptPanel().frame(maxWidth: .infinity)
                        LivePanel().frame(width: 420)
                    }
                    BottomBar()
                }
                .padding(16)
            } else {
                WelcomeView()
            }
        }
        .foregroundStyle(Theme.text)
        .font(Theme.body(13))
        .alert(model.errorMessage ?? "", isPresented: Binding(get: { model.errorMessage != nil }, set: { if !$0 { model.errorMessage = nil } })) {
            Button("OK") { model.errorMessage = nil }
        }
    }
}

struct HeaderBar: View {
    @Environment(AppModel.self) var model
    @State private var showSettings = false
    var body: some View {
        @Bindable var m = model
        HStack(spacing: 16) {
            if let logo = Theme.logo { Image(nsImage: logo).resizable().aspectRatio(contentMode: .fit).frame(height: 28) }
            Text(model.show.name).font(Theme.display(20))
            Spacer()
            Picker("", selection: $m.mode) {
                Text("Chỉnh sửa").tag(Mode.edit)
                Text("● DIỄN").tag(Mode.live)
            }.pickerStyle(.segmented).frame(width: 220).labelsHidden()
            if model.mode == .edit && model.selection.count >= 2 {
                Button("Gom cụm") { model.groupSelection() }.buttonStyle(PillButton(color: Theme.blue, active: true))
            }
            if model.mode == .edit && !model.selection.isEmpty {
                Button("Xoá ô") { model.deleteSelection() }.buttonStyle(PillButton())
            }
            Button { showSettings = true } label: { Image(systemName: "gearshape") }
                .buttonStyle(PillButton())
                .popover(isPresented: $showSettings) { ShowSettingsView() }
        }
    }
}

struct ShowSettingsView: View {
    @Environment(AppModel.self) var model
    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Cài đặt show").font(Theme.display(16))
            Toggle("Tiếng gốc video mới: Bật", isOn: Binding(get: { !model.show.defaultCellMuted }, set: { v in model.commit { $0.defaultCellMuted = !v } }))
            HStack {
                Text("Âm lượng mặc định")
                Slider(value: Binding(get: { model.show.defaultCellVolume }, set: { v in model.commit { $0.defaultCellVolume = v } }), in: 0...1)
                Text("\(Int((model.show.defaultCellVolume * 100).rounded()))%").monospacedDigit().frame(width: 40)
            }
            Toggle("Màn đen thì tắt tiếng video", isOn: Binding(get: { model.show.blackoutMutesVideo }, set: { v in model.commit { $0.blackoutMutesVideo = v } }))
        }
        .padding(16).frame(width: 340)
    }
}

struct WelcomeView: View {
    @Environment(AppModel.self) var model
    var body: some View {
        VStack(spacing: 20) {
            if let logo = Theme.logo { Image(nsImage: logo).resizable().aspectRatio(contentMode: .fit).frame(height: 56) }
            Text("WS Show").font(Theme.display(48, weight: .heavy))
            Text("Điều khiển video sự kiện").font(Theme.body(16)).foregroundStyle(Theme.muted)
            HStack(spacing: 12) {
                Button("Tạo show mới") { model.newShow() }.buttonStyle(PillButton(color: Theme.blue, active: true))
                Button("Mở show…") { model.openShowPanel() }.buttonStyle(PillButton())
            }
        }
    }
}
