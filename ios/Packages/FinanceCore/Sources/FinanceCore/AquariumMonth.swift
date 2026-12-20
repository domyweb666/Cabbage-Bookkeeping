import Foundation

// 儲蓄深海的深度，和月結。

/// 深度：存錢存到百分之幾。只認對過帳的部分，錢真的在帳戶裡才算。
public enum Depth {
    /// 這個存錢現在的深度（0 到 100）。
    /// 照那本帳「最後一次對帳那天為止」的紀錄算；存錢開始之後還沒對過帳就是 0。
    public static func percent(goal: SavingsGoal, transactions: [Txn], reconciliations: [Reconciliation]) -> Int {
        guard goal.target > 0,
              let latest = Reconcile.latest(in: reconciliations, ledger: goal.ledgerKey),
              latest.day >= goal.startsOn else { return 0 }
        let through = latest.day
        let counted = transactions.filter { $0.occurredOn <= through }
        let progress = Savings.progress(of: goal, transactions: counted)
        return min(100, max(0, progress.saved * 100 / goal.target))
    }
}

/// 月結：上個月過完了，回顧每一缸，把那個月的魚放回大海，拿珍珠。
/// 只結上個月，更早的不補，也不扣東西。
public enum MonthClose {
    /// 現在可以月結的那個月（yyyy-MM）。沒有就是 nil。
    /// 要上個月過完了、還沒月結、水族館在那個月結束前就開始了、那個月至少自己記過一筆（固定支出自動記的不算）。
    /// transactions 給全部帳本的。
    public static func pending(today: String, state: AquariumState, transactions: [Txn], days: Days) -> String? {
        guard let started = state.startedOn else { return nil }
        let thisMonth = AquariumMonths.key(today)
        let last = AquariumMonths.key(days.adding(months: -1, toMonthOf: today))
        guard last < thisMonth, AquariumMonths.key(started) <= last, state.closedMonths[last] == nil else {
            return nil
        }
        let wrote = transactions.contains {
            $0.deletedAt == nil && $0.fixed == nil && $0.occurredOn.hasPrefix(last)
        }
        return wrote ? last : nil
    }

    /// 月結：記進 closedMonths、給珍珠，回傳拿到幾顆。
    /// 還沒開始、那個月還沒過完、已經月結過，都是 0，什麼都不動。
    /// 那個月的訪客另外用 Visitors.settle 結算。
    @discardableResult
    public static func close(
        month: String, state: inout AquariumState, on day: String, params: AquariumParams = .standard
    ) -> Int {
        let key = AquariumMonths.key(month)
        guard state.hasStarted, key < AquariumMonths.key(day), state.closedMonths[key] == nil else { return 0 }
        state.closedMonths[key] = day
        state.pearlsEarned += params.pearlsPerMonthClose
        return params.pearlsPerMonthClose
    }
}
