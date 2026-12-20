import SwiftUI
import AppKit

struct LayerView: NSViewRepresentable {
    let layer: CALayer
    func makeNSView(context: Context) -> NSView {
        let v = NSView(); v.wantsLayer = true
        v.layer?.backgroundColor = NSColor.black.cgColor
        layer.removeFromSuperlayer()
        layer.frame = v.bounds
        layer.autoresizingMask = [.layerWidthSizable, .layerHeightSizable]
        v.layer?.addSublayer(layer)
        return v
    }
    func updateNSView(_ v: NSView, context: Context) {}
}

func mmss(_ t: Double) -> String {
    guard t.isFinite, t >= 0 else { return "0:00" }
    let s = Int(t.rounded(.down)); return String(format: "%d:%02d", s / 60, s % 60)
}

struct LivePanel: View {
    @Environment(AppModel.self) var model

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text(L("ON AIR", "ĐANG CHIẾU")).font(Theme.body(12, weight: .heavy)).foregroundStyle(Theme.muted)
                Spacer()
                if let pb = model.playback {
                    OutputBadge(pb: pb)
                }
            }
            .frame(height: Theme.headerRowHeight)
            if let pb = model.playback {
                LayerView(layer: pb.engine.previewRoot)
                    .aspectRatio(16 / 9, contentMode: .fit)
                    .clipShape(RoundedRectangle(cornerRadius: 8))
                    .overlay(RoundedRectangle(cornerRadius: 8).stroke(pb.transport.live != nil ? Theme.orange : Theme.panelHi, lineWidth: 2))
                LiveControls(pb: pb)
            }
            ScrollView {
                VStack(alignment: .leading, spacing: 10) {
                    if let pb = model.playback { EmergencyBox(pb: pb) }
                    if model.mode == .edit, let ref = model.selectedBlock { InspectorView(ref: ref) }
                }
            }
        }
    }
}

struct OutputBadge: View {
    @Bindable var pb: Playback
    var body: some View {
        Menu {
            ForEach(OutputWindowController.externalScreens, id: \.self) { s in
                Button(s.localizedName) { pb.output.choose(screen: s) }
            }
            Divider()
            Toggle(L("Windowed output (one-screen rehearsal)", "Màn chiếu dạng cửa sổ (thử trên 1 màn)"), isOn: Binding(get: { pb.output.forceWindowed }, set: { pb.output.forceWindowed = $0 }))
        } label: {
            HStack(spacing: 6) {
                Circle().fill(pb.outputName != nil ? Theme.green : Theme.yellow).frame(width: 8, height: 8)
                Text(pb.outputName.map { L("Output: ", "Màn ra: ") + $0 } ?? (pb.outputWindowed ? L("Output: test window", "Màn ra: cửa sổ thử") : L("No output display", "Chưa có màn chiếu")))
                    .font(Theme.body(12, weight: .semibold))
            }
        }
        .menuStyle(.borderlessButton).fixedSize()
    }
}

struct LiveControls: View {
    @Bindable var pb: Playback
    var body: some View {
        let _ = pb.tick
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text(pb.liveTitle).font(Theme.body(13, weight: .bold)).lineLimit(1)
                Spacer()
                if pb.duration > 0 { Text("\(mmss(pb.position)) / \(mmss(pb.duration))").font(Theme.body(12)).monospacedDigit().foregroundStyle(Theme.muted) }
            }
            Button { pb.go() } label: {
                HStack(spacing: 12) {
                    VStack(alignment: .leading, spacing: 0) {
                        Text("GO").font(Theme.display(30, weight: .heavy))
                        Text("Space").font(Theme.body(11)).opacity(0.7)
                    }
                    NextThumb(pb: pb)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(L("NEXT", "KẾ TIẾP")).font(Theme.body(10, weight: .heavy)).opacity(0.75)
                        Text(pb.nextTitle).font(Theme.body(13, weight: .bold)).lineLimit(2)
                    }
                    Spacer(minLength: 4)
                    if let r = pb.remaining {
                        VStack(alignment: .trailing, spacing: 0) {
                            Text(L("left", "còn")).font(Theme.body(10)).opacity(0.75)
                            Text(mmss(r)).font(Theme.body(17, weight: .heavy)).monospacedDigit()
                        }
                    }
                }
                .foregroundStyle(.white)
                .padding(.horizontal, 16).frame(maxWidth: .infinity, minHeight: 84, maxHeight: 84)
                .background(RoundedRectangle(cornerRadius: 10).fill(Theme.blue))
                .contentShape(RoundedRectangle(cornerRadius: 10))
            }
            .buttonStyle(PressableStyle())
            HStack(spacing: 6) {
                Button(L("◀ Back", "◀ Lùi")) { pb.back() }.buttonStyle(PillButton())
                Spacer()
                Button("▲") { pb.moveNext(-1) }.buttonStyle(PillButton()).help(L("Move NEXT up (↑)", "Dời KẾ TIẾP lên (↑)"))
                Button("▼") { pb.moveNext(1) }.buttonStyle(PillButton()).help(L("Move NEXT down (↓)", "Dời KẾ TIẾP xuống (↓)"))
            }
        }
    }
}

