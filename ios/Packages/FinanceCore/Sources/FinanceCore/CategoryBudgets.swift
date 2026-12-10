import Foundation

/// 一類這個月的預算用了多少（多米 2026-12-10：加入當月分類預算）。
public struct CategoryBudgetLine: Identifiable, Hashable, Sendable {
    public let category: TxCategory
    public let budget: Int
    /// 這個月這一類記了多少，含固定支出自動記的。
    public let spent: Int

    public var id: UUID { category.id }
    /// 還剩多少，超過是負的。
    public var left: Int { budget - spent }
    /// 用掉幾成，0 到 1，超過也算 1，給進度條用。
    public var fraction: Double { budget > 0 ? min(Double(spent) / Double(budget), 1) : 0 }
    public var isOver: Bool { spent > budget }
}

public enum CategoryBudgets {
    /// 有訂預算的支出分類，照分類順序排。分類被刪掉或藏起來就不列。
    public static func lines(
        month: String, transactions: [Txn], budgets: [Budget], book: CategoryBook, days: Days
    ) -> [CategoryBudgetLine] {
        let key = days.monthStart(of: month)
        let ids = Set(budgets.compactMap(\.categoryId))
        guard !ids.isEmpty else { return [] }
        let spentById = Dictionary(
            transactions
                .filter { $0.deletedAt == nil && $0.type == .expense && days.monthStart(of: $0.occurredOn) == key }
                .map { ($0.categoryId, $0.amount) },
            uniquingKeysWith: +
        )
        return book.choices(.expense, keeping: nil).compactMap { category in
            guard ids.contains(category.id),
                  let amount = Budget.amount(for: key, category: category.id, in: budgets) else { return nil }
            return CategoryBudgetLine(category: category, budget: amount, spent: spentById[category.id] ?? 0)
        }
    }

    /// 某一類這個月的預算，沒訂是 nil。
    public static func amount(for category: UUID, month: String, budgets: [Budget], days: Days) -> Int? {
        Budget.amount(for: days.monthStart(of: month), category: category, in: budgets)
    }
}
