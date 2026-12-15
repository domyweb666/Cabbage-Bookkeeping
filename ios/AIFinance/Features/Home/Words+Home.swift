import FinanceCore

// 主畫面 B（多米 2026-12-15）：上面一條（選單、月份、分析）、下面一顆記一筆、左上選單的字。

extension Words {
    enum Home {
        static let menu = "選單"
        static let closeMenu = "關掉選單"
        static let menuHint = "明細、分析、預算、成就和設定都在這裡"
        static let analysisHint = "看這個月花在哪裡"
        static let budget = "預算"

        /// 選單最上面的第二行：「12 月花了 18,420」。
        static func monthSpent(_ month: String, _ amount: Int) -> String {
            "\(month)花了 \(Money.grouped(amount))"
        }

        /// 選單「預算」右邊的小字：「還能花 11,580」或「超出 2,300」。
        static func budgetValue(_ status: BudgetStatus) -> String {
            "\(AnalysisText.homeBudgetLabel(status)) \(Money.grouped(AnalysisText.homeBudgetAmount(status)))"
        }
    }
}
