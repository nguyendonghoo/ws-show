import AVFoundation
import AppKit
import IOKit.ps
import IOKit.pwr_mgt

/// Keeps the Mac awake during a show and gathers facts for the pre-show check.
@MainActor
final class SystemGuard {
    private var assertion: IOPMAssertionID = 0
    private var activity: NSObjectProtocol?

    func beginShowAssertions() {
        guard assertion == 0 else { return }
        IOPMAssertionCreateWithName(kIOPMAssertionTypePreventUserIdleDisplaySleep as CFString, IOPMAssertionLevel(kIOPMAssertionLevelOn),
                                    "WS Show live show" as CFString, &assertion)
        activity = ProcessInfo.processInfo.beginActivity(options: [.userInitiated, .idleDisplaySleepDisabled, .latencyCritical], reason: "WS Show live playback")
    }

    func endShowAssertions() {
        if assertion != 0 { IOPMAssertionRelease(assertion); assertion = 0 }
        if let a = activity { ProcessInfo.processInfo.endActivity(a); activity = nil }
    }

    func gatherFacts(show: Show, store: ShowStore, pb: Playback) async -> PreflightFacts {
        var missing: [UUID] = [], undecodable: [UUID] = [], fps: [UUID: Double] = [:], external: [UUID] = []
        for item in show.media {
            let url = store.url(for: item)
            guard FileManager.default.fileExists(atPath: url.path) else { missing.append(item.id); continue }
            if item.linked, url.path.hasPrefix("/Volumes/") { external.append(item.id) }
            switch item.kind {
            case .image:
                if CGImageSourceCreateWithURL(url as CFURL, nil).flatMap({ CGImageSourceGetCount($0) > 0 ? $0 : nil }) == nil { undecodable.append(item.id) }
            case .video, .audio:
                let asset = AVURLAsset(url: url)
                let playable = (try? await asset.load(.isPlayable)) ?? false
                if !playable { undecodable.append(item.id); continue }
                if item.kind == .video, let t = try? await asset.loadTracks(withMediaType: .video).first {
                    if let r = try? await t.load(.nominalFrameRate) { fps[item.id] = Double(r) }
                    if let fmts = try? await t.load(.formatDescriptions), let f = fmts.first, !Self.hardwareDecodable(f) { undecodable.append(item.id) }
                }
            }
        }
        func route(_ uid: String?) -> AudioRouteFact {
            if let d = pb.devices.device(uid) { return AudioRouteFact(name: d.name, isDisplayAudio: d.isDisplayAudio, present: true) }
            return AudioRouteFact(name: uid.flatMap { UserDefaults.standard.string(forKey: "deviceName.\($0)") } ?? L("not set", "chưa chọn"), isDisplayAudio: false, present: false)
        }
        let mirroring = NSScreen.screens.contains { CGDisplayIsInMirrorSet(OutputWindowController.displayID($0)) != 0 }
        return PreflightFacts(missingItems: missing, undecodable: undecodable,
                              hasExternalDisplay: !OutputWindowController.externalScreens.isEmpty,
                              externalRefreshHz: pb.output.refreshRateHz, videoFPS: fps,
                              videoRoute: route(pb.videoDeviceUID), musicRoute: route(pb.musicDeviceUID),
                              freeDiskGB: Importer.freeDiskGB(at: store.folder),
                              lowPowerMode: ProcessInfo.processInfo.isLowPowerModeEnabled,
                              onBattery: Self.onBattery, mirroring: mirroring, linkedOnExternalVolume: external)
    }

    /// Codecs Apple Silicon decodes in hardware (H.264 8-bit 4:2:0, HEVC, ProRes). Others may stutter.
    static func hardwareDecodable(_ f: CMFormatDescription) -> Bool {
        let codec = CMFormatDescriptionGetMediaSubType(f)
        let ok: Set<FourCharCode> = [kCMVideoCodecType_H264, kCMVideoCodecType_HEVC, kCMVideoCodecType_AppleProRes422, kCMVideoCodecType_AppleProRes422HQ,
                                     kCMVideoCodecType_AppleProRes422LT, kCMVideoCodecType_AppleProRes422Proxy, kCMVideoCodecType_AppleProRes4444,
                                     kCMVideoCodecType_AppleProRes4444XQ, kCMVideoCodecType_HEVCWithAlpha]
        return ok.contains(codec)
    }

    static var onBattery: Bool {
        guard let info = IOPSCopyPowerSourcesInfo()?.takeRetainedValue(),
              let type = IOPSGetProvidingPowerSourceType(info)?.takeUnretainedValue() as String? else { return false }
        return type == kIOPSBatteryPowerValue
    }
}
