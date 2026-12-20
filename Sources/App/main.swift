import AppKit
import SwiftUI

@main
struct WSShowMain {
    @MainActor static func main() {
        let app = NSApplication.shared
        let delegate = AppDelegate()
        app.delegate = delegate
        app.setActivationPolicy(.regular)
        app.run()
    }
}

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    var scenario: ScenarioRunner?
    var window: NSWindow!
    let model = AppModel()
    var keyboard: Keyboard?

    func applicationDidFinishLaunching(_ note: Notification) {
        Theme.registerFonts()
        buildMenu()
        model.onShowChanged = { [unowned self] in
            if let store = model.store, model.playback?.store !== store {
                model.playback?.shutdown()
                model.playback = Playback(model: model, store: store)
                model.playback?.output.fenceCursor = model.mode == .live
            }
            model.playback?.showChanged()
        }
        keyboard = Keyboard(model: model)
        NotificationCenter.default.addObserver(forName: .init("wsshow.langChanged"), object: nil, queue: .main) { [unowned self] _ in
            MainActor.assumeIsolated { buildMenu() }
        }
        window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 1440, height: 900),
                          styleMask: [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView],
                          backing: .buffered, defer: false)
        window.title = "WS Show"
        window.titlebarAppearsTransparent = true
        window.appearance = NSAppearance(named: .darkAqua)
        window.minSize = NSSize(width: 1100, height: 700)
        window.contentView = NSHostingView(rootView: ConsoleView().environment(model))
        window.setFrameAutosaveName("WSShowConsole")
        if !window.setFrameUsingName("WSShowConsole") { window.center() }
        window.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
        model.reopenLast()
        if ProcessInfo.processInfo.environment["WSSHOW_SCENARIO"] == "1" {
            let runner = ScenarioRunner(model: model)
            scenario = runner
            DispatchQueue.main.asyncAfter(deadline: .now() + 2) { runner.start() }
        }
        // Dev hook: `kill -USR1 <pid>` renders the app's own windows to build/snapshots/ (never the rest of the screen).
        signal(SIGUSR1, SIG_IGN)
        let src = DispatchSource.makeSignalSource(signal: SIGUSR1, queue: .main)
        src.setEventHandler { MainActor.assumeIsolated { AppDelegate.snapshot() } }
        src.resume()
        snapshotSource = src
        // Dev hook: `kill -USR2 <pid>` presses GO (for scripted checks without keyboard access).
        signal(SIGUSR2, SIG_IGN)
        let go = DispatchSource.makeSignalSource(signal: SIGUSR2, queue: .main)
        go.setEventHandler { [unowned self] in MainActor.assumeIsolated { self.model.playback?.go() } }
        go.resume()
        goSource = go
    }

    var goSource: DispatchSourceSignal?

    var snapshotSource: DispatchSourceSignal?

    static func snapshot() {
        let dir = Bundle.main.bundleURL.deletingLastPathComponent().appendingPathComponent("snapshots")
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        for (i, w) in NSApp.windows.enumerated() where w.isVisible {
            guard let v = w.contentView, let rep = v.bitmapImageRepForCachingDisplay(in: v.bounds) else { continue }
            v.cacheDisplay(in: v.bounds, to: rep)
            try? rep.representation(using: .png, properties: [:])?.write(to: dir.appendingPathComponent("window-\(i).png"))
        }
        // Status for scripted checks: window frames (top-left origin) + engine state.
        let primaryH = NSScreen.screens.first?.frame.maxY ?? 0
        var lines: [String] = []
        for w in NSApp.windows where w.isVisible {
            let f = w.frame
            lines.append("window \(w.title.isEmpty ? "untitled" : w.title)|\(Int(f.minX)),\(Int(primaryH - f.maxY)),\(Int(f.width)),\(Int(f.height))")
        }
        if let d = NSApp.delegate as? AppDelegate, let pb = d.model.playback, let cur = pb.engine.current {
            lines.append("live=\(pb.liveTitle) next=\(pb.nextTitle) blackout=\(pb.transport.blackout) music=\(pb.music.nowPlaying ?? "-") playing=\(pb.music.isPlaying)")
            if let p = cur.player { lines.append("tcs=\(p.timeControlStatus.rawValue) reason=\(p.reasonForWaitingToPlay?.rawValue ?? "-") item=\(p.currentItem?.status.rawValue ?? -1) err=\(p.currentItem?.error?.localizedDescription ?? "-") alive=\(Slot.alive.count) layers=\(pb.engine.debugLayersOnScreen) fading=\(pb.engine.debugFading) waiting=\(pb.engine.debugWaiting) transport.trans=\(pb.transport.isTransitioning)") }
            let pr = pb.engine.previewRoot
            lines.append("preview root=\(pr.bounds.size) super=\(pr.superlayer != nil) inWindow=\(pr.superlayer?.delegate != nil) slot.prev=\(cur.prev.frame.size) op=\(cur.prev.opacity) inTree=\(cur.prev.superlayer != nil) previewFrame=\(pb.engine.debugPreviewHasFrame) outPL ready=\(cur.outPlayerLayer?.isReadyForDisplay ?? false)")
            lines.append("player rate=\(cur.player?.rate ?? -1) ready=\(cur.outPlayerLayer?.isReadyForDisplay ?? false) opacity=\(cur.out.opacity) vol=\(cur.player?.volume ?? -1) t=\(cur.player?.currentTime().seconds ?? -1)")
        }
        if let d = NSApp.delegate as? AppDelegate {
            for i in d.model.preflight { lines.append("preflight \(i.severity): \(i.message)") }
        }
        try? lines.joined(separator: "\n").write(to: dir.appendingPathComponent("status.txt"), atomically: true, encoding: .utf8)
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { true }

    func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
        if model.mode == .live, !(keyboard?.confirm(L("Show is live — really quit?", "Đang diễn — thoát thật?")) ?? true) { return .terminateCancel }
        model.playback?.shutdown()
        return .terminateNow
    }

    private func buildMenu() {
        let main = NSMenu()
        let appItem = NSMenuItem(); main.addItem(appItem)
        let appMenu = NSMenu()
        appMenu.addItem(withTitle: L("Hide WS Show", "Ẩn WS Show"), action: #selector(NSApplication.hide(_:)), keyEquivalent: "h")
        appMenu.addItem(.separator())
        appMenu.addItem(withTitle: L("Quit WS Show", "Thoát WS Show"), action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        appItem.submenu = appMenu

        let fileItem = NSMenuItem(); main.addItem(fileItem)
        let file = NSMenu(title: "Show")
        file.addItem(MenuAction.item(L("New Show…", "Tạo show mới…"), "n") { [unowned self] in model.newShow() })
        file.addItem(MenuAction.item(L("Open Show…", "Mở show…"), "o") { [unowned self] in model.openShowPanel() })
        file.addItem(.separator())
        file.addItem(withTitle: L("Close Window", "Đóng cửa sổ"), action: #selector(NSWindow.performClose(_:)), keyEquivalent: "w")
        fileItem.submenu = file

        let editItem = NSMenuItem(); main.addItem(editItem)
        let edit = NSMenu(title: L("Edit", "Sửa"))
        edit.addItem(withTitle: L("Undo", "Hoàn tác"), action: Selector(("undo:")), keyEquivalent: "z")
        edit.addItem(withTitle: L("Cut", "Cắt"), action: #selector(NSText.cut(_:)), keyEquivalent: "x")
        edit.addItem(withTitle: L("Copy", "Chép"), action: #selector(NSText.copy(_:)), keyEquivalent: "c")
        edit.addItem(withTitle: L("Paste", "Dán"), action: #selector(NSText.paste(_:)), keyEquivalent: "v")
        edit.addItem(withTitle: L("Select All", "Chọn tất cả"), action: #selector(NSText.selectAll(_:)), keyEquivalent: "a")
        editItem.submenu = edit
        NSApp.mainMenu = main
    }
}

/// Closure-backed menu item target.
final class MenuAction: NSObject {
    let block: () -> Void
    init(_ block: @escaping () -> Void) { self.block = block }
    @objc func run() { block() }
    static var keep: [MenuAction] = []
    static func item(_ title: String, _ key: String, _ block: @escaping () -> Void) -> NSMenuItem {
        let a = MenuAction(block); keep.append(a)
        let i = NSMenuItem(title: title, action: #selector(run), keyEquivalent: key); i.target = a
        return i
    }
}
