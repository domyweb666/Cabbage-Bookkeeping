import Foundation

// 分類預算（多米 2026-12-15：「每個人對不同東西的心理帳戶不同，設立總預算其實看不太出來」）。
// 每一類可以各訂一個每月預算。跟總預算存在同一張表，多一欄寫是哪一類，規則也一樣：
// 每改一次新增一筆，舊的月份用當時的數字，0 代表那一類不訂。
// 定義寫在 .analytics/05 的 M2、M12，兩邊要一起改。

extension Budget {
    /// 某個月各分類訂的預算。每一類取最新的一筆；沒訂、改成 0 的不在裡面。
    public static func categoryAmounts(for month: String, in budgets: [Budget]) -> [UUID: Int] {
        var newest: [UUID: Budget] = [:]
        for budget in budgets where budget.month <= month {
            guard let category = budget.categoryId else { continue }
            // 同一類留比較新的那筆；一樣新就留後面讀到的。
            if let kept = newest[category], (kept.month, kept.createdAt) > (budget.month, budget.createdAt) { continue }
            newest[category] = budget
        }
        return newest.compactMapValues { $0.amount > 0 ? $0.amount : nil }
    }

    /// 整個月照哪個數字算：有訂總預算就用總預算；沒訂總預算但有訂分類，就用各分類加起來。兩種都沒有是 nil。
    /// 這樣只訂分類的人，明細頁、分析頁、小工具的「還能花」也都有數字。
    public static func monthAmount(for month: String, in budgets: [Budget]) -> Int? {
        if let total = amount(for: month, in: budgets) { return total }
        let sum = categoryAmounts(for: month, in: budgets).values.reduce(0, +)
        return sum > 0 ? sum : nil
    }
}

/// 一類的預算用到哪裡了。
public struct CategoryBudgetStatus: Identifiable, Hashable, Sendable {
    public let category: TxCategory
    public let budget: Int
    /// 那個月這一類記的支出，跟分析頁「花在哪一類」那一類的金額是同一個數字（含一次性、含自動記的固定支出）。
    public let spent: Int

    public init(category: TxCategory, budget: Int, spent: Int) {
        self.category = category
        self.budget = budget
        self.spent = spent
    }

    public var id: UUID { category.id }
    /// 還剩多少。負的就是超出多少。
    public var left: Int { budget - spent }
    public var isOver: Bool { spent > budget }
}

extension Analysis {
    /// 某個月有訂預算的每一類（M12）。lines 是 report 算好的分類金額，花了多少直接拿它的，兩邊才不會對不起來。
    /// 預算掛在畫面上看到的那一類：紀錄先照 CategoryBook 對到分類（找不到的算「其他」），再跟那一類的預算比。
    /// 排序：超出最多的在前；沒超出的，剩的比例少的在前。
    public static func categoryBudgets(
        month: String, lines: [CategoryLine], budgets: [Budget], book: CategoryBook
    ) -> [CategoryBudgetStatus] {
        let amounts = Budget.categoryAmounts(for: month, in: budgets)
        guard !amounts.isEmpty else { return [] }
        var spent: [UUID: Int] = [:]
        for line in lines { spent[line.id] = line.total }
        var result: [CategoryBudgetStatus] = []
        for (id, amount) in amounts {
            // 只有支出分類能訂。
            guard let category = book.find(id), category.kind == .expense else { continue }
            result.append(CategoryBudgetStatus(category: category, budget: amount, spent: spent[id] ?? 0))
        }
        result.sort { (a: CategoryBudgetStatus, b: CategoryBudgetStatus) -> Bool in
            comesFirst(a, b)
        }
        return result
    }

    static func comesFirst(_ a: CategoryBudgetStatus, _ b: CategoryBudgetStatus) -> Bool {
        if a.isOver != b.isOver { return a.isOver }
        if a.isOver {
            if a.left != b.left { return a.left < b.left }
        } else {
            // 比「剩的佔預算多少」。交叉相乘，不用小數。
            let x = a.left * b.budget
            let y = b.left * a.budget
            if x != y { return x < y }
        }
        return a.category.name < b.category.name
    }
}

/// 預算視窗上填的字：整個月一格，每一類一格。空白就是不訂；打了看不懂的字不能存。
public struct BudgetDraft: Hashable, Sendable {
    /// 整個月那一格。
    public var total: String
    /// 每一類那一格。空白的不放在裡面，這樣「填了又刪掉」跟「沒碰過」是一樣的。
    public private(set) var categories: [UUID: String]

    /// 從存好的數字開始。
    public init(total: Int? = nil, categories: [UUID: Int] = [:]) {
        self.total = total.map { String($0) } ?? ""
        self.categories = categories.mapValues { String($0) }
    }

    public func text(of category: UUID) -> String { categories[category] ?? "" }

    public mutating func set(_ text: String, for category: UUID) {
        categories[category] = text.isEmpty ? nil : text
    }

    /// 一格換成金額：空白或 0 是不訂（0），看不懂是 nil。
    public static func amount(of text: String) -> Int? {
        let trimmed = text.trimmingCharacters(in: .whitespaces)
        if trimmed.isEmpty { return 0 }
        if let value = Money.parse(trimmed) { return value }
        // 半形、全形的 0。
        let zeros = trimmed.unicodeScalars.allSatisfy { $0.value == 0x30 || $0.value == 0xFF10 }
        return zeros ? 0 : nil
    }

    public var totalAmount: Int? { Self.amount(of: total) }

    /// 每一類的金額，不訂的是 0。看不懂的那格不在裡面。
    public var categoryAmounts: [UUID: Int] {
        categories.compactMapValues { Self.amount(of: $0) }
    }

    /// 各類加起來。
    public var categorySum: Int { categoryAmounts.values.reduce(0, +) }

    /// 每一格都看得懂才能存。
    public var isValid: Bool {
        totalAmount != nil && categories.values.allSatisfy { Self.amount(of: $0) != nil }
    }

    /// 整個月那一格填了，但比各類加起來少：差多少。沒填、沒有比較少都是 nil。只提醒，不擋。
    public var shortfall: Int? {
        guard let total = totalAmount, total > 0, categorySum > total else { return nil }
        return categorySum - total
    }
}
