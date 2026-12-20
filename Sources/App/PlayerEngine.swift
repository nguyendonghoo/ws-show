import AVFoundation
import AppKit
import QuartzCore
import VideoToolbox

/// One piece of content on screen: a video player or an image stack, mirrored into output + preview.
@MainActor
final class Slot {
    let cue: CueRef
    let out = CALayer()
    let prev = CALayer()
    var player: AVPlayer?
    var looper: AVPlayerLooper?
    var outPlayerLayer: AVPlayerLayer?
    var prevPlayerLayer: AVPlayerLayer?          // unused: a 2nd AVPlayerLayer goes black when the output is on another display
    var prevVideo: CALayer?                        // console preview, fed by frameOutputs (works whatever display the output is on)
    var frameOutputs: [ObjectIdentifier: AVPlayerItemVideoOutput] = [:]
    var frameAttrs: [String: Any] = [:]
    var imageIndex = 0
    var imageTimer: Timer?
    var observers: [NSObjectProtocol] = []
    var timeObserver: Any?
    var readyObservation: NSKeyValueObservation?
    var isLoop = false
    var gain: Float = 1          // target audio gain for this slot
    var cellGains: [Float] = []  // for single video: cell gain; composition handles per-segment
    var segmentStarts: [CMTime] = []                       // group: where each cell starts in the composition
    var audioTrackID: CMPersistentTrackID = kCMPersistentTrackID_Invalid

    /// Every slot not yet torn down (debug / scenario checks).
    static var alive = NSHashTable<Slot>.weakObjects()
    var dead = false

    init(cue: CueRef) {
        self.cue = cue
        Slot.alive.add(self)
        for l in [out, prev] {
            l.autoresizingMask = [.layerWidthSizable, .layerHeightSizable]
            l.opacity = 0
            l.backgroundColor = NSColor.black.cgColor
        }
    }

    func setOpacity(_ o: Float) { out.opacity = o; prev.opacity = o }

    func tearDown() {
        dead = true
        Slot.alive.remove(self)
        imageTimer?.invalidate()
        observers.forEach { NotificationCenter.default.removeObserver($0) }
        if let t = timeObserver { player?.removeTimeObserver(t) }
        readyObservation = nil
        looper?.disableLooping()
        player?.pause()
        player?.replaceCurrentItem(with: nil)
        out.removeFromSuperlayer(); prev.removeFromSuperlayer()
    }
}

final class LogoLayer: CALayer {
    let mark = CALayer()
    override init() {
        super.init()
        backgroundColor = NSColor.black.cgColor
        if let img = Theme.logo { mark.contents = img; mark.contentsGravity = .resizeAspect }
        addSublayer(mark)
    }
    override init(layer: Any) { super.init(layer: layer) }
    required init?(coder: NSCoder) { fatalError() }
    override func layoutSublayers() {
        let h = bounds.height * 0.18, w = h * 3.2
        mark.frame = CGRect(x: (bounds.width - w) / 2, y: (bounds.height - h) / 2, width: w, height: h)
    }
}

/// Dev trace: WSSHOW_TRACE=1 → build/engine.log
enum Trace {
    static let on = ProcessInfo.processInfo.environment["WSSHOW_TRACE"] == "1"
    static let url = Bundle.main.bundleURL.deletingLastPathComponent().appendingPathComponent("engine.log")
    static let t0 = CACurrentMediaTime()
    static func log(_ s: @autoclosure () -> String) {
        guard on else { return }
        let line = String(format: "%7.3f ", CACurrentMediaTime() - t0) + s() + "\n"
        if let h = try? FileHandle(forWritingTo: url) { h.seekToEndOfFile(); h.write(line.data(using: .utf8)!); try? h.close() }
        else { try? line.write(to: url, atomically: false, encoding: .utf8) }
    }
}

@MainActor
final class PlayerEngine {
    let outputRoot = CALayer()
    let previewRoot = CALayer()
    private let outContent = CALayer(), prevContent = CALayer()
    private let outBlack = CALayer(), prevBlack = CALayer()
    private let outLogo = LogoLayer(), prevLogo = LogoLayer()

