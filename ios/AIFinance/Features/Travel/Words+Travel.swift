import FinanceCore
import SwiftUI

// 旅行帳本的字（多米 2026-12-25）。
//
// 詞彙表（補）
// | 東西或動作 | 定下來的名字 | 不叫 |
// |---|---|---|
// | 出國時開、用當地的錢記的一本 | 旅行帳本 | 外幣帳本、多幣別、錢包 |
// | 1 塊當地的錢等於多少台幣 | 匯率 | 換算率、牌價 |
// | 換成台幣大概多少 | 約 NT$… | 折合、等值、本位幣 |
//
// 名字叫 Trip 不叫 Travel：FinanceCore 已經有一個 Travel（算法），在 Words 裡面同名會撞到。

extension Words {
    enum Trip {
        static let title = "旅行帳本"
        static let add = "開旅行帳本"
        static let needsFull = "開旅行帳本要完整版。"
        static let namePrompt = "例如：東京五天"
        static let currency = "用哪一種錢"
        static let other = "其他"
        static let codePrompt = "三個英文字，例如 CHF"
        static let codeBad = "要三個英文字，例如 CHF。"
        static let rate = "匯率"
        static let rateEnd = "台幣"
        static let ratePrompt = "0.21"
        static let rateHint = "照你換錢的匯率填，之後可以改。"
        static let create = "開這一本"
        static let note = "這一本用當地的錢記，會幫你算約合台幣多少。"
        static let changeRate = "改匯率"
        static let rateWarning = "改了之後，整本的台幣金額會跟著重算。記下的當地金額不會動。"
        static let save = "存"
        static let wholeOnly = "只記整數，小數四捨五入"

        /// 匯率欄前面：「1 日圓 =」
        static func rateStart(_ currency: TravelCurrency) -> String { "1 \(currency.name) =" }

        /// 匯率欄下面，讓人確認有沒有填反：「1,000 日圓約 210 元」
        static func example(_ money: TravelMoney) -> String {
            "\(Money.grouped(exampleAmount)) \(money.currency.name)約 \(Money.grouped(money.twd(exampleAmount))) 元"
        }

        /// 舉例用的金額。
        static let exampleAmount = 1_000

        /// 「1 日圓 = 0.21 台幣」
        static func rateLine(_ money: TravelMoney) -> String {
            "1 \(money.currency.name) = \(FinanceCore.Travel.rateText(money.rateMicros)) \(rateEnd)"
        }

        /// 讀螢幕念匯率欄：「1 日圓等於多少台幣」
        static func rateField(_ currency: TravelCurrency) -> String { "1 \(currency.name)等於多少台幣" }

        /// 清單上的一種錢：「日圓 JPY」
        static func option(_ currency: TravelCurrency) -> String { "\(currency.name) \(currency.code)" }

        /// 「約 NT$252」
        static func about(_ twd: Int) -> String { "約 \(Money.twd(twd))" }

        /// 主畫面總額卡下面：「這個月約 NT$2,520」
        static func monthAbout(_ twd: Int) -> String { "這個月約 \(Money.twd(twd))" }

        /// 「整本 ¥48,000，約 NT$10,080」。local 是寫好的當地金額。
        static func whole(_ local: String, twd: Int) -> String { "整本 \(local)，約 \(Money.twd(twd))" }

        /// 帳本清單上一般的帳本：「這個月 NT$3,200」。amount 是寫好的金額。
        static func monthSpent(_ amount: String) -> String { "這個月 \(amount)" }

        /// 帳本清單上的旅行帳本：「這個月 ¥12,000，約 NT$2,520」
        static func monthSpent(_ amount: String, twd: Int) -> String { "這個月 \(amount)，約 \(Money.twd(twd))" }
    }
}
