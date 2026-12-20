import AppKit

/// Fullscreen borderless window on the external display. Never placed on the console (main) screen,
/// except in windowed "thử" mode (no external display, or forced by the user).
@MainActor
final class OutputWindowController {
    private var window: NSWindow?
    private let contentLayer: CALayer
    private var fenceTimer: Timer?
    private var screenObserver: NSObjectProtocol?

    var onScreenChange: ((String?) -> Void)?
    private(set) var currentScreenName: String?
    private(set) var isWindowed = false

    /// User preference: force windowed output (rehearsal on one screen).
    var forceWindowed: Bool {
        get { UserDefaults.standard.bool(forKey: "forceWindowedOutput") || ProcessInfo.processInfo.environment["WSSHOW_WINDOWED_OUTPUT"] == "1" }
        set { UserDefaults.standard.set(newValue, forKey: "forceWindowedOutput"); attach() }
    }

    var fenceCursor = false { didSet { updateFence() } }

    init(content: CALayer) {
        contentLayer = content
        screenObserver = NotificationCenter.default.addObserver(forName: NSApplication.didChangeScreenParametersNotification, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.screensChanged() }
        }
    }

    static func displayID(_ s: NSScreen) -> CGDirectDisplayID {
        (s.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber)?.uint32Value ?? 0
    }

    static var consoleScreen: NSScreen? { NSScreen.screens.first }

    /// External screens: everything except the console (menu-bar) screen, excluding mirrored ones.
    static var externalScreens: [NSScreen] {
        NSScreen.screens.dropFirst().filter { CGDisplayMirrorsDisplay(displayID($0)) == kCGNullDirectDisplay }
    }

    var externalScreen: NSScreen? {
        let preferred = UInt32(UserDefaults.standard.integer(forKey: "outputDisplayID"))
        // AirPlay displays get a new id on every connection: fall back to the remembered name
        let name = UserDefaults.standard.string(forKey: "outputDisplayName")
        return Self.externalScreens.first { Self.displayID($0) == preferred }
            ?? Self.externalScreens.first { $0.localizedName == name }
            ?? Self.externalScreens.first
    }

    func choose(screen: NSScreen) {
        UserDefaults.standard.set(Int(Self.displayID(screen)), forKey: "outputDisplayID")
        UserDefaults.standard.set(screen.localizedName, forKey: "outputDisplayName")
        attach()
    }

    func attach() {
        if !forceWindowed, let screen = externalScreen {
            showFullscreen(on: screen)
        } else {
            showWindowed()
        }
        onScreenChange?(currentScreenName)
    }

    private func makeHostView() -> NSView {
        let v = NSView()
        v.wantsLayer = true
        v.layer?.backgroundColor = NSColor.black.cgColor
        contentLayer.removeFromSuperlayer()
        contentLayer.frame = v.bounds
        contentLayer.autoresizingMask = [.layerWidthSizable, .layerHeightSizable]
        v.layer?.addSublayer(contentLayer)
        return v
    }

    private func showFullscreen(on screen: NSScreen) {
        close()
        let w = NSWindow(contentRect: screen.frame, styleMask: [.borderless], backing: .buffered, defer: false, screen: screen)
        w.setFrame(screen.frame, display: true)
        w.backgroundColor = .black
        w.isOpaque = true
        w.hasShadow = false
        w.level = .screenSaver
        w.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle]
        w.ignoresMouseEvents = true
        w.isReleasedWhenClosed = false
        w.animationBehavior = .none
        w.contentView = makeHostView()
        w.orderFrontRegardless()
        window = w
        isWindowed = false
        currentScreenName = screen.localizedName
        updateFence()
    }

    private func showWindowed() {
        close()
        let w = NSWindow(contentRect: NSRect(x: 80, y: 80, width: 960, height: 540), styleMask: [.titled, .resizable, .miniaturizable],
                         backing: .buffered, defer: false)
        w.title = L("Output (test)", "Màn chiếu (thử)")
        w.backgroundColor = .black
        w.isReleasedWhenClosed = false
        w.contentAspectRatio = NSSize(width: 16, height: 9)
        w.contentView = makeHostView()
        w.setFrameAutosaveName("WSShowOutputWindowed")
        w.orderFront(nil)
        window = w
        isWindowed = true
        currentScreenName = nil
        updateFence()
    }

    func close() {
        window?.orderOut(nil)
        window = nil
    }

    private func screensChanged() {
        if let w = window, !isWindowed {
            // The screen we were on disappeared (or became the console): hide at once, never move onto the console.
            let stillThere = Self.externalScreens.contains { w.screen != nil && Self.displayID($0) == Self.displayID(w.screen!) }
            if !stillThere || w.screen == Self.consoleScreen { close(); currentScreenName = nil }
        }
        // Replug → back to fullscreen. Losing the display never opens a window over the console:
        // content keeps running in the console preview until a display returns.
        if (window == nil || isWindowed), externalScreen != nil, !forceWindowed { attach(); return }
        onScreenChange?(currentScreenName)
    }

    private func updateFence() {
        fenceTimer?.invalidate(); fenceTimer = nil
        guard fenceCursor, !isWindowed, window != nil else { return }
        fenceTimer = Timer.scheduledTimer(withTimeInterval: 1.0 / 30, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.pushCursorBack() }
        }
    }

    private func pushCursorBack() {
        guard let out = window?.screen, let console = Self.consoleScreen else { return }
        let p = NSEvent.mouseLocation
        guard out.frame.contains(p) else { return }
        let f = console.frame.insetBy(dx: 30, dy: 30)
        let x = min(max(p.x, f.minX), f.maxX), y = min(max(p.y, f.minY), f.maxY)
        // CG coordinates: origin top-left of the primary display.
        let primaryH = console.frame.maxY
        CGWarpMouseCursorPosition(CGPoint(x: x, y: primaryH - y))
    }

    var refreshRateHz: Double? {
        guard let s = window?.screen, !isWindowed, let mode = CGDisplayCopyDisplayMode(Self.displayID(s)) else { return nil }
        return mode.refreshRate > 0 ? mode.refreshRate : nil
    }

    var outputPixelSize: CGSize {
        let s = (isWindowed ? nil : window?.screen) ?? externalScreen ?? NSScreen.main
        guard let s else { return CGSize(width: 1920, height: 1080) }
        return CGSize(width: s.frame.width * s.backingScaleFactor, height: s.frame.height * s.backingScaleFactor)
    }
}
