import Foundation

// 如果少花一點：從分析頁「還能花」那張卡進去。拿最近幾個月平常花的當起點，每類往下調、固定支出關掉，
// 看一個月少花多少、一年差多少。只做加減和乘 12，不碰報酬率。
// 結果不存，離開就清掉；按最下面的按鈕才把每月預算存下來。

/// 一類平常每月花多少。
public struct WhatIfCategory: Identifiable, Hashable, Sendable {
    public let category: TxCategory
    /// 最近幾個完整月份的月平均，四捨五入到 100。
    public let usual: Int

    public var id: UUID { category.id }
    public var name: String { category.name }
}

/// 一項還在用的每月固定支出。
public struct WhatIfFixed: Identifiable, Hashable, Sendable {
    public let id: UUID
    /// 有名稱用名稱，沒有就用分類名。
    public let title: String
    public let amount: Int
}

/// 打開那一刻算好的起點：平常花多少、有哪些固定支出、預算、存錢還差多少。
public struct WhatIfBase: Hashable, Sendable {
    /// 平常金額最高的幾類，多的在前。
    public let categories: [WhatIfCategory]
    /// 還在用的每月固定支出，照幾號排。每年一次的不列。
    public let fixed: [WhatIfFixed]
    /// 全部支出分類的平常加起來（不是列出來的那幾類而已）。
    public let usualTotal: Int
    /// 用了幾個月來算。
    public let months: Int
    /// 那幾個月收入減支出的月平均，就是現在每月留多少。可以是負的。
    public let monthlyKeep: Int
    /// 這個月的每月預算，沒訂是 nil。
    public let budget: Int?
    /// 存錢還差多少。沒在存、存到了、那天過了都是 nil。
    public let savingsRemaining: Int?

    public var fixedTotal: Int { fixed.reduce(0) { $0 + $1.amount } }
}

/// 調到哪裡了。放在畫面上而已，不存。
public struct WhatIfChoice: Hashable, Sendable {
    /// 調過的分類現在是多少。沒調過的不在裡面。
    private var amounts: [UUID: Int] = [:]
    /// 關掉的固定支出。
    private var stopped: Set<UUID> = []

    public init() {}

    /// 這一類現在調到多少。沒調過就是平常。
    public func amount(of line: WhatIfCategory) -> Int {
        min(line.usual, max(0, amounts[line.id] ?? line.usual))
    }

    public func isChanged(_ line: WhatIfCategory) -> Bool { amount(of: line) != line.usual }
    public func canLower(_ line: WhatIfCategory) -> Bool { amount(of: line) > 0 }
    public func canRaise(_ line: WhatIfCategory) -> Bool { amount(of: line) < line.usual }

    public mutating func lower(_ line: WhatIfCategory) {
        amounts[line.id] = WhatIf.lowered(amount(of: line))
    }

    public mutating func raise(_ line: WhatIfCategory) {
        amounts[line.id] = WhatIf.raised(amount(of: line), usual: line.usual)
    }

    /// 這項固定支出還照付嗎。一開始都是照付。
    public func isPaying(_ item: WhatIfFixed) -> Bool { !stopped.contains(item.id) }

    public mutating func setPaying(_ paying: Bool, _ item: WhatIfFixed) {
        if paying { stopped.remove(item.id) } else { stopped.insert(item.id) }
    }
}

/// 存錢那一句要的數字。
public enum WhatIfSavings: Hashable, Sendable {
    /// 照現在要 now 個月，少花之後 after 個月。
    case sooner(now: Int, after: Int)
    /// 現在每月沒有留下來的，少花之後 months 個月。
    case reachable(months: Int)
}

public struct WhatIfResult: Hashable, Sendable {
    /// 每月少花多少。
    public let cut: Int
    /// 存錢那一句。沒在存、沒少花、沒有變快都是 nil。
    public let savings: WhatIfSavings?
    /// 按下按鈕會存的每月預算。
    public let newBudget: Int
    /// 原本有沒有訂預算，按鈕的字不一樣。
    public let hadBudget: Bool

    public var yearly: Int { cut * WhatIf.monthsPerYear }
    /// 沒少花不能存。預算減到 0 也不能存：存 0 等於不訂預算，不是這顆按鈕的意思。
    public var canSave: Bool { cut > 0 && newBudget > 0 }
}