struct EmergencyBox: View {
    @Bindable var pb: Playback
    var body: some View {
        let _ = pb.tick
        VStack(alignment: .leading, spacing: 8) {
            Text(L("EMERGENCY", "KHẨN CẤP")).font(Theme.body(11, weight: .heavy)).foregroundStyle(Theme.coral)
            LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible()), GridItem(.flexible())], spacing: 6) {
                EmergencyButton(title: L("Blackout", "Màn đen"), key: "B", icon: "rectangle.fill", on: pb.transport.blackout) { pb.toggleBlackout() }
                EmergencyButton(title: L("Logo", "Logo"), key: "L", icon: "seal.fill", on: pb.transport.logo) { pb.toggleLogo() }
                EmergencyButton(title: L("Backup bg", "Nền dự phòng"), key: nil, icon: "photo.on.rectangle", on: pb.transport.live != nil && pb.transport.live == pb.model?.show.emergencyCue) { pb.emergencyBackground() }
                EmergencyButton(title: pb.allMuted ? L("Unmute", "Mở tiếng") : L("Mute all", "Tắt hết tiếng"), key: L("hold M", "giữ M"), icon: "speaker.slash.fill", on: pb.allMuted) { pb.toggleMuteAll() }
                EmergencyButton(title: L("Stop music", "Dừng nhạc"), key: nil, icon: "music.note", on: false) { pb.stopMusicNow() }
                EmergencyButton(title: pb.videoPaused ? L("Continue", "Tiếp tục") : L("Freeze", "Dừng hình"), key: nil, icon: pb.videoPaused ? "play.fill" : "pause.fill", on: pb.videoPaused) { pb.togglePauseVideo() }
            }
        }
        .padding(10)
        .background(RoundedRectangle(cornerRadius: Theme.radiusPanel).fill(Theme.coral.opacity(0.08)))
    }
}

struct EmergencyButton: View {
    let title: String
    let key: String?
    let icon: String
    let on: Bool
    let action: () -> Void
    var body: some View {
        Button(action: action) {
            VStack(spacing: 3) {
                Image(systemName: icon).font(.system(size: 15, weight: .bold))
                Text(title).font(Theme.body(11, weight: .bold)).lineLimit(1).minimumScaleFactor(0.8)
                if let key { Text(key).font(Theme.body(9)).opacity(0.6) }
            }
            .frame(maxWidth: .infinity, minHeight: 58)
            .foregroundStyle(.white)
            .background(RoundedRectangle(cornerRadius: 8).fill(on ? Theme.coral : Theme.panelHi))
            .contentShape(RoundedRectangle(cornerRadius: 8))
        }
        .buttonStyle(PressableStyle())
    }
}

struct NextThumb: View {
    @Bindable var pb: Playback
    var body: some View {
        let media = pb.transport.next.flatMap { pb.model?.show.block($0)?.cells.first?.media }
        Group {
            if let m = media, let img = pb.model?.thumb(m) {
                Image(nsImage: img).resizable().aspectRatio(contentMode: .fill)
            } else {
                Rectangle().fill(Color.black.opacity(0.3)).overlay(Image(systemName: "forward.end").foregroundStyle(.white.opacity(0.6)))
            }
        }
        .frame(width: 96, height: 54).clipShape(RoundedRectangle(cornerRadius: 6))
        .overlay(RoundedRectangle(cornerRadius: 6).stroke(.white.opacity(0.5), lineWidth: 1))
    }
}
