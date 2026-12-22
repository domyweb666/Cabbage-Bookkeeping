import Foundation

// 某一刻數到的數字。魚遇到了沒只看這一份（照 AchievementSnapshot 的做法）。
// 全部帳本一起算；刪掉的紀錄不算。

public struct AquariumSnapshot: Equatable, Sendable {
    /// 自己記的、還在的紀錄筆數（跟成就的同一個數字）。
    public var records = 0
    /// 有記帳的日子加起來幾天（跟成就的同一個數字）。
    public var recordDays = 0
    /// 對過幾次帳（全部帳本）。
    public var reconciliations = 0
    /// 過完的月份裡，對過帳、有訂分類預算、每一類都沒超出的有幾個月（每本帳各算再加起來）。
    public var calmMonths = 0
    /// 調缸最多的那個月調了幾次。
    public var movesInMonth = 0
    /// 月結過幾次。
    public var monthsClosed = 0
    /// 回頭補記以前的帳有幾筆：記下那天比紀錄的日期晚（跟成就的 backfilled 同一個數字）。
    /// 補一個大概的數字那筆，日期是那段的最後一天，通常也算在裡面。
    public var catchUps = 0
    /// 設過幾項固定支出（停掉的也算設過）。
    public var fixedItems = 0
    /// 停掉幾項固定支出。剛設好就刪的不算：要自動記過，或是設了之後隔月才停。
    public var fixedEnded = 0
    /// 固定支出佔收入的比例比前一個月低的月份數（兩個月都有記收入、都對過帳）。
    public var fixedShareDrops = 0
    /// 儲蓄深海現在的深度（0 到 100）。好幾本帳都在存就取最深的。
    public var depth = 0
    /// 最深到過多少：存起來的那個數字和現在的深度取大的。
    public var deepest = 0

    public init() {}

    public func value(_ metric: Fish.Metric) -> Int {
        switch metric {
        case .records: return records
        case .recordDays: return recordDays
        case .reconciliations: return reconciliations
        case .calmMonths: return calmMonths
        case .movesInMonth: return movesInMonth
        case .monthsClosed: return monthsClosed
        case .catchUps: return catchUps
        case .fixedItems: return fixedItems
        case .fixedEnded: return fixedEnded
        case .fixedShareDrops: return fixedShareDrops
        case .deepest: return deepest
        }
    }
}

extension AquariumSnapshot {
    /// 從全部帳本的資料算一次。transactions、budgets、fixed、reconciliations、goals 都給全部帳本的，
    /// 刪掉的、停掉的也可以在裡面。own 是自己記的（有共用帳本才給），記了幾筆、幾天只算這些。
    public init(
        transactions: [Txn], budgets: [Budget], fixed: [FixedExpense], reconciliations: [Reconciliation],
        goals: [SavingsGoal], state: AquariumState, book: CategoryBook, today: String, days: Days,
        params: AquariumParams = .standard, own: [Txn]? = nil
    ) {
        self.init()
        // 記了幾筆、記了幾天、補記了幾筆：直接用成就算好的，兩邊才不會對不起來。
        let base = AchievementSnapshot(
            transactions: own ?? transactions, budgets: budgets, book: book, today: today, days: days
        )
        records = base.records
        recordDays = base.recordDays
        catchUps = base.backfilled
        self.reconciliations = reconciliations.count

        let alive = transactions.filter { $0.deletedAt == nil }
        let reconciled = Self.reconciledMonths(reconciliations, atLeast: params.reconciledMonthMin)
        calmMonths = Self.calmMonths(alive: alive, budgets: budgets, reconciled: reconciled, book: book, today: today)
        fixedShareDrops = Self.fixedShareDrops(alive: alive, reconciled: reconciled, today: today)

        var movesPerMonth: [String: Int] = [:]
        for day in state.moves {
            movesPerMonth[AquariumMonths.key(day), default: 0] += 1
        }
        movesInMonth = movesPerMonth.values.max() ?? 0
        monthsClosed = state.closedMonths.count

        // 固定支出：清單裡的，加上自動記過、但清單裡已經找不到的（刪掉的那筆紀錄也算設過）。
        let posted = Set(transactions.compactMap { $0.fixed?.itemId })
        fixedItems = posted.union(fixed.map(\.id)).count
        fixedEnded = fixed.filter { Self.reallyEnded($0, posted: posted) }.count

        var deepestNow = 0
        for goal in goals where goal.deletedAt == nil {
            let percent = Depth.percent(goal: goal, transactions: transactions, reconciliations: reconciliations)
            deepestNow = max(deepestNow, percent)
        }
        depth = deepestNow
        deepest = max(state.deepest, deepestNow)
    }

