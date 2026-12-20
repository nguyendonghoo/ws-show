import AppKit

/// Central keyboard handling for the console window. Ignored while typing in a text field.
@MainActor
final class Keyboard {
    private var monitor: Any?
    private var muteHold: Timer?
    weak var model: AppModel?

    init(model: AppModel) {
        self.model = model
        monitor = NSEvent.addLocalMonitorForEvents(matching: [.keyDown, .keyUp]) { [weak self] e in
            MainActor.assumeIsolated { self?.handle(e) ?? e }
        }
    }

    private func handle(_ e: NSEvent) -> NSEvent? {
        guard let model, let pb = model.playback else { return e }
        if let r = e.window?.firstResponder, r is NSText { return e }          // typing a name
        let mods = e.modifierFlags.intersection([.command, .control, .option])
        if e.type == .keyUp {
            if e.charactersIgnoringModifiers?.lowercased() == "m" { muteHold?.invalidate(); muteHold = nil }
            return e
        }
        if mods.contains(.command) {
            let k = e.charactersIgnoringModifiers?.lowercased()
            if model.mode == .live, k == "q" || k == "w" || k == "h" {
                if confirm(L("Show is live — really quit / hide?", "Đang diễn — thoát / ẩn thật?")) { return e }
                return nil
            }
            return e
        }
        guard mods.isEmpty, !e.isARepeat else { return nil }   // holding a key must never step through cues
        switch e.keyCode {
        case 49, 124: pb.go(); return nil                  // space, →
        case 123: pb.back(); return nil                     // ←
        case 126: pb.moveNext(-1); return nil               // ↑
        case 125: pb.moveNext(1); return nil                // ↓
        default: break
        }
        switch e.charactersIgnoringModifiers?.lowercased() {
        case "b": pb.toggleBlackout(); return nil
        case "l": pb.toggleLogo(); return nil
        case "n":
            if pb.music.nowSection != nil { pb.music.playPause() }
            return nil
        case "m":
            muteHold?.invalidate()
            muteHold = Timer.scheduledTimer(withTimeInterval: 1, repeats: false) { _ in MainActor.assumeIsolated { pb.toggleMuteAll() } }
            return nil
        case let c? where c.count == 1 && "123456789".contains(c):
            pb.jumpToSection(Int(c)! - 1); return nil
        default: return e
        }
    }

    func confirm(_ text: String) -> Bool {
        let a = NSAlert()
        a.messageText = text
        a.addButton(withTitle: L("Cancel", "Huỷ"))
        a.addButton(withTitle: L("Quit", "Thoát"))
        return a.runModal() == .alertSecondButtonReturn
    }
}