public enum WhatIf {
    /// 按一下加減多少。
    public static let step = 500
    /// 平常的金額四捨五入到多少。
    public static let rounding = 100
    /// 最多拿幾個月來算平常。
    public static let maxMonths = 3
    /// 列幾類。
    public static let topCategories = 5
    static let monthsPerYear = 12

    // MARK: - 起點

    /// 今天那個月以前一個有紀錄的完整月份都沒有，或沒有東西可以調，就是 nil，入口不出現。
    public static func base(
        today: String, transactions: [Txn], budgets: [Budget], fixed: [FixedExpense], book: CategoryBook, days: Days,
        savings: SavingsProgress? = nil
    ) -> WhatIfBase? {
        let alive = transactions.filter { $0.deletedAt == nil }
        let months = usualMonths(before: today, transactions: alive, days: days)
        guard !months.isEmpty else { return nil }
        let wanted = Set(months)
        let rows = alive.filter { wanted.contains(String($0.occurredOn.prefix(7))) }

        // 一次性的不是平常；固定支出自動記的另外列在下面，不算進分類。
        let counted = rows.filter { $0.type == .expense && !$0.isOneOff && $0.fixed == nil }
        // 一步一步寫，連成一串編譯器推不出型別。
        let grouped: [TxCategory: [Txn]] = Dictionary(grouping: counted) { (row: Txn) -> TxCategory in
            book.category(of: row)
        }
        var lines: [WhatIfCategory] = []
        for (category, items) in grouped {
            let usual: Int = rounded(sum(items), over: months.count)
            if usual > 0 { lines.append(WhatIfCategory(category: category, usual: usual)) }
        }
        lines.sort { (a: WhatIfCategory, b: WhatIfCategory) -> Bool in
            if a.usual == b.usual { return a.name < b.name }
            return a.usual > b.usual
        }

        let monthly = fixed.filter { $0.endedOn == nil && !$0.schedule.isYearly && $0.amount > 0 }
            .sorted { ($0.schedule.monthDay, $0.createdAt) < ($1.schedule.monthDay, $1.createdAt) }
            .map { WhatIfFixed(id: $0.id, title: title(of: $0, book: book), amount: $0.amount) }
        guard !lines.isEmpty || !monthly.isEmpty else { return nil }

        let income = sum(rows.filter { $0.type == .income })
        let expense = sum(rows.filter { $0.type == .expense })
        // 存到了、那天過了，就沒有「還差多少」可以講。
        let remaining: Int? = savings.flatMap { progress in
            progress.isReached || progress.isOver(today: today) ? nil : progress.remaining
        }
        return WhatIfBase(
            categories: Array(lines.prefix(topCategories)),
            fixed: monthly,
            usualTotal: lines.reduce(0) { $0 + $1.usual },
            months: months.count,
            monthlyKeep: (income - expense) / months.count,
            budget: Budget.monthAmount(for: days.monthStart(of: today), in: budgets),
            savingsRemaining: remaining
        )
    }

    /// 今天那個月以前，最近幾個有自己記支出的月份（yyyy-MM），近的在前。
    /// 整個月都是固定支出自動記的不算有在記。往前找的範圍跟分析頁一樣。
    static func usualMonths(before today: String, transactions: [Txn], days: Days) -> [String] {
        let current = days.monthStart(of: today)
        var found: [String] = []
        for back in 1...Analysis.lookbackMonths where found.count < maxMonths {
            let month = String(days.adding(months: -back, toMonthOf: current).prefix(7))
            let recorded = transactions.contains {
                $0.deletedAt == nil && $0.type == .expense && $0.fixed == nil && $0.occurredOn.hasPrefix(month)
            }
            if recorded { found.append(month) }
        }
        return found
    }

    /// 幾個月的合計換成一個月多少，四捨五入到 100。
    static func rounded(_ total: Int, over months: Int) -> Int {
        guard months > 0 else { return 0 }
        return (total * 2 + rounding * months) / (rounding * 2 * months) * rounding
    }

    // MARK: - 加減

    /// 減一下。最少到 0。
    public static func lowered(_ value: Int) -> Int { max(0, value - step) }

    /// 加一下。最多回到平常。
    public static func raised(_ value: Int, usual: Int) -> Int { min(usual, value + step) }

