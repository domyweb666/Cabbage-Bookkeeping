import FinanceCore
import Foundation

/// 當月分類預算（多米 2026-12-10）。LedgerModel 已經快到檔案長度上限，另外放一個檔。
extension LedgerModel {
    /// 這個月（或指定月份）有訂預算的分類，各用了多少。
    func categoryBudgets(month: String? = nil) -> [CategoryBudgetLine] {
        CategoryBudgets.lines(
            month: month ?? today, transactions: transactions, budgets: budgets, book: book, days: days
        )
    }

    /// 某一類這個月起的預算，沒訂是 nil。
    func categoryBudget(_ category: UUID) -> Int? {
        CategoryBudgets.amount(for: category, month: today, budgets: budgets, days: days)
    }
}
