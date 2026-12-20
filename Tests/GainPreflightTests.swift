import Foundation

func cleanFacts() -> PreflightFacts {
    let r = AudioRouteFact(name: "USB Audio", isDisplayAudio: false, present: true)
    return PreflightFacts(missingItems: [], undecodable: [], hasExternalDisplay: true, externalRefreshHz: 60, videoFPS: [:],
                          videoRoute: r, musicRoute: r, freeDiskGB: 50, lowPowerMode: false, onBattery: false, mirroring: false, linkedOnExternalVolume: [])
}

func gainPreflightTests() {
    suite("gain_values") {
        let lane = MusicLane(tracks: [], volume: 0.5)
        check(abs(musicGain(master: 0.8, lane: lane, duck: .lower, masterMuted: false) - 0.08) < 1e-9, "0.8×0.5×0.2")
        check(musicGain(master: 0.8, lane: lane, duck: .keep, masterMuted: false) == 0.4, "keep")
        check(musicGain(master: 0.8, lane: lane, duck: .off, masterMuted: false) == 0, "off")
        var m = lane; m.muted = true
        check(musicGain(master: 1, lane: m, duck: .keep, masterMuted: false) == 0, "lane muted")
        check(musicGain(master: 1, lane: lane, duck: .keep, masterMuted: true) == 0, "master muted")
        let cell = Cell(id: UUID(), media: UUID(), muted: false, volume: 0.6)
        check(abs(videoGain(master: 0.5, cell: cell, masterMuted: false, blackout: false, blackoutMutes: true) - 0.3) < 1e-9, "0.6×0.5")
        var mc = cell; mc.muted = true
        check(videoGain(master: 1, cell: mc, masterMuted: false, blackout: false, blackoutMutes: true) == 0, "cell muted")
        check(videoGain(master: 1, cell: cell, masterMuted: false, blackout: true, blackoutMutes: true) == 0, "blackout mutes")
        check(videoGain(master: 1, cell: cell, masterMuted: false, blackout: true, blackoutMutes: false) == 0.6, "blackout keeps audio when flag off")
    }
    suite("preflight_missing_file_issue") {
        let s = sampleShow(); var f = cleanFacts(); f.missingItems = [s.media[0].id]
        let issues = preflightIssues(f, show: s)
        check(issues.contains(PreflightIssue(severity: .error, message: "Thiếu file: clip1", itemID: s.media[0].id)), "missing file error")
    }
    suite("preflight_display_audio_warning") {
        var f = cleanFacts(); f.videoRoute = AudioRouteFact(name: "LG TV", isDisplayAudio: true, present: true)
        let issues = preflightIssues(f, show: sampleShow())
        check(issues.contains(PreflightIssue(severity: .warning, message: "Âm thanh Video đang ra màn hình/TV: LG TV", itemID: nil)), "display audio warning")
    }
    suite("preflight_clean_only_info") {
        let issues = preflightIssues(cleanFacts(), show: sampleShow())
        check(issues == [PreflightIssue(severity: .info, message: "Nhớ bật Không làm phiền (Focus) và tắt Hot Corners", itemID: nil)], "only focus reminder")
    }
    suite("preflight_english") {
        let s = sampleShow(); var f = cleanFacts(); f.missingItems = [s.media[0].id]
        let m = preflightIssues(f, show: s, english: true).map(\.message)
        check(m.contains("Missing file: clip1"), "english missing")
        check(m.contains("Turn on Do Not Disturb (Focus) and turn off Hot Corners"), "english focus")
    }
    suite("preflight_misc") {
        let s = sampleShow(); var f = cleanFacts()
        f.hasExternalDisplay = false; f.freeDiskGB = 3.2; f.lowPowerMode = true; f.onBattery = true; f.mirroring = true
        f.musicRoute = AudioRouteFact(name: "Scarlett", isDisplayAudio: false, present: false)
        f.videoFPS = [s.media[0].id: 25]
        let m = preflightIssues(f, show: s).map(\.message)
        for expect in ["Chưa có màn chiếu (HDMI)", "Ổ đĩa sắp đầy (còn 3.2 GB)", "Đang bật Chế độ nguồn điện thấp", "Chưa cắm sạc",
                       "Đang bật phản chiếu màn hình (mirror)", "Không thấy thiết bị âm thanh: Scarlett",
                       "Video clip1 25/50 fps trên màn 60 Hz có thể hơi giật"] {
            check(m.contains(expect), "has: \(expect)")
        }
    }
}
