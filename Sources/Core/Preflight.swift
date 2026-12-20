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

func preflightIssues(_ f: PreflightFacts, show: Show) -> [PreflightIssue] {
    var out: [PreflightIssue] = []
    let name = { (id: UUID) in show.item(id)?.name ?? "?" }
    for id in f.missingItems { out.append(.init(severity: .error, message: "Thiếu file: \(name(id))", itemID: id)) }
    for id in f.undecodable { out.append(.init(severity: .error, message: "Không phát được: \(name(id))", itemID: id)) }
    if f.mirroring { out.append(.init(severity: .error, message: "Đang bật phản chiếu màn hình (mirror)", itemID: nil)) }
    for (label, r) in [("Video", f.videoRoute), ("Nhạc nền", f.musicRoute)] {
        if !r.present { out.append(.init(severity: .error, message: "Không thấy thiết bị âm thanh: \(r.name)", itemID: nil)) }
        else if r.isDisplayAudio { out.append(.init(severity: .warning, message: "Âm thanh \(label) đang ra màn hình/TV: \(r.name)", itemID: nil)) }
    }
    if !f.hasExternalDisplay { out.append(.init(severity: .warning, message: "Chưa có màn chiếu (HDMI)", itemID: nil)) }
    if f.freeDiskGB < 5 { out.append(.init(severity: .warning, message: "Ổ đĩa sắp đầy (còn \(String(format: "%.1f", f.freeDiskGB)) GB)", itemID: nil)) }
    if f.lowPowerMode { out.append(.init(severity: .warning, message: "Đang bật Chế độ nguồn điện thấp", itemID: nil)) }
    if f.onBattery { out.append(.init(severity: .warning, message: "Chưa cắm sạc", itemID: nil)) }
    for id in f.linkedOnExternalVolume {
        out.append(.init(severity: .warning, message: "File liên kết nằm trên ổ ngoài: \(name(id))", itemID: id))
    }
    if let hz = f.externalRefreshHz, abs(hz - 60) < 1 {
        for (id, fps) in f.videoFPS.sorted(by: { name($0.key) < name($1.key) }) where abs(fps - 25) < 0.5 || abs(fps - 50) < 0.5 {
            out.append(.init(severity: .info, message: "Video \(name(id)) 25/50 fps trên màn 60 Hz có thể hơi giật", itemID: id))
        }
    }
    out.append(.init(severity: .info, message: "Nhớ bật Không làm phiền (Focus) và tắt Hot Corners", itemID: nil))
    return out
}
