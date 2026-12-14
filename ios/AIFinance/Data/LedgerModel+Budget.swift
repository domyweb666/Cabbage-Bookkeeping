import FinanceCore
import Foundation

// 訂預算：整個月的總預算，和每一類各一個（多米 2026-12-15）。
// 兩種存在同一張表，每改一次新增一筆，舊的月份繼續用當時的數字；金額沒變的不寫。
// 算法在 FinanceCore 的 CategoryBudget.swift。

extension LedgerModel {
    /// 預算從哪個月起生效：今天那個月。
    private var budgetMonth: String { days.monthStart(of: today) }

    /// 這個月自己訂的總預算，沒訂是 nil。
    var monthBudget: Int? { Budget.amount(for: budgetMonth, in: budgets) }

    /// 這個月各分類訂的預算，沒訂的不在裡面。
    var categoryBudgets: [UUID: Int] { Budget.categoryAmounts(for: budgetMonth, in: budgets) }

    /// 這個月有沒有訂任何預算（整個月的或某一類的）。
    var hasAnyBudget: Bool { monthBudget != nil || !categoryBudgets.isEmpty }

    /// 預算視窗上列的分類：記一筆看得到的支出分類，後面補上訂了預算但已經沒顯示的。
    /// 不補的話，那一類的預算還在算，卻沒有地方可以改。
    var budgetCategories: [TxCategory] {
        let shown = book.shown(of: .expense)
        let listed = Set(shown.map(\.id))
        var extra: [TxCategory] = []
        for id in categoryBudgets.keys where !listed.contains(id) {
            if let category = book.find(id), category.kind == .expense { extra.append(category) }
        }
        extra.sort { $0.name < $1.name }
        return shown + extra
    }

    /// 訂這個月起的總預算。0 代表不訂。各分類訂的不動。
    func setBudget(_ amount: Int) -> Bool {
        saveBudgets(total: amount, categories: [:])
    }

    /// 預算視窗按「存預算」：整個月的和各分類的一次存，有變的才寫。全部存成了畫面才變，存不成就全部不動。
    /// total 是 nil 代表不動總預算；categories 裡沒列到的分類不動；金額 0 代表那一格不訂。
    func saveBudgets(total: Int?, categories: [UUID: Int]) -> Bool {
        guard !loadFailed else { return false }
        let month = budgetMonth
        let now = Date()
        var changes: [Budget] = []
        if let total, total != (monthBudget ?? 0) {
            changes.append(Budget(month: month, amount: max(0, total), createdAt: now, ledgerId: currentLedgerId))
        }
        let current = categoryBudgets
        for (id, amount) in categories {
            // 只有支出分類能訂。
            guard amount != (current[id] ?? 0), book.find(id)?.kind == .expense else { continue }
            changes.append(Budget(
                month: month, amount: max(0, amount), createdAt: now, ledgerId: currentLedgerId, categoryId: id
            ))
        }
        // 什麼都沒變就不寫。
        guard !changes.isEmpty else { return true }
        do {
            try store.save(changes)
        } catch {
            fail(Words.Failure.saveToast)
            return false
        }
        allBudgets += changes
        changed()
        publish()
        Haptics.saved()
        return true
    }

    /// 不訂預算：整個月的和每一類的都改成不訂。之前的月份照舊。
    func clearBudgets() -> Bool {
        saveBudgets(total: 0, categories: categoryBudgets.mapValues { _ in 0 })
    }
}
