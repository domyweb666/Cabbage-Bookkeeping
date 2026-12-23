import VeggieKit

// 完整版的字。改承諾的句子（付一次、不用買、不再有廣告）要先給多米看過。
//
// 詞彙表（補）
// | 東西或動作 | 定下來的名字 | 不叫 |
// |---|---|---|
// | 付費版 | 完整版 | 進階版、Pro、會員 |
// | 付錢 | 購買 | 解鎖、升級 |

extension Words {
    enum Store {
        static let title = "完整版"
        static let headline = "付一次，沒有月費"
        static let share = "開共用帳本，邀另一半或室友一起記。他們不用買。"
        static let noAds = "明細和分析頁不再有廣告。"
        static let free = "沒買也能照常記帳、養魚、匯出。"
        static let forInvite = "開共用帳本要完整版。"
        static let inviteNote = "開共用帳本要完整版，被邀請的人不用買。"

        static let buy = "購買"
        static let retry = "再試一次"
        static let notNow = "先不用"
        static let owned = "已購買"
        static let thanks = "你已經有完整版了。"
        static let settingsNote = "拿掉廣告，還能開共用帳本。"

        static let noPrice = "現在讀不到價格。確認網路後再試一次。"
        static let pending = "還沒扣款，等家長同意。同意之後會自動開通。"
        static let blocked = "沒有扣款。這支手機關掉了 App 內購買，到系統的「設定」›「螢幕使用時間」打開。"
        static let failed = "沒有完成購買。如果已經扣款，按下面的「恢復購買」。"
        static let restored = VeggieText.restored
        static let restoreNothing = VeggieText.restoreNothing
            + "。用別的 Apple 帳號買的話，先到 App Store 換成那個帳號再試。"
        static let restoreFailed = VeggieText.restoreFailed

        static func buyButton(_ price: String) -> String { "\(buy)　\(price)" }
    }
}
