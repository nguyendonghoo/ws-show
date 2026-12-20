import AppKit
import Foundation
import Observation

/// Owns the transport and drives the video engine, output window and music.
@MainActor
@Observable
final class Playback {
    let transport: Transport
    let music = MusicPlayer()
    let devices = AudioDevices()
    @ObservationIgnored let engine: PlayerEngine
    @ObservationIgnored let output: OutputWindowController
    @ObservationIgnored weak var model: AppModel?
    @ObservationIgnored let store: ShowStore

    var tick = 0
    var position: Double = 0
    var duration: Double = 0
    var videoVolume: Double = UserDefaults.standard.object(forKey: "videoVolume") as? Double ?? 1 { didSet { UserDefaults.standard.set(videoVolume, forKey: "videoVolume"); applyGains() } }
    var musicVolume: Double = UserDefaults.standard.object(forKey: "musicVolume") as? Double ?? 1 { didSet { UserDefaults.standard.set(musicVolume, forKey: "musicVolume"); applyGains() } }
    var allMuted = false { didSet { applyGains(ramp: 0.05) } }
    var videoPaused = false
    var outputName: String?
    var outputWindowed = false
    var videoDeviceUID: String? { didSet { UserDefaults.standard.set(videoDeviceUID, forKey: "videoDeviceUID"); routeAudio() } }
    var musicDeviceUID: String? { didSet { UserDefaults.standard.set(musicDeviceUID, forKey: "musicDeviceUID"); routeAudio() } }
    var lostDevices: [String] = []          // names of chosen devices that disappeared

    init(model: AppModel, store: ShowStore) {
        self.model = model
        self.store = store
        transport = Transport(show: model.show)
        engine = PlayerEngine(store: store, show: model.show)
        output = OutputWindowController(content: engine.outputRoot)
        let seed = AudioDevices.systemDefaultUID
        videoDeviceUID = UserDefaults.standard.string(forKey: "videoDeviceUID") ?? seed
        musicDeviceUID = UserDefaults.standard.string(forKey: "musicDeviceUID") ?? seed

        engine.onItemEnded = { [weak self] pos in self?.itemEnded(pos) }
        engine.onLoopPosition = { [weak self] pos in self?.transport.loopPosition(pos) }
        engine.onTransitionFinished = { [weak self] in self?.transport.transitionFinished(); self?.tick += 1 }
        engine.onProgress = { [weak self] p, d in self?.position = p; self?.duration = d }
        output.onScreenChange = { [weak self] name in
            guard let self else { return }
            self.outputName = name; self.outputWindowed = self.output.isWindowed
            self.engine.outputPixelSize = self.output.outputPixelSize
        }
        devices.onChange = { [weak self] in self?.routeAudio() }
        output.attach()
        startLiveSaving()
        routeAudio()
        preloadNext()
    }

    var now: TimeInterval { ProcessInfo.processInfo.systemUptime }

    func shutdown() {
        engine.stopAll(); music.stop(fade: 0); output.close()
        try? store.saveLive(nil)
        liveSaveTimer?.invalidate()
    }

    @ObservationIgnored private var liveSaveTimer: Timer?
    func startLiveSaving() {
        liveSaveTimer = Timer.scheduledTimer(withTimeInterval: 5, repeats: true) { [weak self] _ in
            DispatchQueue.main.async {
                guard let self, var s = self.transport.liveState else { return }
                if let cur = self.engine.current, cur.isLoop, let t = cur.player?.currentTime().seconds, self.duration > 0 {
                    s.position = t.truncatingRemainder(dividingBy: self.duration)
                } else if self.engine.current?.isLoop == false { s.position = self.position }
                s.musicSection = self.music.nowSection
                try? self.store.saveLive(s)
            }
        }
    }

    // MARK: operator actions

    func go() { execute(transport.go(now: now)) }
    func back() { execute(transport.back(now: now)) }
    func fire(_ ref: CueRef) { execute(transport.fire(ref, now: now)) }
    func fireCell(_ ref: CueRef, cell: Int) { execute(transport.fireCell(ref, cell: cell, now: now)) }
    func jumpToSection(_ i: Int) { execute(transport.jumpToSection(i, now: now)) }
    func fireSection(_ section: Section, tab: UUID) {
        guard let first = section.blocks.first else { return }
        fire(CueRef(tab: tab, block: first.id))
    }
    func moveNext(_ d: Int) { transport.moveNext(by: d); preloadNext(); tick += 1 }
    func toggleBlackout() { execute(transport.toggleBlackout()) }
    func toggleLogo() { execute(transport.toggleLogo()) }
    func selectTab(_ id: UUID) { transport.selectTab(id); tick += 1 }

    /// After a crash: put the transport back on the saved cue (engine already told to play it).
    func resumeTransport(_ r: LiveState) {
        _ = transport.fire(r.cue, now: now, force: true)
        if let s = r.musicSection { startLane(s, fade: 2) }
        tick += 1
    }

    // MARK: emergency

    /// What was on air before the backup background was pressed (pressing again goes back to it).
    private(set) var beforeEmergency: CueRef?
    private var beforeEmergencyAt: (item: Int, position: Double?) = (0, nil)

    var emergencyOn: Bool {
        guard let ref = model?.show.emergencyCue, model?.show.block(ref) != nil else { return transport.logo }
        return transport.live == ref
    }

