import FinanceCore
import Foundation

// 分帳的字（共用帳本裡，完整版的功能）。草稿在 docs/分帳結算-程式介面-2026-12-25.md，還沒給多米逐字看。
//
// 詞彙表（補）
// | 東西或動作 | 定下來的名字 | 不叫 |
// |---|---|---|
// | 算誰該給誰 | 分帳 | 拆帳、AA、結算 |
// | 這段時間的算完了 | 結清 | 結算、清帳、對帳（對帳是另一個功能） |
// | 取消一次結清 | 收回 | 撤銷、還原 |

extension Words {
    enum Split {
        static let title = "分帳"
        static let forSplit = "分帳要完整版。"
        /// 被邀請的人點分帳、自己和開這本帳的人都沒買時，付費頁最上面那一句。
        static let forSplitGuest = "分帳要完整版。開這本帳的人買了，大家都能用。"
        static let me = "我"
        static let former = "已離開的成員"

        static let peopleHeader = "每個人付了多少"
        static let transfersHeader = "誰給誰"

        static let settle = "結清"
        static let undo = "收回上次結清"
        static let undoTitle = "收回上次結清？"
        static let undoConfirm = "收回"

        static let untouched = "你不用給，也不用收"
        static let noExpense = "這本還沒有支出，記了之後會算給你們看。"
        static let even = "大家付的一樣多，不用互相給。"
        static let allSettled = "都結清了。之後記的會重新算。"
        static let alone = "邀請別人一起記之後，這裡會算誰該給誰。"
        static let drifted = "上次結清之後，那段時間的帳有變動。要收回重新結清嗎？"
        static let rule = "誰記的就算誰付的，大家平分。收入不算。"

        /// 金額後面的字。分帳開的是旅行帳本時是當地的錢的名字（SplitBoard 一建好就設），平常是元。
        static var unit = "元"
        static func yuan(_ amount: Int) -> String { "\(Money.grouped(amount)) \(unit)" }

        static func iGive(_ name: String, _ amount: Int) -> String { "你要給\(name) \(yuan(amount))" }
        static func iGet(_ name: String, _ amount: Int) -> String { "\(name)要給你 \(yuan(amount))" }
        static func iGiveTotal(_ amount: Int) -> String { "你一共要給 \(yuan(amount))" }
        static func iGetTotal(_ amount: Int) -> String { "你一共可以收 \(yuan(amount))" }

        /// 「小美 給 阿明 120 元」
        static func transfer(_ from: String, _ to: String, _ amount: Int) -> String {
            "\(from) 給 \(to) \(yuan(amount))"
        }

        /// 「付了 1,200 元　該分攤 1,400 元」。離開的人不分攤，只寫付了多少。
        static func paid(_ paid: Int, share: Int?) -> String {
            guard let share else { return "付了 \(yuan(paid))" }
            return "付了 \(yuan(paid))　該分攤 \(yuan(share))"
        }

        static func settleTitle(_ day: String) -> String { "結清到 \(Days.slash(day))？" }
        static func settleMessage(_ day: String) -> String {
            "\(Days.slash(day)) 以前的支出之後不會再算。錢請你們自己轉，這裡只幫忙記。"
        }
        static func undoMessage(_ day: String) -> String {
            "收回之後，\(Days.slash(day)) 以前的支出會重新算進來。"
        }

        static func counted(through day: String, count: Int, total: Int) -> String {
            "算到 \(Days.slash(day))，一共 \(count) 筆、\(yuan(total))"
        }
        static func lastSettled(_ day: String) -> String { "上次結清到 \(Days.slash(day))" }
        static func fixedSkipped(_ count: Int) -> String { "固定支出自動記的 \(count) 筆沒有算進來。" }
    }
}
