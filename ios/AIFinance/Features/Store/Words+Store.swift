import Foundation
import VeggieKit

// 完整版的字。付費頁的承諾句多米 2026-12-23 逐字定的（docs/收費規劃-2026-12-23.md），要改先給他看。
// 價格和試用天數都從 App Store 來，這裡不寫數字。
//
// 詞彙表（補）
// | 東西或動作 | 定下來的名字 | 不叫 |
// |---|---|---|
// | 付費版 | 完整版 | 進階版、Pro、會員 |
// | 付錢 | 訂閱 | 解鎖、升級 |

extension Words {
    enum Store {
        static let title = "完整版"
        static let share = "開共用帳本，邀另一半或室友一起記。他們不用訂閱。"
        static let trends = "看一整年的錢花在哪，最近哪一類變多。要先記滿六個月。"
        static let free = "沒訂閱也能照常記帳、養魚、匯出。"
        static let forInvite = "開共用帳本要完整版。"
        static let inviteNote = "開共用帳本要完整版，被邀請的人不用訂閱。"

        static let subscribe = "訂閱"
        static let retry = "再試一次"
        static let notNow = "先不用"
        static let subscribed = "訂閱中"
        static let expired = "已到期"
        static let manage = "管理訂閱"
        static let thanks = "你已經有完整版了。"
        static let settingsNote = "可以開共用帳本，邀人一起記。"
        static let terms = "使用條款"

        static let noPrice = "現在讀不到價格。確認網路後再試一次。"
        static let pending = "還沒扣款，等家長同意。同意之後會自動開通。"
        static let blocked = "沒有扣款。這支手機關掉了 App 內購買，到系統的「設定」›「螢幕使用時間」打開。"
        static let failed = "沒有完成購買。如果已經扣款，按下面的「恢復購買」。"
        static let restored = VeggieText.restored
        static let restoreExpired = "找到你的訂閱，已經到期了。重新訂閱就會接上。"
        static let restoreNothing = VeggieText.restoreNothing
            + "。用別的 Apple 帳號買的話，先到 App Store 換成那個帳號再試。"
        static let restoreFailed = VeggieText.restoreFailed

        static func each(_ plan: FullPlan) -> String {
            switch plan {
            case .yearly: "每年"
            case .monthly: "每月"
            }
        }

        static func tryButton(_ trial: FullTrial) -> String {
            switch trial {
            case .days(let count): "免費試用 \(count) 天"
            case .months(let count): "免費試用 \(count) 個月"
            case .years(let count): "免費試用 \(count) 年"
            }
        }

        /// 按下去之後會怎麼扣款。試用過的人不提試用。
        static func charge(_ offer: FullOffer) -> String {
            let start = offer.trial == nil ? "" : "試用結束後，"
            return "\(start)\(each(offer.plan))自動扣 \(offer.price)，隨時可以在 Apple 帳號的「訂閱」取消。"
        }
    }
}

/// 付費頁的連結。隱私權政策的網址只寫在 DesignSystem/Veggie.swift 的 privacyURL。
/// 送審前兩個都要有：Apple 要求訂閱的付費頁點得開條款和隱私權政策。
enum StoreLinks {
    /// 使用條款的公開網址。還沒有網頁，是 nil 時付費頁不放這個連結，不放點不開的。
    static let terms: URL? = nil
    /// 是 nil 時改開 App 裡的隱私說明。
    static let privacy = VeggieConfig.baicai.privacyURL
}
