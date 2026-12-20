import Foundation

enum Severity { case error, warning, info }

struct PreflightIssue: Equatable {
    var severity: Severity
    var message: String
    var itemID: UUID?
}

struct AudioRouteFact {
    var name: String
    var isDisplayAudio: Bool
    var present: Bool
}

struct PreflightFacts {
    var missingItems: [UUID]
    var undecodable: [UUID]
    var hasExternalDisplay: Bool
    var externalRefreshHz: Double?
    var videoFPS: [UUID: Double]
    var videoRoute: AudioRouteFact
    var musicRoute: AudioRouteFact
    var freeDiskGB: Double
    var lowPowerMode: Bool
    var onBattery: Bool
    var mirroring: Bool
    var linkedOnExternalVolume: [UUID]
}

func preflightIssues(_ f: PreflightFacts, show: Show, english: Bool = false) -> [PreflightIssue] {
    var out: [PreflightIssue] = []
    let t = { (en: String, vi: String) in english ? en : vi }
    let name = { (id: UUID) in show.item(id)?.name ?? "?" }
    for id in f.missingItems { out.append(.init(severity: .error, message: t("Missing file: ", "Thiếu file: ") + name(id), itemID: id)) }
    for id in f.undecodable { out.append(.init(severity: .error, message: t("Cannot play: ", "Không phát được: ") + name(id), itemID: id)) }
    if f.mirroring { out.append(.init(severity: .error, message: t("Display mirroring is on", "Đang bật phản chiếu màn hình (mirror)"), itemID: nil)) }
    for (label, r) in [("Video", f.videoRoute), (t("Music", "Nhạc nền"), f.musicRoute)] {
        if !r.present { out.append(.init(severity: .error, message: t("Audio device not found: ", "Không thấy thiết bị âm thanh: ") + r.name, itemID: nil)) }
        else if r.isDisplayAudio { out.append(.init(severity: .warning, message: t("\(label) audio goes to a display/TV: ", "Âm thanh \(label) đang ra màn hình/TV: ") + r.name, itemID: nil)) }
    }
    if !f.hasExternalDisplay { out.append(.init(severity: .warning, message: t("No output display (HDMI)", "Chưa có màn chiếu (HDMI)"), itemID: nil)) }
    if f.freeDiskGB < 5 { out.append(.init(severity: .warning, message: t("Disk almost full (", "Ổ đĩa sắp đầy (còn ") + String(format: "%.1f", f.freeDiskGB) + t(" GB free)", " GB)"), itemID: nil)) }
    if f.lowPowerMode { out.append(.init(severity: .warning, message: t("Low Power Mode is on", "Đang bật Chế độ nguồn điện thấp"), itemID: nil)) }
    if f.onBattery { out.append(.init(severity: .warning, message: t("Not plugged in to power", "Chưa cắm sạc"), itemID: nil)) }
    for id in f.linkedOnExternalVolume {
        out.append(.init(severity: .warning, message: t("Linked file is on an external drive: ", "File liên kết nằm trên ổ ngoài: ") + name(id), itemID: id))
    }
    if let hz = f.externalRefreshHz, abs(hz - 60) < 1 {
        for (id, fps) in f.videoFPS.sorted(by: { name($0.key) < name($1.key) }) where abs(fps - 25) < 0.5 || abs(fps - 50) < 0.5 {
            out.append(.init(severity: .info, message: "Video \(name(id)) " + t("25/50 fps on a 60 Hz display may judder", "25/50 fps trên màn 60 Hz có thể hơi giật"), itemID: id))
        }
    }
    out.append(.init(severity: .info, message: t("Turn on Do Not Disturb (Focus) and turn off Hot Corners", "Nhớ bật Không làm phiền (Focus) và tắt Hot Corners"), itemID: nil))
    return out
}
