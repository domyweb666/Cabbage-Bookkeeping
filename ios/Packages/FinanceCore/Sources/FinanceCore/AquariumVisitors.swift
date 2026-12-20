import Foundation

// 每月訪客：月初照上個月的資料出一隻，條件從使用者自己的數字來。
// 可以出的種類裡照月份輪流，不用亂數。沒留下不扣東西，之後還會再來。

/// 訪客這個月的進度：畫面上寫「上個月 5,000，這個月 3,000」用。
public struct VisitorProgress: Hashable, Sendable {
    public let kind: Visitor.Kind
    /// 上個月的數字。
    public let baseline: Int
    /// 這個月到現在的數字。河豚是那一類花了多少，海馬是對帳次數，翻車魚是有記帳的日子。
    public let now: Int
    /// 河豚要那個月對過帳才算數（不然少記幾筆就留下了）；其他兩種一律是 true。
    public let counted: Bool

    public init(kind: Visitor.Kind, baseline: Int, now: Int, counted: Bool) {
        self.kind = kind
        self.baseline = baseline
        self.now = now
        self.counted = counted
    }

    /// 數字到了沒：河豚是比上個月少，其他兩種是比上個月多。
    public var isAhead: Bool {
        switch kind {
        case .puffer: return now < baseline
        case .seahorse, .sunfish: return now > baseline
        }
    }

    /// 照現在的數字，月底會不會留下。
    public var willStay: Bool { isAhead && counted }
}

public enum Visitors {
    // MARK: - 每個月的數字

    /// 某個月這本帳各類自己記的支出（固定支出自動記的不算：那不是這個月能少花的）。
    /// 分類照畫面上看到的算：先照 CategoryBook 對到分類，找不到的算「其他」。
    static func spending(
        inMonthOf day: String, transactions: [Txn], ledger: UUID, book: CategoryBook
    ) -> [UUID: Int] {
        let month = AquariumMonths.key(day)
        var totals: [UUID: Int] = [:]
        for row in transactions where row.deletedAt == nil && row.type == .expense && row.fixed == nil {
            guard row.belongs(to: ledger), row.occurredOn.hasPrefix(month) else { continue }
            totals[book.category(of: row).id, default: 0] += row.amount
        }
        return totals
    }

    /// 某個月這本帳某一類自己記的支出。
    public static func spent(
        in category: UUID, inMonthOf day: String, transactions: [Txn], ledger: UUID, book: CategoryBook
    ) -> Int {
        spending(inMonthOf: day, transactions: transactions, ledger: ledger, book: book)[category] ?? 0
    }

    /// 某個月這本帳花最多的那一類。一樣多就照編號取固定的一個；沒有支出是 nil。
    public static func topCategory(
        inMonthOf day: String, transactions: [Txn], ledger: UUID, book: CategoryBook
    ) -> (id: UUID, total: Int)? {
        let totals = spending(inMonthOf: day, transactions: transactions, ledger: ledger, book: book)
        var best: (id: UUID, total: Int)?
        for (id, total) in totals where total > 0 {
            if let kept = best {
                let wins = total > kept.total || (total == kept.total && id.uuidString < kept.id.uuidString)
                if wins { best = (id: id, total: total) }
            } else {
                best = (id: id, total: total)
            }
        }
        return best
    }

    /// 某個月這本帳有記帳的日子有幾天。看的是「哪一天打開來記的」，固定支出自動記的不算。
    public static func recordDays(inMonthOf day: String, transactions: [Txn], ledger: UUID, days: Days) -> Int {
        let month = AquariumMonths.key(day)
        guard let first = days.date(of: month + "-01") else { return 0 }
        // 先用時間篩掉離那個月很遠的，剩下的才問是哪一天。
        let from = first.addingTimeInterval(-2 * 86400)
        let to = first.addingTimeInterval(33 * 86400)
        var seen = Set<String>()
        for row in transactions where row.deletedAt == nil && row.fixed == nil {
            guard row.belongs(to: ledger), row.createdAt >= from, row.createdAt <= to else { continue }
            let written = days.day(of: row.createdAt)
            if written.hasPrefix(month) { seen.insert(written) }
        }
        return seen.count
    }

    // MARK: - 出題