    /// Toggle: first press → backup background (or logo if none is set); second press → back to what was playing.
    func emergencyBackground() {
        guard let ref = model?.show.emergencyCue, model?.show.block(ref) != nil else { toggleLogo(); return }
        if transport.live == ref {
            guard let back = beforeEmergency, model?.show.block(back) != nil else { return }
            beforeEmergency = nil
            execute(transport.returnFromOverlay(to: back, itemIndex: beforeEmergencyAt.item, position: beforeEmergencyAt.position, now: now))
        } else {
            beforeEmergency = transport.live
            let isVideo = transport.live.flatMap { model?.show.block($0) }.map { b in model?.show.kinds(of: b).contains(.video) ?? false } ?? false
            beforeEmergencyAt = (transport.liveItemIndex, isVideo ? position : nil)
            execute(transport.fireOverlay(ref, now: now))
        }
        tick += 1
    }

    func toggleMuteAll() { allMuted.toggle() }

    func stopMusicNow() { music.stop(fade: 0.5); transport.musicStopped(); tick += 1 }

    func togglePauseVideo() {
        guard let p = engine.current?.player else { return }
        videoPaused.toggle()
        if videoPaused { p.pause() } else { p.play() }
    }

    func toggleLane(_ section: UUID) {
        if music.nowSection == section { music.playPause() }
        else { startLane(section, fade: 1) }
        tick += 1
    }

    // MARK: plumbing

    func showChanged() {
        guard let m = model else { return }
        transport.update(show: m.show)
        engine.update(show: m.show)
        preloadNext()
        applyGains()
        tick += 1
    }

    func execute(_ cmds: [PlayerCommand]) {
        if cmds.contains(where: { if case .play = $0 { return true }; return false }) { videoPaused = false }
        engine.execute(cmds)
        for c in cmds {
            switch c {
            case .startLaneMusic(let s): startLane(s, fade: 2)
            case .stopMusic: music.stop(fade: 2)
            default: break
            }
        }
        preloadNext()
        applyGains()
        try? store.saveLive(transport.liveState)
        tick += 1
    }

    private func itemEnded(_ pos: Double) { execute(transport.itemEnded(position: pos, now: now)) }

    private func preloadNext() { engine.preload(transport.next) }

    private func lane(_ section: UUID?) -> MusicLane? {
        guard let section, let m = model, let (t, i) = m.locate(section: section) else { return nil }
        return m.show.tabs[t].sections[i].music
    }

    private func startLane(_ section: UUID, fade: Double) {
        guard let m = model, let l = lane(section) else { return }
        let tracks = l.tracks.compactMap { id in m.show.item(id).map { (url: store.url(for: $0), name: $0.name) } }
        music.playLane(section, tracks: tracks, mode: l.mode, fade: fade)
        transport.musicStarted(section: section)
        applyGains()
    }

    func applyGains(ramp: Double = 0.4) {
        guard let m = model else { return }
        let videoLost = videoDeviceUID.map { devices.device($0) == nil } ?? false
        let blackoutMute = transport.blackout && m.show.blackoutMutesVideo
        engine.masterGain = (allMuted || videoLost || blackoutMute) ? 0 : Float(videoVolume)
        let duck = transport.live.flatMap { m.show.block($0)?.settings.music } ?? .keep
        let musicLost = musicDeviceUID.map { uid in devices.device(uid) == nil } ?? false
        if let l = lane(music.nowSection) {
            music.setGain(musicGain(master: musicVolume, lane: l, duck: duck, masterMuted: allMuted || musicLost), ramp: ramp)
        }
    }

    /// Route each path to its chosen device; a missing device mutes that path (never falls back to HDMI/system default).
    func routeAudio() {
        let available = devices.outputs.map(\.uid)
        var lost: [String] = []
        for uid in [videoDeviceUID, musicDeviceUID].compactMap({ $0 }) where routeStatus(chosenUID: uid, available: available) == .lost(uid: uid) {
            lost.append(UserDefaults.standard.string(forKey: "deviceName.\(uid)") ?? uid)
        }
        for d in devices.outputs { UserDefaults.standard.set(d.name, forKey: "deviceName.\(d.uid)") }
        lostDevices = Array(Set(lost))
        // Point players at the device only while it exists; otherwise they stay muted via applyGains.
        if let v = videoDeviceUID, available.contains(v) { engine.audioDeviceUID = v }
        if let mu = musicDeviceUID, available.contains(mu) { music.deviceUID = mu }
        applyGains(ramp: 0.05)
    }
    // MARK: display helpers

    /// Which cell of the live block is on screen, and how far through it (nil fraction for images).
    func cellProgress(_ ref: CueRef) -> (index: Int, fraction: Double?)? {
        guard transport.live == ref, let m = model, let b = m.show.block(ref) else { return nil }
        if b.cells.allSatisfy({ m.show.item($0.media)?.kind == .image }) {
            return (engine.current?.imageIndex ?? transport.liveItemIndex, nil)
        }
        let durs = b.cells.map { m.show.item($0.media)?.duration ?? 0 }
        var t = position
        for (i, d) in durs.enumerated() {
            if t < d || i == durs.count - 1 { return (i, d > 0 ? min(1, max(0, t / d)) : nil) }
            t -= d
        }
        return nil
    }

    var liveTitle: String { title(transport.live) }
    var nextTitle: String { title(transport.next) }

    func title(_ ref: CueRef?) -> String {
        guard let ref, let m = model, let sec = m.show.section(of: ref), let b = m.show.block(ref) else { return "—" }
        let name = b.isGroup ? L("group of \(b.cells.count)", "cụm \(b.cells.count) ô") : (m.show.item(b.cells.first?.media ?? UUID())?.name ?? "")
        return "\(sec.name) · \(name)"
    }

    var remaining: Double? {
        guard let l = transport.live, let b = model?.show.block(l), b.settings.playMode == .once, duration > 0 else { return nil }
        return max(0, duration - position)
    }
}
