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
                    .overlay(alignment: .topTrailing) { LanguagePicker().padding(20) }
            }
        }
        .foregroundStyle(Theme.text)
        .font(Theme.body(13))
        .sheet(isPresented: Binding(get: { model.showPreflight }, set: { model.showPreflight = $0 })) { PreflightView().environment(model) }
        .overlay(alignment: .top) {
            if let r = model.resumeOffer, let pb = model.playback {
                HStack(spacing: 12) {
                    Text(L("The app stopped while playing: ", "Lần trước app tắt khi đang chạy: ") + pb.title(r.cue) + (r.position > 0 ? L(" at ", " từ ") + mmss(r.position) : "") + L(". Resume?", ". Chạy tiếp?"))
                        .font(Theme.body(14, weight: .bold))
                    Button(L("Resume", "Chạy tiếp")) { model.acceptResume() }.buttonStyle(PillButton(color: Theme.blue, active: true))
                    Button(L("Skip", "Bỏ qua")) { model.resumeOffer = nil; try? model.store?.saveLive(nil) }.buttonStyle(PillButton())
                }
                .padding(12).background(RoundedRectangle(cornerRadius: 10).fill(Theme.orange.opacity(0.95))).padding(.top, 150)
                .shadow(radius: 12)
            }
        }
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
                Text(L("Edit", "Chỉnh sửa")).tag(Mode.edit)
                Text(L("● LIVE", "● DIỄN")).tag(Mode.live)
            }.pickerStyle(.segmented).frame(width: 220).labelsHidden()
            if model.mode == .edit && model.selection.count >= 2 {
                Button(L("Group", "Gom cụm")) { model.groupSelection() }.buttonStyle(PillButton(color: Theme.blue, active: true))
            }
            if model.mode == .edit && !model.selection.isEmpty {
                Button(L("Delete cells", "Xoá ô")) { model.deleteSelection() }.buttonStyle(PillButton())
            }
            Button { model.showPreflight = true; model.runPreflight() } label: {
                HStack(spacing: 4) {
                    let errs = model.preflight.filter { $0.severity == .error }.count
                    let warns = model.preflight.filter { $0.severity == .warning }.count
                    Image(systemName: errs > 0 ? "xmark.octagon.fill" : (warns > 0 ? "exclamationmark.triangle.fill" : "checkmark.seal.fill"))
                        .foregroundStyle(errs > 0 ? Theme.coral : (warns > 0 ? Theme.yellow : Theme.green))
                    Text(L("Check", "Kiểm tra"))
                }
            }.buttonStyle(PillButton())
            LanguagePicker()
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
            Text(L("Show settings", "Cài đặt show")).font(Theme.display(16))
            Toggle(L("New video cells: sound on", "Tiếng gốc video mới: Bật"), isOn: Binding(get: { !model.show.defaultCellMuted }, set: { v in model.commit { $0.defaultCellMuted = !v } }))
            HStack {
                Text(L("Default volume", "Âm lượng mặc định"))
                Slider(value: Binding(get: { model.show.defaultCellVolume }, set: { v in model.commit { $0.defaultCellVolume = v } }), in: 0...1)
                Text("\(Int((model.show.defaultCellVolume * 100).rounded()))%").monospacedDigit().frame(width: 40)
            }
            Toggle(L("Blackout mutes video", "Màn đen thì tắt tiếng video"), isOn: Binding(get: { model.show.blackoutMutesVideo }, set: { v in model.commit { $0.blackoutMutesVideo = v } }))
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
            Text(L("Event video control", "Điều khiển video sự kiện")).font(Theme.body(16)).foregroundStyle(Theme.muted)
            HStack(spacing: 12) {
                Button(L("New show", "Tạo show mới")) { model.newShow() }.buttonStyle(PillButton(color: Theme.blue, active: true))
                Button(L("Open Show…", "Mở show…")) { model.openShowPanel() }.buttonStyle(PillButton())
            }
        }
    }
}

struct LanguagePicker: View {
    @Bindable var loc = Localizer.shared
    var body: some View {
        Picker("", selection: $loc.lang) {
            Text("EN").tag(Lang.en)
            Text("VI").tag(Lang.vi)
        }
        .pickerStyle(.segmented).labelsHidden().frame(width: 90)
        .help("Language / Ngôn ngữ")
    }
}
