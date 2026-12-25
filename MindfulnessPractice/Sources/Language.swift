import Foundation

/// The language the whole app is shown in. It follows the narration voice: choosing a
/// 中文 voice in Settings switches every screen to Chinese, an English voice switches back.
enum AppLanguage {
    case en, zh

    /// Pick the right wording. Both languages sit side by side at the call site, so a new
    /// string can't be added in one language only.
    func t(_ en: String, _ zh: String) -> String { self == .zh ? zh : en }

    /// "10 mins" / "10 分钟"
    func minutes(_ seconds: Double) -> String {
        let m = Int((seconds / 60).rounded())
        return t("\(m) mins", "\(m) 分钟")
    }

    var locale: Locale { Locale(identifier: self == .zh ? "zh-Hans" : "en") }
}