    private let store: ShowStore
    private var show: Show
    private(set) var current: Slot?
    private var outgoing: [Slot] = []
    private var parked: Slot?
    private var parkRequest: CueRef?
    private var fadeTimer: Timer?
    private var pendingFinish: (() -> Void)?
    private var preloaded: Slot?

    var audioDeviceUID: String? { didSet { for s in allSlots { s.player?.audioOutputDeviceUniqueID = audioDeviceUID } } }
    var outputPixelSize = CGSize(width: 1920, height: 1080)
    /// master × mute × blackout, computed by the owner; per-cell factor applied here.
    var masterGain: Float = 1 { didSet { applyGains(ramp: 0.3) } }

    var onItemEnded: ((Double) -> Void)?
    var onLoopPosition: ((Double) -> Void)?
    var onTransitionFinished: (() -> Void)?
    var onProgress: ((Double, Double) -> Void)?

    private var allSlots: [Slot] { [current, parked, preloaded].compactMap { $0 } + outgoing }

    init(store: ShowStore, show: Show) {
        self.store = store
        self.show = show
        defer { startPreview() }
        for (root, content, black, logo) in [(outputRoot, outContent, outBlack, outLogo as CALayer), (previewRoot, prevContent, prevBlack, prevLogo as CALayer)] {
            root.backgroundColor = NSColor.black.cgColor
            for l in [content, black, logo] {
                l.frame = root.bounds
                l.autoresizingMask = [.layerWidthSizable, .layerHeightSizable]
                root.addSublayer(l)
            }
            black.backgroundColor = NSColor.black.cgColor
            black.opacity = 0
            logo.opacity = 0
        }
    }

    func update(show: Show) { self.show = show; applyGains(ramp: 0.2) }

    // MARK: commands

    func execute(_ cmds: [PlayerCommand]) {
        for c in cmds {
            Trace.log("cmd \(c)")
            switch c {
            case let .play(cue, idx, tr, secs, resume): play(cue, itemIndex: idx, transition: tr, seconds: secs, resumeAt: resume)
            case .finishTransitionNow: finishNow()
            case .pauseLoop(let cue): parkRequest = cue
            case .setBlackout(let on): fadeOverlay(outBlack, prevBlack, on)
            case .setLogo(let on): fadeOverlay(outLogo, prevLogo, on)
            case .startLaneMusic, .stopMusic: break     // handled by MusicPlayer
            }
        }
    }

    /// Prepare the KẾ TIẾP cue so its first frame is ready when GO is pressed.
    func preload(_ cue: CueRef?) {
        guard let cue else { preloaded?.tearDown(); preloaded = nil; return }
        if preloaded?.cue == cue || current?.cue == cue { return }
        preloaded?.tearDown()
        preloaded = makeSlot(cue, itemIndex: 0, resumeAt: nil)
        preloaded?.player?.pause()
    }

    private func play(_ cue: CueRef, itemIndex: Int, transition: TransitionKind, seconds: Double, resumeAt: Double?) {
        guard let block = show.block(cue) else { return }
        // Step inside the live image group (hold or manual step).
        if let cur = current, cur.cue == cue, cur.player == nil {
            showImage(in: cur, block: block, index: itemIndex, fade: seconds)
            return
        }
        let slot: Slot
        if let p = parked, p.cue == cue, resumeAt != nil {
            Trace.log("play: reuse parked")
            parked = nil
            slot = p
            if let r = resumeAt { slot.player?.seek(to: CMTime(seconds: r, preferredTimescale: 600), toleranceBefore: .zero, toleranceAfter: .zero) }
        } else if let p = preloaded, p.cue == cue, resumeAt == nil, itemIndex == 0 {
            Trace.log("play: use preloaded")
            preloaded = nil
            slot = p
        } else {
            Trace.log("play: new slot")
            guard let s = makeSlot(cue, itemIndex: itemIndex, resumeAt: resumeAt) else { return }
            slot = s
        }
        transitionTo(slot, transition: transition, seconds: seconds)
    }

    // MARK: slot construction

