import AVFoundation
import Foundation
import Observation

/// Background music for section lanes. Two players so the old lane fades out while the new fades in.
@MainActor
@Observable
final class MusicPlayer {
    private(set) var isPlaying = false
    private(set) var nowPlaying: String?
    private(set) var nowSection: UUID?

    @ObservationIgnored private var player: AVQueuePlayer?
    @ObservationIgnored private var fadingOut: [AVQueuePlayer] = []
    @ObservationIgnored private var tracks: [(url: URL, name: String)] = []
    @ObservationIgnored private var mode: LaneMode = .loop
    @ObservationIgnored private var index = 0
    @ObservationIgnored private var gain: Float = 1
    @ObservationIgnored private var ramps: [ObjectIdentifier: Timer] = [:]
    @ObservationIgnored private var rampEnds: [ObjectIdentifier: CFTimeInterval] = [:]
    @ObservationIgnored private var endObserver: NSObjectProtocol?

    var deviceUID: String? { didSet { player?.audioOutputDeviceUniqueID = deviceUID; fadingOut.forEach { $0.audioOutputDeviceUniqueID = deviceUID } } }

    func playLane(_ section: UUID, tracks: [(url: URL, name: String)], mode: LaneMode, fade: Double = 2) {
        stop(fade: fade, clearSection: false)
        guard !tracks.isEmpty else { nowSection = nil; return }
        self.tracks = tracks; self.mode = mode; index = 0
        nowSection = section
        let p = AVQueuePlayer()
        p.audioOutputDeviceUniqueID = deviceUID
        p.volume = 0
        player = p
        load(from: 0)
        p.play()
        isPlaying = true
        ramp(p, to: gain, over: fade)
    }

    private func load(from i: Int) {
        guard let p = player else { return }
        p.removeAllItems()
        index = i
        for t in tracks[i...] { p.insert(AVPlayerItem(url: t.url), after: nil) }
        nowPlaying = tracks[i].name
        if let o = endObserver { NotificationCenter.default.removeObserver(o) }
        endObserver = NotificationCenter.default.addObserver(forName: .AVPlayerItemDidPlayToEndTime, object: nil, queue: .main) { [weak self] n in
            MainActor.assumeIsolated {
                guard let self, let p = self.player, let item = n.object as? AVPlayerItem, p.items().contains(item) || p.currentItem == item else { return }
                self.trackEnded()
            }
        }
    }

    private func trackEnded() {
        index += 1
        if index < tracks.count { nowPlaying = tracks[index].name; return }
        if mode == .loop { load(from: 0); player?.play() }
        else { isPlaying = false; nowPlaying = nil }
    }

    func nextTrack() {
        guard let p = player, !tracks.isEmpty else { return }
        if index + 1 < tracks.count { p.advanceToNextItem(); index += 1; nowPlaying = tracks[index].name }
        else if mode == .loop { load(from: 0); if isPlaying { p.play() } }
    }

    func playPause() {
        guard let p = player else { return }
        if isPlaying {
            isPlaying = false
            ramp(p, to: 0, over: 1.5) { p.pause() }
        } else {
            isPlaying = true
            if p.items().isEmpty { load(from: 0) }        // a finished "once" lane: start it again
            player?.play()
            ramp(p, to: gain, over: 1.5)
        }
    }

    func stop(fade: Double = 2, clearSection: Bool = true) {
        if let old = player {
            fadingOut.append(old)
            ramp(old, to: 0, over: fade) { [weak self] in
                old.pause(); old.removeAllItems()
                self?.fadingOut.removeAll { $0 === old }
            }
        }
        player = nil
        isPlaying = false
        nowPlaying = nil
        if clearSection { nowSection = nil }
    }

    func setGain(_ g: Double, ramp seconds: Double) {
        gain = Float(g)
        // don't cut a running fade-in short (e.g. 2 s lane start followed by a gain refresh)
        if let p = player, isPlaying {
            let left = (rampEnds[ObjectIdentifier(p)] ?? 0) - CACurrentMediaTime()
            ramp(p, to: gain, over: max(seconds, left))
        }
    }

    /// Volume ramps always start from the current level.
    private func ramp(_ p: AVQueuePlayer, to target: Float, over seconds: Double, done: (() -> Void)? = nil) {
        let key = ObjectIdentifier(p)
        ramps[key]?.invalidate()
        let from = p.volume
        guard seconds > 0 else { p.volume = target; done?(); return }
        let start = CACurrentMediaTime()
        rampEnds[key] = start + seconds
        ramps[key] = Timer.scheduledTimer(withTimeInterval: 1.0 / 30, repeats: true) { [weak self] t in
            MainActor.assumeIsolated {
                let k = Float(min(1, (CACurrentMediaTime() - start) / seconds))
                p.volume = from + (target - from) * k
                if k >= 1 { t.invalidate(); self?.ramps[key] = nil; done?() }
            }
        }
    }

    /// Short test beep through the given device.
    static var beepPlayers: [AVPlayer] = []
    static func testTone(deviceUID: String?) {
        guard let url = Bundle.main.url(forResource: "beep", withExtension: "wav") else { return }
        let p = AVPlayer(url: url)
        p.audioOutputDeviceUniqueID = deviceUID
        beepPlayers.append(p)
        p.play()
        DispatchQueue.main.asyncAfter(deadline: .now() + 1) { MainActor.assumeIsolated { beepPlayers.removeAll { $0 === p } } }
    }
}