    /// 停掉的固定支出算不算「停掉一項」：自動記過，或是設了之後隔月才停。設錯馬上刪的不算。
    static func reallyEnded(_ item: FixedExpense, posted: Set<UUID>) -> Bool {
        guard let ended = item.endedOn else { return false }
        return posted.contains(item.id) || AquariumMonths.key(ended) > AquariumMonths.key(item.startsOn)
    }

    /// 帳本 → 對過帳的月份（yyyy-MM）：那個月對帳 minimum 次以上。
    static func reconciledMonths(_ list: [Reconciliation], atLeast minimum: Int) -> [UUID: Set<String>] {
        var counts: [UUID: [String: Int]] = [:]
        for item in list {
            counts[item.ledgerKey, default: [:]][AquariumMonths.key(item.day), default: 0] += 1
        }
        var result: [UUID: Set<String>] = [:]
        for (ledger, months) in counts {
            var enough = Set<String>()
            for (month, count) in months where count >= minimum {
                enough.insert(month)
            }
            if !enough.isEmpty { result[ledger] = enough }
        }
        return result
    }

    /// 「某本帳的某個月」當字典的鍵。
    private static func slot(_ ledger: UUID, _ month: String) -> String {
        ledger.uuidString + "|" + month
    }

    /// 過完的月份裡，日常缸一缸都沒滿出來的月份數。每本帳各算各的再加起來。
    /// 要對過帳（不然少記幾筆就拿到了；對帳補的差額算在「其他」那一類的支出裡）、
    /// 那個月至少有一類訂了預算、每一類訂了預算的都沒超出、自己記的支出至少 Analysis.minRecords 筆。
    /// 花在哪一類照畫面上看到的算：紀錄先照 CategoryBook 對到分類（找不到的算「其他」）。
    static func calmMonths(
        alive: [Txn], budgets: [Budget], reconciled: [UUID: Set<String>], book: CategoryBook, today: String
    ) -> Int {
        guard !budgets.isEmpty, !reconciled.isEmpty else { return 0 }
        let thisMonth = AquariumMonths.key(today)
        var spent: [String: [UUID: Int]] = [:]
        var written: [String: Int] = [:]
        for row in alive where row.type == .expense {
            let month = AquariumMonths.key(row.occurredOn)
            guard month < thisMonth, reconciled[row.ledgerKey]?.contains(month) == true else { continue }
            let key = slot(row.ledgerKey, month)
            let category = book.category(of: row).id
            spent[key, default: [:]][category, default: 0] += row.amount
            if row.fixed == nil { written[key, default: 0] += 1 }
        }
        var count = 0
        for (ledger, list) in Dictionary(grouping: budgets, by: \.ledgerKey) {
            guard let months = reconciled[ledger] else { continue }
            for month in months where month < thisMonth {
                let key = slot(ledger, month)
                guard (written[key] ?? 0) >= Analysis.minRecords else { continue }
                let used = spent[key] ?? [:]
                var tanks = 0
                var over = false
                for (id, amount) in Budget.categoryAmounts(for: month + "-01", in: list) {
                    // 只有支出分類能訂。
                    guard let category = book.find(id), category.kind == .expense else { continue }
                    tanks += 1
                    if (used[id] ?? 0) > amount { over = true }
                }
                if tanks > 0 && !over { count += 1 }
            }
        }
        return count
    }

    /// 固定支出佔收入的比例比前一個月低的月份數。每本帳各算各的再加起來。
    /// 兩個月都要過完、都有記收入、都對過帳。固定支出看自動記的每月固定（每年一次的不算，不然繳完的下個月一定變低）。
    static func fixedShareDrops(alive: [Txn], reconciled: [UUID: Set<String>], today: String) -> Int {
        guard !reconciled.isEmpty else { return 0 }
        let thisMonth = AquariumMonths.key(today)
        var income: [String: Int] = [:]
        var fixedSpent: [String: Int] = [:]
        for row in alive {
            let key = slot(row.ledgerKey, AquariumMonths.key(row.occurredOn))
            if row.type == .income {
                income[key, default: 0] += row.amount
            } else if let origin = row.fixed, !origin.isYearly {
                fixedSpent[key, default: 0] += row.amount
            }
        }
        var count = 0
        for (ledger, months) in reconciled {
            for month in months where month < thisMonth {
                let before = AquariumMonths.previous(month)
                guard months.contains(before) else { continue }
                let incomeNow = income[slot(ledger, month)] ?? 0
                let incomeBefore = income[slot(ledger, before)] ?? 0
                guard incomeNow > 0, incomeBefore > 0 else { continue }
                let fixedNow = fixedSpent[slot(ledger, month)] ?? 0
                let fixedBefore = fixedSpent[slot(ledger, before)] ?? 0
                // 比「固定支出除以收入」。交叉相乘，不用小數。
                let left = fixedNow * incomeBefore
                let right = fixedBefore * incomeNow
                if left < right { count += 1 }
            }
        }
        return count
    }
}