    private func makeSlot(_ cue: CueRef, itemIndex: Int, resumeAt: Double?) -> Slot? {
        guard let block = show.block(cue) else { return nil }
        let slot = Slot(cue: cue)
        let kinds = show.kinds(of: block)
        if kinds.allSatisfy({ $0 == .image }) {
            slot.isLoop = block.settings.playMode == .loop
            showImage(in: slot, block: block, index: itemIndex, fade: 0)
            return slot
        }
        let urls = block.cells.compactMap { show.item($0.media).map(store.url(for:)) }
        guard !urls.isEmpty else { return nil }
        let item: AVPlayerItem
        if urls.count == 1 {
            item = AVPlayerItem(asset: AVURLAsset(url: urls[0]))
            let c = block.cells[0]
            slot.cellGains = [c.muted ? 0 : Float(c.volume)]
        } else {
            guard let comp = Self.composition(urls: urls, cells: block.cells) else { return nil }
            item = comp.item
            slot.segmentStarts = comp.starts
            slot.audioTrackID = comp.audioTrackID
            slot.cellGains = [1]
        }
        let loop = block.settings.playMode == .loop
        slot.isLoop = loop
        let player: AVPlayer
        if loop {
            let q = AVQueuePlayer()
            slot.looper = AVPlayerLooper(player: q, templateItem: item)
            player = q
        } else {
            player = AVPlayer(playerItem: item)
            let obs = NotificationCenter.default.addObserver(forName: .AVPlayerItemDidPlayToEndTime, object: item, queue: .main) { [weak self, weak slot] _ in
                MainActor.assumeIsolated {
                    guard let self, let slot, slot === self.current else { return }
                    self.onItemEnded?(slot.player?.currentTime().seconds ?? 0)
                }
            }
            slot.observers.append(obs)
        }
        player.audioOutputDeviceUniqueID = audioDeviceUID
        player.automaticallyWaitsToMinimizeStalling = false
        player.preventsDisplaySleepDuringVideoPlayback = true
        player.volume = 0
        slot.player = player
        if let r = resumeAt { player.seek(to: CMTime(seconds: r, preferredTimescale: 600), toleranceBefore: .zero, toleranceAfter: .zero) }
        // Preview frames: small BGRA copies pulled ~12×/s (see previewTick).
        let natural = Self.videoSize(of: item)
        let pw: CGFloat = 640, ph = (pw * natural.height / max(natural.width, 1)).rounded()
        let attrs: [String: Any] = [kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA,
                                    kCVPixelBufferWidthKey as String: Int(pw), kCVPixelBufferHeightKey as String: Int(max(ph, 2))]
        // Outputs are attached lazily in previewTick to whatever item is current: an AVPlayerLooper over a
        // not-yet-loaded single file creates its replica items later, so a snapshot here would miss them.
        slot.frameAttrs = attrs
        let pv = CALayer()
        pv.contentsGravity = .resizeAspect
        pv.frame = slot.prev.bounds
        pv.autoresizingMask = [.layerWidthSizable, .layerHeightSizable]
        pv.backgroundColor = NSColor.black.cgColor
        slot.prev.addSublayer(pv)
        slot.prevVideo = pv
        let ol = AVPlayerLayer(player: player)
        for (container, l) in [(slot.out, ol)] {
            l.videoGravity = .resizeAspect
            l.frame = container.bounds
            l.autoresizingMask = [.layerWidthSizable, .layerHeightSizable]
            l.backgroundColor = NSColor.black.cgColor
            container.addSublayer(l)
        }
        slot.outPlayerLayer = ol
        slot.timeObserver = player.addPeriodicTimeObserver(forInterval: CMTime(seconds: 0.25, preferredTimescale: 600), queue: .main) { [weak self, weak slot] t in
            MainActor.assumeIsolated {
                guard let self, let slot, slot === self.current else { return }
                let dur = slot.player?.currentItem?.duration.seconds ?? 0
                if slot.isLoop { self.onLoopPosition?(t.seconds.truncatingRemainder(dividingBy: max(dur, 0.001))) }
                self.onProgress?(slot.isLoop ? t.seconds.truncatingRemainder(dividingBy: max(dur, 0.001)) : t.seconds, dur.isFinite ? dur : 0)
            }
        }
        return slot
    }