    // MARK: - 結果

    public static func result(_ base: WhatIfBase, _ choice: WhatIfChoice) -> WhatIfResult {
        let fromCategories = base.categories.reduce(0) { $0 + $1.usual - choice.amount(of: $1) }
        let fromFixed = base.fixed.reduce(0) { $0 + (choice.isPaying($1) ? 0 : $1.amount) }
        let cut = fromCategories + fromFixed
        // 沒訂預算就拿平常花的加每月固定支出當起點。
        let before = base.budget ?? (base.usualTotal + base.fixedTotal)
        return WhatIfResult(
            cut: cut,
            savings: savings(remaining: base.savingsRemaining, keep: base.monthlyKeep, cut: cut),
            newBudget: max(0, before - cut),
            hadBudget: base.budget != nil
        )
    }

    /// 存錢快多少。remaining 是還差多少，keep 是現在每月留多少，cut 是每月少花多少。
    static func savings(remaining: Int?, keep: Int, cut: Int) -> WhatIfSavings? {
        guard let remaining, remaining > 0, cut > 0 else { return nil }
        // 現在沒有留下來的（或沒記收入），說不出「照現在要幾個月」。
        guard keep > 0 else { return .reachable(months: months(remaining, per: cut)) }
        let now = months(remaining, per: keep)
        let after = months(remaining, per: keep + cut)
        return after < now ? .sooner(now: now, after: after) : nil
    }

    /// 還差的錢照一個月存多少，要幾個月。除不盡往上。
    private static func months(_ remaining: Int, per monthly: Int) -> Int {
        (remaining + monthly - 1) / monthly
    }

    private static func sum(_ rows: [Txn]) -> Int {
        rows.reduce(0) { $0 + $1.amount }
    }

    /// 跟固定支出清單上的標題一樣：有名稱用名稱，沒有就用分類名。
    private static func title(of item: FixedExpense, book: CategoryBook) -> String {
        if !item.note.isEmpty { return item.note }
        let other = Categories.fallback(.expense)
        return (book.find(item.categoryId) ?? book.find(other.id) ?? other).name
    }
}

private extension FixedSchedule {
    /// 每月幾號，排序用。每年一次的不會用到。
    var monthDay: Int {
        if case .monthly(let day) = self { return day }
        return 0
    }
}

/// 如果少花一點的句子。主詞是錢和預算，不下評語。
public enum WhatIfText {
    /// 分類那一組的小標。
    public static let categoriesTitle = "平常每月花多少，按一下是 \(Money.grouped(WhatIf.step))"

    /// 分類名下面的小字：「平常 8,200」
    public static func usual(_ line: WhatIfCategory) -> String { "平常 \(Money.grouped(line.usual))" }

    /// 固定支出名稱下面的小字：「每月 NT$1,200」
    public static func fixedAmount(_ item: WhatIfFixed) -> String { "每月 \(Money.format(item.amount))" }

    /// 「一年 NT$44,400」
    public static func yearly(_ result: WhatIfResult) -> String { "一年 \(Money.format(result.yearly))" }

    public static func savings(_ savings: WhatIfSavings) -> String {
        switch savings {
        case .sooner(let now, let after):
            return "存錢照現在要 \(now) 個月，這樣 \(after) 個月就到。"
        case .reachable(let months):
            return "存錢這樣 \(months) 個月就到。"
        }
    }

    /// 最下面那顆按鈕。不能存的時候不帶數字。
    public static func saveButton(_ result: WhatIfResult) -> String {
        guard result.canSave else { return "存成每月預算" }
        return result.hadBudget
            ? "把每月預算改成 \(Money.format(result.newBudget))"
            : "存成每月預算 \(Money.format(result.newBudget))"
    }

    /// 存好之後的提示條。
    public static func saved(_ amount: Int) -> String { "每月預算改成 \(Money.format(amount))" }

    /// 讀螢幕念的減號：「飲食少 500」
    public static func lowerSpoken(_ line: WhatIfCategory) -> String {
        "\(line.name)少 \(Money.grouped(WhatIf.step))"
    }

    /// 讀螢幕念的加號：「飲食多 500」
    public static func raiseSpoken(_ line: WhatIfCategory) -> String {
        "\(line.name)多 \(Money.grouped(WhatIf.step))"
    }
}
