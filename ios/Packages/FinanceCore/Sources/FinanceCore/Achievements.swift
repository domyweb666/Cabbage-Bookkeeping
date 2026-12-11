import Foundation

// 成就（多米 2026-12-10）。蔬菜家族好幾個 app 都要加，所以分成兩半：
// - Achievement 和 AchievementProgress 不認得記帳，任何 app 都能用同一套（之後可以整段搬進 VeggieKit）。
// - BaicaiAchievements 是白菜記帳自己的規則，全部從紀錄算出來，不另外存，所以刪了紀錄會跟著變、換手機也一樣。
// 解鎖過哪些、慶祝過哪些記在手機上（App 那邊的 AchievementSeen），這裡只算。

/// 一個成就：名字、怎麼拿到、圖示、目標和目前到哪。
public struct Achievement: Identifiable, Hashable, Sendable {
    /// 存在手機上的名字。改了會當成新的成就再慶祝一次，不要改。
    public let id: String
    public let title: String
    /// 怎麼拿到，鎖著的時候給人看。
    public let detail: String
    /// SF Symbols 名字。
    public let icon: String
    /// 要到多少才算拿到。
    public let goal: Int
    /// 目前到哪，超過目標也照實記。
    public let progress: Int
    /// 進度後面的單位，例如「天」「筆」。
    public let unit: String

    public init(id: String, title: String, detail: String, icon: String, goal: Int, progress: Int, unit: String) {
        self.id = id
        self.title = title
        self.detail = detail
        self.icon = icon
        self.goal = max(goal, 1)
        self.progress = max(progress, 0)
        self.unit = unit
    }

    public var isUnlocked: Bool { progress >= goal }
    /// 0 到 1，給進度條用。
    public var fraction: Double { min(Double(progress) / Double(goal), 1) }
}

/// 跟上次看過的比，哪些是新拿到的。
public enum AchievementProgress {
    /// 新拿到、還沒慶祝過的，照清單順序。
    public static func newlyUnlocked(_ items: [Achievement], seen: Set<String>) -> [Achievement] {
        items.filter { $0.isUnlocked && !seen.contains($0.id) }
    }

    /// 拿到幾個。
    public static func unlockedCount(_ items: [Achievement]) -> Int {
        items.filter(\.isUnlocked).count
    }
}

/// 白菜記帳的成就規則。只看自己手記的紀錄：固定支出自動記的、補的大概數字不算，免得不用記也拿得到。
public enum BaicaiAchievements {
    /// 連續記帳的天數門檻。
    public static let streakGoals = [3, 7, 30, 100]
    /// 筆數門檻。
    public static let countGoals = [100, 500]
    /// 寫了備註的筆數門檻。
    public static let noteGoal = 30

    public static func all(transactions: [Txn], budgets: [Budget], today: String, days: Days) -> [Achievement] {
        let handwritten = transactions.filter { $0.deletedAt == nil && $0.fixed == nil && $0.estimate == nil }
        let count = handwritten.count
        let streak = longestStreak(of: handwritten.map(\.occurredOn), days: days)
        var items = [
            Achievement(
                id: "first", title: "第一筆", detail: "記下第一筆紀錄。", icon: "leaf.fill",
                goal: 1, progress: count, unit: "筆"
            ),
        ]
        items += streakGoals.map { goal in
            Achievement(
                id: "streak\(goal)", title: "連續 \(goal) 天", detail: "連著 \(goal) 天，每天都記一筆。",
                icon: goal >= 30 ? "flame.fill" : "calendar", goal: goal, progress: streak, unit: "天"
            )
        }
        items += countGoals.map { goal in
            Achievement(
                id: "count\(goal)", title: "記了 \(goal) 筆", detail: "一共記下 \(goal) 筆紀錄。",
                icon: goal >= 500 ? "books.vertical.fill" : "book.fill", goal: goal, progress: count, unit: "筆"
            )
        }
        items += [
            Achievement(
                id: "notes", title: "寫下花在哪", detail: "有 \(noteGoal) 筆寫了買了什麼。", icon: "pencil.line",
                goal: noteGoal, progress: handwritten.filter { !$0.note.isEmpty }.count, unit: "筆"
            ),
            Achievement(
                id: "income", title: "第一筆收入", detail: "記下一筆收入。", icon: "banknote.fill",
                goal: 1, progress: handwritten.filter { $0.type == .income }.count, unit: "筆"
            ),
            Achievement(
                id: "budget", title: "訂了預算", detail: "訂一個每月預算。", icon: "target",
                goal: 1, progress: budgets.contains { $0.categoryId == nil && $0.amount > 0 } ? 1 : 0, unit: ""
            ),
            Achievement(
                id: "categoryBudget", title: "分類預算", detail: "幫一個分類訂預算。", icon: "square.grid.2x2.fill",
                goal: 1, progress: budgets.contains { $0.categoryId != nil && $0.amount > 0 } ? 1 : 0, unit: ""
            ),
            Achievement(
                id: "withinBudget", title: "守住一個月", detail: "有訂預算的一個月過完，花的沒有超過預算。",
                icon: "checkmark.seal.fill", goal: 1,
                progress: monthsWithinBudget(transactions: transactions, budgets: budgets, today: today, days: days),
                unit: "個月"
            ),
        ]
        return items
    }

    /// 最長連續幾天都有紀錄。同一天記幾筆都算一天。
    public static func longestStreak(of occurred: [String], days: Days) -> Int {
        let sorted = Set(occurred).sorted()
        var best = 0
        var run = 0
        var previous: String?
        for day in sorted {
            run = previous.map { days.adding(days: 1, to: $0) == day } == true ? run + 1 : 1
            best = max(best, run)
            previous = day
        }
        return best
    }

    /// 過完的月份裡，有訂預算、而且支出沒有超過的有幾個（每本帳分開算再加起來）。
    /// 每年一次的固定支出在預算裡是分 12 個月算的，這裡不算進去。
    public static func monthsWithinBudget(transactions: [Txn], budgets: [Budget], today: String, days: Days) -> Int {
        let thisMonth = days.monthStart(of: today)
        var spent: [UUID: [String: Int]] = [:]
        for row in transactions where row.deletedAt == nil && row.type == .expense && row.fixed?.isYearly != true {
            spent[row.ledgerKey, default: [:]][days.monthStart(of: row.occurredOn), default: 0] += row.amount
        }
        return spent.reduce(0) { total, entry in
            let ledgerBudgets = budgets.filter { $0.belongs(to: entry.key) }
            return total + entry.value.filter { month, amount in
                guard month < thisMonth, let budget = Budget.amount(for: month, in: ledgerBudgets) else { return false }
                return amount <= budget
            }.count
        }
    }
}