    /// Joins clips into one item; normalises size/orientation (aspect-fit into the first clip's size) and per-cell volume.
    static func composition(urls: [URL], cells: [Cell]) -> (item: AVPlayerItem, starts: [CMTime], audioTrackID: CMPersistentTrackID)? {
        let comp = AVMutableComposition()
        guard let vTrack = comp.addMutableTrack(withMediaType: .video, preferredTrackID: kCMPersistentTrackID_Invalid),
              let aTrack = comp.addMutableTrack(withMediaType: .audio, preferredTrackID: kCMPersistentTrackID_Invalid) else { return nil }
        var cursor = CMTime.zero
        var starts: [CMTime] = []
        var renderSize = CGSize.zero
        let layer = AVMutableVideoCompositionLayerInstruction(assetTrack: vTrack)
        let mixParams = AVMutableAudioMixInputParameters(track: aTrack)
        for (i, url) in urls.enumerated() {
            let asset = AVURLAsset(url: url)
            guard let v = asset.tracks(withMediaType: .video).first else { continue }
            let range = CMTimeRange(start: .zero, duration: asset.duration)
            do { try vTrack.insertTimeRange(range, of: v, at: cursor) } catch { continue }
            if let a = asset.tracks(withMediaType: .audio).first {
                try? aTrack.insertTimeRange(range, of: a, at: cursor)
            }
            let natural = v.naturalSize.applying(v.preferredTransform)
            let size = CGSize(width: abs(natural.width), height: abs(natural.height))
            if renderSize == .zero { renderSize = size }
            // aspect-fit this clip into renderSize
            let scale = min(renderSize.width / size.width, renderSize.height / size.height)
            var t = v.preferredTransform
            // move rotated content back to origin
            let box = CGRect(origin: .zero, size: v.naturalSize).applying(v.preferredTransform)
            t = t.concatenating(CGAffineTransform(translationX: -box.minX, y: -box.minY))
            t = t.concatenating(CGAffineTransform(scaleX: scale, y: scale))
            t = t.concatenating(CGAffineTransform(translationX: (renderSize.width - size.width * scale) / 2, y: (renderSize.height - size.height * scale) / 2))
            layer.setTransform(t, at: cursor)
            starts.append(cursor)
            let c = i < cells.count ? cells[i] : nil
            mixParams.setVolume(c.map { $0.muted ? 0 : Float($0.volume) } ?? 1, at: cursor)
            cursor = cursor + asset.duration
        }
        guard cursor > .zero, renderSize != .zero else { return nil }
        let instr = AVMutableVideoCompositionInstruction()
        instr.timeRange = CMTimeRange(start: .zero, duration: cursor)
        instr.layerInstructions = [layer]
        let vc = AVMutableVideoComposition()
        vc.renderSize = renderSize
        vc.frameDuration = CMTime(value: 1, timescale: 30)
        vc.instructions = [instr]
        let mix = AVMutableAudioMix()
        mix.inputParameters = [mixParams]
        let item = AVPlayerItem(asset: comp)
        item.videoComposition = vc
        item.audioMix = mix
        return (item, starts, aTrack.trackID)
    }

    static func videoSize(of item: AVPlayerItem) -> CGSize {
        if let vc = item.videoComposition { return vc.renderSize }
        guard let t = item.asset.tracks(withMediaType: .video).first else { return CGSize(width: 16, height: 9) }
        let s = t.naturalSize.applying(t.preferredTransform)
        return CGSize(width: abs(s.width), height: abs(s.height))
    }

    // MARK: console preview

    private var previewTimer: Timer?