    /// 這個月該來哪一隻。看這本帳上個月的資料；上個月沒有自己記的紀錄就沒有訪客。
    /// 河豚：上個月有支出就可以出。海馬：上個月對帳不到 seahorseReconcileCap 次。
    /// 翻車魚：上個月有記帳的日子比這個月的天數少（不然不可能更多）。
    /// 可以出的照「河豚、海馬、翻車魚」排，用月份序號輪流。
    public static func pick(
        month anyDay: String, ledger: UUID, transactions: [Txn], reconciliations: [Reconciliation],
        book: CategoryBook, days: Days, params: AquariumParams = .standard
    ) -> VisitorRecord? {
        let month = AquariumMonths.key(anyDay)
        let before = AquariumMonths.previous(month)
        let wroteDays = recordDays(inMonthOf: before, transactions: transactions, ledger: ledger, days: days)
        guard wroteDays > 0 else { return nil }

        var candidates: [VisitorRecord] = []
        if let top = topCategory(inMonthOf: before, transactions: transactions, ledger: ledger, book: book) {
            candidates.append(VisitorRecord(kind: .puffer, ledgerId: ledger, categoryId: top.id, baseline: top.total))
        }
        let reconciled = Reconcile.count(inMonthOf: before, reconciliations, ledger: ledger)
        if reconciled < params.seahorseReconcileCap {
            candidates.append(VisitorRecord(kind: .seahorse, ledgerId: ledger, baseline: reconciled))
        }
        if wroteDays < days.length(ofMonth: month + "-01") {
            candidates.append(VisitorRecord(kind: .sunfish, ledgerId: ledger, baseline: wroteDays))
        }
        guard !candidates.isEmpty else { return nil }
        return candidates[Savings.monthIndex(month) % candidates.count]
    }

    /// 這個月還沒有訪客就出一隻，記進 state.visitors，回傳新來的那隻。已經有了、沒得出、水族館還沒開始，都是 nil。
    /// ledger 給目前那本帳。
    @discardableResult
    public static func arrive(
        _ state: inout AquariumState, today: String, ledger: UUID, transactions: [Txn],
        reconciliations: [Reconciliation], book: CategoryBook, days: Days, params: AquariumParams = .standard
    ) -> VisitorRecord? {
        let month = AquariumMonths.key(today)
        guard state.hasStarted, state.visitors[month] == nil else { return nil }
        let picked = pick(
            month: month, ledger: ledger, transactions: transactions, reconciliations: reconciliations,
            book: book, days: days, params: params
        )
        guard let picked else { return nil }
        state.visitors[month] = picked
        return picked
    }

    // MARK: - 進度與結算

    /// 這隻訪客在那個月（month 給那個月任一天）目前的數字和上個月的數字。
    public static func current(
        _ record: VisitorRecord, month anyDay: String, transactions: [Txn], reconciliations: [Reconciliation],
        book: CategoryBook, days: Days
    ) -> VisitorProgress {
        let month = AquariumMonths.key(anyDay)
        let ledger = record.ledgerKey
        let reconciled = Reconcile.count(inMonthOf: month, reconciliations, ledger: ledger)
        switch record.kind {
        case .puffer:
            var spentNow = 0
            if let category = record.categoryId {
                spentNow = spent(
                    in: category, inMonthOf: month, transactions: transactions, ledger: ledger, book: book
                )
            }
            return VisitorProgress(kind: .puffer, baseline: record.baseline, now: spentNow, counted: reconciled > 0)
        case .seahorse:
            return VisitorProgress(kind: .seahorse, baseline: record.baseline, now: reconciled, counted: true)
        case .sunfish:
            let wrote = recordDays(inMonthOf: month, transactions: transactions, ledger: ledger, days: days)
            return VisitorProgress(kind: .sunfish, baseline: record.baseline, now: wrote, counted: true)
        }
    }

    /// 結算過完的月份裡還沒結算的訪客（月結時，或下個月第一次打開時叫）。回傳這次結算的，月份舊的在前。
    /// 留下的 stayed 是 true（進訪客簿），沒留下是 false，什麼都不扣。
    @discardableResult
    public static func settle(
        _ state: inout AquariumState, today: String, transactions: [Txn], reconciliations: [Reconciliation],
        book: CategoryBook, days: Days
    ) -> [(month: String, record: VisitorRecord)] {
        let thisMonth = AquariumMonths.key(today)
        var settled: [(month: String, record: VisitorRecord)] = []
        for month in state.visitors.keys.sorted() where month < thisMonth {
            guard var record = state.visitors[month], record.stayed == nil else { continue }
            let progress = current(
                record, month: month, transactions: transactions, reconciliations: reconciliations,
                book: book, days: days
            )
            record.stayed = progress.willStay
            state.visitors[month] = record
            settled.append((month: month, record: record))
        }
        return settled
    }
}
