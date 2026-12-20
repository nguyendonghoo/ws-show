import Foundation
import Observation

enum Lang: String, CaseIterable { case en, vi }

/// App-wide language (EN default, VI optional). Views re-render when it changes.
@MainActor
@Observable
final class Localizer {
    static let shared = Localizer()
    var lang: Lang = Lang(rawValue: UserDefaults.standard.string(forKey: "lang") ?? "en") ?? .en {
        didSet { UserDefaults.standard.set(lang.rawValue, forKey: "lang"); NotificationCenter.default.post(name: .init("wsshow.langChanged"), object: nil) }
    }
}

/// Pick the English or Vietnamese string for the current language.
@MainActor
func L(_ en: String, _ vi: String) -> String { Localizer.shared.lang == .en ? en : vi }
