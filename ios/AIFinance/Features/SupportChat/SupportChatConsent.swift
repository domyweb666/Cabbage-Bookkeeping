import Foundation

/// 第一次按傳送前要使用者同意：訊息文字會交給第三方 AI（Claude）自動分類。
/// App Store 審查準則 5.1.2(i)：個人資料交給第三方 AI 前要講清楚給誰、送什麼，並取得同意；只寫在隱私權政策不夠。
/// 同意只記在這支手機，問過一次就不再問；沒同意就不送，打好的字留在輸入框。
/// 這個檔只用 Foundation，測試 target 直接一起編（project.yml）
struct SupportChatConsent {
    /// 同意框的字。寫的要跟隱私權政策一致
    static let title = "傳送前先跟你說"
    static let message = "訊息會送到多米的網站 domyweb.org，文字再交給 Anthropic 的 Claude（AI）自動分類，圖不會拿去分類。"
        + "多米找問題時，可能把對話和圖交給寫程式用的 AI 工具。\n\n按「先不要」就不會送出。"
    static let agree = "同意並傳送"
    static let decline = "先不要"

    let appSlug: String
    var defaults: UserDefaults = .standard

    static func storageKey(appSlug: String) -> String {
        "supportChat.aiConsent.\(appSlug)"
    }

    var given: Bool {
        defaults.bool(forKey: Self.storageKey(appSlug: appSlug))
    }

    func give() {
        defaults.set(true, forKey: Self.storageKey(appSlug: appSlug))
    }
}