    func startPreview() {
        previewTimer?.invalidate()
        previewTimer = Timer.scheduledTimer(withTimeInterval: 1.0 / 12, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.previewTick() }
        }
    }

    private func previewTick() {
        let host = CACurrentMediaTime()
        for s in [current].compactMap({ $0 }) + outgoing {
            guard let item = s.player?.currentItem, let layer = s.prevVideo else { continue }
            guard let o = s.frameOutputs[ObjectIdentifier(item)] else {
                let o = AVPlayerItemVideoOutput(pixelBufferAttributes: s.frameAttrs)
                item.add(o)
                s.frameOutputs[ObjectIdentifier(item)] = o
                continue
            }
            let t = o.itemTime(forHostTime: host)
            guard (o.hasNewPixelBuffer(forItemTime: t) || layer.contents == nil),
                  let pb = o.copyPixelBuffer(forItemTime: t, itemTimeForDisplay: nil) else { continue }
            var cg: CGImage?
            VTCreateCGImageFromCVPixelBuffer(pb, options: nil, imageOut: &cg)
            CATransaction.begin(); CATransaction.setDisableActions(true)
            layer.contents = cg
            CATransaction.commit()
        }
    }

    var debugPreviewHasFrame: Bool { current?.prevVideo.map { $0.contents != nil } ?? true }

    /// Per-cell volumes for a group, as an audio mix over its segments.
    static func audioMix(trackID: CMPersistentTrackID, starts: [CMTime], cells: [Cell]) -> AVAudioMix {
        let p = AVMutableAudioMixInputParameters()
        p.trackID = trackID
        for (i, t) in starts.enumerated() {
            let c = i < cells.count ? cells[i] : nil
            p.setVolume(c.map { $0.muted ? 0 : Float($0.volume) } ?? 1, at: t)
        }
        let mix = AVMutableAudioMix(); mix.inputParameters = [p]
        return mix
    }

    /// Re-read the block's cell audio (mute / volume) into the slot: single clip → gain, group → audio mix on every looping copy.
    private func refreshCellAudio(_ s: Slot) {
        guard let b = show.block(s.cue) else { return }
        if b.cells.count == 1 { s.cellGains = [b.cells[0].muted ? 0 : Float(b.cells[0].volume)]; return }
        guard !s.segmentStarts.isEmpty else { return }
        let mix = Self.audioMix(trackID: s.audioTrackID, starts: s.segmentStarts, cells: b.cells)
        let items = s.looper?.loopingPlayerItems ?? [s.player?.currentItem].compactMap { $0 }
        for it in items { it.audioMix = mix }
    }

    // MARK: images

    private func cgImage(_ media: UUID) -> CGImage? {
        guard let item = show.item(media), let src = CGImageSourceCreateWithURL(store.url(for: item) as CFURL, nil) else { return nil }
        let maxPx = max(outputPixelSize.width, outputPixelSize.height)
        return CGImageSourceCreateThumbnailAtIndex(src, 0, [kCGImageSourceCreateThumbnailFromImageAlways: true,
                                                            kCGImageSourceThumbnailMaxPixelSize: maxPx,
                                                            kCGImageSourceCreateThumbnailWithTransform: true] as CFDictionary)
    }

    private func showImage(in slot: Slot, block: Block, index: Int, fade: Double) {
        guard block.cells.indices.contains(index), let img = cgImage(block.cells[index].media) else { return }
        slot.imageIndex = index
        for container in [slot.out, slot.prev] {
            let l = CALayer()
            l.contents = img
            l.contentsGravity = .resizeAspect
            l.frame = container.bounds
            l.autoresizingMask = [.layerWidthSizable, .layerHeightSizable]
            let old = container.sublayers ?? []
            container.addSublayer(l)
            if fade > 0 {
                let a = CABasicAnimation(keyPath: "opacity"); a.fromValue = 0; a.toValue = 1; a.duration = fade
                l.add(a, forKey: "in")
                DispatchQueue.main.asyncAfter(deadline: .now() + fade) { old.forEach { $0.removeFromSuperlayer() } }
            } else { old.forEach { $0.removeFromSuperlayer() } }
        }
    }

    private func scheduleImageTimer(_ slot: Slot, block: Block) {
        slot.imageTimer?.invalidate()
        slot.imageTimer = Timer.scheduledTimer(withTimeInterval: max(1, block.settings.imageSeconds), repeats: true) { [weak self, weak slot] _ in
            MainActor.assumeIsolated {
                guard let self, let slot, let b = self.show.block(slot.cue) else { return }
                let nextIdx = slot.imageIndex + 1
                if nextIdx < b.cells.count {
                    self.showImage(in: slot, block: b, index: nextIdx, fade: min(1, b.settings.transitionSeconds))
                } else if b.settings.playMode == .loop {
                    if b.cells.count > 1 { self.showImage(in: slot, block: b, index: 0, fade: min(1, b.settings.transitionSeconds)) }
                } else {
                    slot.imageTimer?.invalidate()
                    if slot === self.current { self.onItemEnded?(0) }
                }
            }
        }
    }

    // MARK: transitions

    private var waitingSlot: Slot?          // incoming slot still waiting for its first frame
    private var waitingOutgoing: Slot?      // what was on screen before it

    private func transitionTo(_ slot: Slot, transition: TransitionKind, seconds: Double) {
        finishNow()
        var old = current
        if let w = waitingSlot {
            // A new cue arrived before the previous one ever faded in: drop it, keep fading from what is really on screen.
            old = waitingOutgoing
            w.tearDown()
            waitingSlot = nil; waitingOutgoing = nil
        }
        current = slot
        outContent.addSublayer(slot.out)
        prevContent.addSublayer(slot.prev)
        slot.out.frame = outContent.bounds; slot.prev.frame = prevContent.bounds
        refreshCellAudio(slot)          // a preloaded slot may carry audio settings from before the last edit
        slot.gain = targetGain(for: slot)
        let secs = transition == .cut ? 0 : seconds

        let begin = { [weak self] in
            guard let self, slot === self.current else { Trace.log("begin: stale slot, skipped"); return }
            Trace.log("begin")
            self.waitingSlot = nil; self.waitingOutgoing = nil
            if slot.player == nil, let b = self.show.block(slot.cue), b.settings.playMode != .hold {
                self.scheduleImageTimer(slot, block: b)
            }
            slot.player?.play()
            self.runFade(incoming: slot, outgoing: old, seconds: secs, throughBlack: transition == .fadeThroughBlack)
        }
        // Wait for the first frame (max 3 s) so a fade never goes through black by accident.
        Trace.log("transitionTo ready=\(slot.outPlayerLayer?.isReadyForDisplay ?? true) hadWaiting=\(old !== self.current) secs=\(secs)")
        if let pl = slot.outPlayerLayer, !pl.isReadyForDisplay {
            waitingSlot = slot; waitingOutgoing = old
            var fired = false
            let fire = { if !fired { fired = true; slot.readyObservation = nil; begin() } }
            slot.readyObservation = pl.observe(\.isReadyForDisplay, options: [.new]) { l, _ in
                if l.isReadyForDisplay { DispatchQueue.main.async { MainActor.assumeIsolated { fire() } } }
            }
            // No preroll: AVPlayer throws if prerolled before readyToPlay, and a paused item shows its first frame anyway.
            DispatchQueue.main.asyncAfter(deadline: .now() + 3) { fire() }
        } else {
            begin()
        }
    }

    private func runFade(incoming: Slot, outgoing: Slot?, seconds: Double, throughBlack: Bool) {
        let startOut = outgoing?.player?.volume ?? 0
        let finish = { [weak self] in
            guard let self else { return }
            Trace.log("finish")
            self.fadeTimer?.invalidate(); self.fadeTimer = nil
            CATransaction.begin(); CATransaction.setDisableActions(true)
            incoming.setOpacity(1)
            incoming.out.removeAllAnimations(); incoming.prev.removeAllAnimations()
            CATransaction.commit()
            incoming.player?.volume = incoming.gain
            if let o = outgoing { self.retire(o) }
            self.pendingFinish = nil
            self.onTransitionFinished?()
        }
        pendingFinish = finish
        guard seconds > 0 else { finish(); return }

        let inDelay = throughBlack ? seconds / 2 : 0
        let inDur = throughBlack ? seconds / 2 : seconds
        let outDur = throughBlack ? seconds / 2 : seconds
        CATransaction.begin(); CATransaction.setDisableActions(true)
        incoming.setOpacity(1)
        CATransaction.commit()
        for l in [incoming.out, incoming.prev] {
            let a = CABasicAnimation(keyPath: "opacity")
            a.fromValue = 0; a.toValue = 1; a.duration = inDur
            a.beginTime = CACurrentMediaTime() + inDelay; a.fillMode = .backwards
            l.add(a, forKey: "fadeIn")
        }
        if let o = outgoing, throughBlack {
            for l in [o.out, o.prev] {
                let a = CABasicAnimation(keyPath: "opacity"); a.fromValue = 1; a.toValue = 0; a.duration = outDur
                a.fillMode = .forwards; a.isRemovedOnCompletion = false
                l.add(a, forKey: "fadeOut")
            }
        }
        // Audio ramps (AVPlayer volume is not animatable).
        let start = CACurrentMediaTime()
        fadeTimer = Timer.scheduledTimer(withTimeInterval: 1.0 / 30, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated {
                guard let self else { return }
                let t = CACurrentMediaTime() - start
                let pOut = Float(min(1, t / outDur))
                let pIn = Float(max(0, min(1, (t - inDelay) / inDur)))
                let muted = self.masterGain == 0
                outgoing?.player?.volume = muted ? 0 : startOut * (1 - pOut)
                incoming.player?.volume = incoming.gain * pIn
                if t >= seconds { finish() }
            }
        }
    }

    func finishNow() { pendingFinish?() }

    private func retire(_ s: Slot) {
        Trace.log("retire park=\(s.cue == parkRequest && s.player != nil)")
        if s.cue == parkRequest, s.player != nil {
            parked?.tearDown()
            s.player?.pause()
            s.out.removeFromSuperlayer(); s.prev.removeFromSuperlayer()
            s.out.removeAllAnimations(); s.prev.removeAllAnimations()
            s.setOpacity(0)
            parked = s
            parkRequest = nil
        } else {
            s.tearDown()
        }
    }

    // MARK: overlays & gain

    private func fadeOverlay(_ a: CALayer, _ b: CALayer, _ on: Bool) {
        CATransaction.begin(); CATransaction.setAnimationDuration(0.5)
        a.opacity = on ? 1 : 0; b.opacity = on ? 1 : 0
        CATransaction.commit()
    }

    private func targetGain(for s: Slot) -> Float { masterGain * (s.cellGains.first ?? 1) }

    func applyGains(ramp: Double) {
        guard let cur = current else { return }
        refreshCellAudio(cur)
        cur.gain = targetGain(for: cur)
        if pendingFinish == nil { cur.player?.volume = cur.gain }
    }

    var currentSummary: (cue: CueRef, index: Int)? { current.map { ($0.cue, $0.imageIndex) } }

    // MARK: debug state for scenario tests
    var debugLayersOnScreen: Int { outContent.sublayers?.count ?? 0 }
    var debugAudiblePlayers: Int { Slot.alive.allObjects.filter { ($0.player?.rate ?? 0) > 0 && ($0.player?.volume ?? 0) > 0.01 }.count }
    var debugPlayingPlayers: Int { Slot.alive.allObjects.filter { ($0.player?.rate ?? 0) > 0 }.count }
    var debugFading: Bool { pendingFinish != nil }
    var debugWaiting: Bool { waitingSlot != nil }
    /// Volume the group's audio mix gives the first segment (scenario checks).
    var debugFirstSegmentVolume: Float? {
        guard let item = current?.player?.currentItem, let p = item.audioMix?.inputParameters.first else { return nil }
        var s: Float = -1, e: Float = -1, r = CMTimeRange()
        _ = p.getVolumeRamp(for: CMTime(value: 1, timescale: 600), startVolume: &s, endVolume: &e, timeRange: &r)
        return s
    }

    func stopAll() {
        pendingFinish?()                       // end a running crossfade (tears the fading slot down)
        fadeTimer?.invalidate(); fadeTimer = nil; pendingFinish = nil
        allSlots.forEach { $0.tearDown() }
        waitingOutgoing?.tearDown(); waitingSlot = nil; waitingOutgoing = nil
        current = nil; parked = nil; preloaded = nil; outgoing = []
    }
}
