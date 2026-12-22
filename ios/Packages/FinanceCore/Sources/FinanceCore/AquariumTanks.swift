import Foundation

// 魚缸：日常缸一缸就是一類預算，水位是還剩預算的多少（花多少，水就少多少），這個月這一類每記一筆是一條小魚。
// 水淺、退潮只是畫面，什麼都不會掉。調缸就是真的把預算從一類移到另一類。

/// 一個日常缸現在的樣子。
public struct TankStatus: Identifiable, Hashable, Sendable {
    public enum Level: String, Sendable {
        /// 水還夠。
        case roomy
        /// 水淺了：花到預算的 crowdedPercent 以上。
        case crowded
        /// 退潮了：花的比預算多。
        case over
    }

    /// 哪一類。nil 是「這個月」那一缸（只訂了總預算，或都沒訂）。
    public let category: TxCategory?
    /// 這個月的預算。0 是沒訂（缸裡沒有水位）。
    public let budget: Int
    /// 這個月花了多少。
    public let spent: Int
    /// 這個月這一類記了幾筆。
    public let entries: Int
    public let level: Level
    /// 缸裡畫幾條小魚（最多 maxFishDrawn）。
    public let fishCount: Int

    public init(
        category: TxCategory?, budget: Int, spent: Int, entries: Int, params: AquariumParams = .standard
    ) {
        let cleanBudget = max(0, budget)
        let count = max(0, entries)
        self.category = category
        self.budget = cleanBudget
        self.spent = spent
        self.entries = count
        self.level = Self.level(budget: cleanBudget, spent: spent, crowdedPercent: params.crowdedPercent)
        self.fishCount = min(count, max(0, params.maxFishDrawn))
    }

    public var id: String { category?.id.uuidString ?? "month" }

    /// 花掉的佔預算百分之幾。超出時會大於 100；沒訂預算是 0。
    public var fillPercent: Int { Self.percent(budget: budget, spent: spent) }

    /// 水位：還剩預算的百分之幾，0 到 100。花超過了、沒訂預算都是 0。
    public var waterPercent: Int {
        guard budget > 0 else { return 0 }
        return min(100, max(0, left) * 100 / budget)
    }

    public var hasBudget: Bool { budget > 0 }

    /// 還剩多少。負的就是超出多少。
    public var left: Int { budget - spent }

    static func percent(budget: Int, spent: Int) -> Int {
        guard budget > 0 else { return 0 }
        return max(0, spent) * 100 / budget
    }

    static func level(budget: Int, spent: Int, crowdedPercent: Int) -> Level {
        guard budget > 0 else { return .roomy }
        if spent > budget { return .over }
        if percent(budget: budget, spent: spent) >= crowdedPercent { return .crowded }
        return .roomy
    }
}

public enum Tanks {
    /// 調缸一次移的錢，取到這麼多元。
    public static let moveStep = 100

    /// 目前這本帳這個月的日常缸。
    /// 有訂預算的分類一類一缸，最多 maxDailyTanks 缸，預算大的優先（一樣大照名字）。
    /// 一類都沒訂但有總預算：一缸「這個月」。都沒訂：一缸沒有水位的（budget 0），魚照樣在裡面。
    public static func daily(report: MonthReport, params: AquariumParams = .standard) -> [TankStatus] {
        if !report.categoryBudgets.isEmpty {
            var counts: [UUID: Int] = [:]
            for line in report.categories {
                counts[line.id] = line.count
            }
            let biggest = report.categoryBudgets.sorted { (a: CategoryBudgetStatus, b: CategoryBudgetStatus) -> Bool in
                if a.budget != b.budget { return a.budget > b.budget }
                return a.category.name < b.category.name
            }
            var tanks: [TankStatus] = []
            for item in biggest.prefix(max(1, params.maxDailyTanks)) {
                tanks.append(TankStatus(
                    category: item.category, budget: item.budget, spent: item.spent,
                    entries: counts[item.id] ?? 0, params: params
                ))
            }
            return tanks
        }
        let whole = TankStatus(
            category: nil, budget: report.budget?.budget ?? 0, spent: report.expense,
            entries: report.expenseCount, params: params
        )
        return [whole]
    }

    /// 這個缸現在能不能開：固定缸要有還在用的固定支出，儲蓄深海要有進行中的存錢。
    /// 水族館全 app 一份，所以給全部帳本的清單，哪一本有都算。
    public static func isAvailable(_ tank: SpecialTank, fixed: [FixedExpense], goals: [SavingsGoal]) -> Bool {
        switch tank {
        case .fixed: return fixed.contains { $0.endedOn == nil }
        case .deep: return goals.contains { $0.deletedAt == nil }
        }
    }

    // MARK: - 調缸

    /// 從這一缸最多能移多少：預算減已花，往下取到百位，不小於 0。
    /// 來源缸至少留 moveStep 的預算，不能整缸移光（預算變 0 等於不訂，那一類的缸會消失）。
    public static func moveLimit(from tank: TankStatus) -> Int {
        let free = min(tank.left, tank.budget - moveStep)
        return max(0, free / moveStep * moveStep)
    }

    /// 移完之後兩缸的新預算。amount 超過能移的就只移能移的；小於 0 當 0。總預算不變。
    public static func moved(from: TankStatus, to: TankStatus, amount: Int) -> (from: Int, to: Int) {
        let shift = min(max(0, amount), moveLimit(from: from))
        return (from: from.budget - shift, to: to.budget + shift)
    }

    /// 調缸要存的兩筆預算（先是移出的那一類，再是移入的那一類），下個月沿用。
    /// 兩缸都要是分類缸；沒有東西可以移就是空的。month 給這個月任一天。
    public static func moveBudgets(
        from: TankStatus, to: TankStatus, amount: Int, month: String, ledgerId: UUID?, now: Date
    ) -> [Budget] {
        guard let source = from.category, let target = to.category, source.id != target.id else { return [] }
        let result = moved(from: from, to: to, amount: amount)
        guard result.from != from.budget else { return [] }
        let start = AquariumMonths.key(month) + "-01"
        return [
            Budget(month: start, amount: result.from, createdAt: now, ledgerId: ledgerId, categoryId: source.id),
            Budget(month: start, amount: result.to, createdAt: now, ledgerId: ledgerId, categoryId: target.id),
        ]
    }
}
