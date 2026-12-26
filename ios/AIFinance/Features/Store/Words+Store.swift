import Foundation
import VeggieKit

// 完整版的字。功能名稱跟各頁用的一樣，多一項完整版功能就在付費頁多列一項（docs/收費規劃-2026-12-23.md）。
// 價格從 App Store 來，這裡不寫數字。
//
// 詞彙表（補）
// | 東西或動作 | 定下來的名字 | 不叫 |
// |---|---|---|
// | 付費版 | 完整版 | 進階版、Pro、會員 |
// | 付錢 | 購買 | 解鎖、升級、訂閱 |

extension Words {
    enum Store {
        static let title = "完整版"
        static let headline = "付一次，之後都能用。"
        /// 付費頁列的功能。只列已經做好的，做好一項加一項。
        static let share = "自己開共用帳本"
        static let split = Words.Split.title
        static let scan = "掃發票"
        static let reminder = Words.FixedReminder.title
        static let savings = "同時存好幾筆錢"
        static let travel = Words.Trip.title
        static let tank = "夜光魚缸"
        static let watch = "Apple Watch 記帳"
        static let trend = Words.LongView.trendTitle
        static let yearReview = Words.LongView.yearTitle
        static let forInvite = "開共用帳本要完整版。"
        static let inviteNote = "開共用帳本要完整版，被邀請的人不用買。"

        static let buy = "購買"
        static let retry = "再試一次"
        static let notNow = "先不用"
        static let owned = "已購買"
        static let thanks = "你已經有完整版了。"
        static let terms = "使用條款"

        static let noPrice = "現在讀不到價格。確認網路後再試一次。"
        static let pending = "還沒扣款，等家長同意。同意之後會自動開通。"
        static let blocked = "沒有扣款。這支手機關掉了 App 內購買，到系統的「設定」›「螢幕使用時間」打開。"
        static let failed = "沒有完成購買。如果已經扣款，按下面的「恢復購買」。"
        static let restored = VeggieText.restored
        static let restoreNothing = VeggieText.restoreNothing
            + "。用別的 Apple 帳號買的話，先到 App Store 換成那個帳號再試。"
        static let restoreFailed = VeggieText.restoreFailed

        /// 購買鈕：「購買」後面接 App Store 給的價格。
        static func buyButton(_ price: String) -> String { "\(buy)　\(price)" }
    }
}

/// 付費頁的連結和開關。隱私權政策的網址只寫在 DesignSystem/Veggie.swift 的 privacyURL。
enum StoreLinks {
    /// 使用條款的公開網址。還沒有網頁，是 nil 時付費頁不放這個連結，不放點不開的。
    static let terms: URL? = nil
    /// 是 nil 時改開 App 裡的隱私說明。
    static let privacy = VeggieConfig.baicai.privacyURL
    /// 這一版有沒有包手錶 app（project.yml 的 BaicaiHasWatch，跟著環境變數 BAICAI_WATCH）。沒包就不在付費頁列。
    static let hasWatch = Bundle.main.object(forInfoDictionaryKey: "BaicaiHasWatch") as? String == "1"
}
