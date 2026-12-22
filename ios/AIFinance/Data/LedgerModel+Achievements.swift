import FinanceCore
import Foundation

// 成就要看的數字（多米 2026-12-15）。放在另一個檔：LedgerModel.swift 快到 SwiftLint 的 700 行上限了。

extension LedgerModel {
    /// 把現在的資料數一遍。紀錄和預算是全部帳本一起算，共用帳本裡別人記的不算；
    /// 固定支出、存錢這個檔只拿得到目前這本的，別本設的要換到那本才會算到（拿到之後不收回，所以換回來也還在）。
    /// 掃過幾張發票、匯出過幾次、長按過版本號不在資料庫裡，由 AchievementCenter 給。
    func achievementSnapshot(invoices: Int, exports: Int, versionCopied: Bool) -> AchievementSnapshot {
        let extras = AchievementExtras(
            fixedItems: activeFixedCount,
            ledgers: ledgerList.count,
            invoices: invoices,
            exports: exports,
            versionCopied: versionCopied,
            savingsStarted: savingsGoal != nil,
            savingsReached: savings?.isReached ?? false
        )
        return AchievementSnapshot(
            transactions: myTransactions, budgets: allBudgets, book: book, today: today, days: days, extras: extras
        )
    }
}
