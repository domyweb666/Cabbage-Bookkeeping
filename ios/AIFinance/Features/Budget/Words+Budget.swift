import FinanceCore

// 預算視窗、明細頁總額卡、分析頁「分類預算」卡上的字（多米 2026-12-15）。
// 有數字的句子在 FinanceCore/AnalysisText.swift 的 F2 和 L。
// 注意：在這個 extension 裡寫 Budget 指的是 Words.Budget，不是 FinanceCore 的那個預算型別。

extension Words.Budget {
    /// 預算視窗每一類那張卡的小標；分析頁那張卡也叫這個。
    static let categories = "每一類的預算"
    static let categoriesNote = "每一類最多想花多少，寫在右邊。不想訂的就空著。"
    /// 預算視窗整個月那張卡的小標。
    static let month = "整個月"
    /// 金額那一格沒填的時候。
    static let none = "不訂"
    /// 明細頁總額卡、分析頁分類預算卡上的入口。
    static let edit = "改預算"
    static let editHint = "點兩下改預算"
    /// 還沒訂分類預算時，「還能花」那張卡最下面的引導。
    static let perCategory = "也可以每一類各訂一個"

    static let clearTitle = "不訂預算？"
    static let clearMessage = "整個月和每一類的預算都會清掉。之前月份的不變。"
    static let clearConfirm = "全部清掉"

    /// 讀螢幕的人聽到的輸入格：「飲食的預算」。
    static func field(_ name: String) -> String { "\(name)的預算" }
    static let monthField = "整個月的預算"

    /// 明細頁總額卡整張念成一句：本月支出 NT$38,259，超出 NT$18,259，預算 NT$20,000。
    static func cardSpoken(expense: Int, status: BudgetStatus) -> String {
        let total = Words.Ledger.monthSpoken(total: expense, budget: AnalysisText.homeBudget(status))
        return "\(total)，\(AnalysisText.homeBudgetTotal(status))"
    }
}
