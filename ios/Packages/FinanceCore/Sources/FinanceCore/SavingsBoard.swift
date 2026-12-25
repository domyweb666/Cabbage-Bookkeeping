import Foundation

// 同時存好幾個（完整版，多米 2026-12-25）。存檔格式沒變：一個目標還是一筆 SavingsGoal，
// 一本帳裡沒刪掉的有幾筆就是同時存幾個，舊存檔那一個就是第一個。
// 錢怎麼分：照舊不用自己按，這本帳記的收入減支出先算給排前面的（先開始的），滿了再算下一個。
// 第一個的算法跟只有一個的時候一模一樣（Savings.progress），小工具、記帳頁那一條看的都是它。

/// 存錢頁的一張卡：一個目標和它存到哪裡。
public struct SavingsRow: Identifiable, Hashable, Sendable {
    public let goal: SavingsGoal
    public let progress: SavingsProgress
    /// 照最近的速度哪個月會存到（yyyy-MM）。存到了、過了那天、資料不夠都是 nil。
    public let arrival: String?

    public init(goal: SavingsGoal, progress: SavingsProgress, arrival: String? = nil) {
        self.goal = goal
        self.progress = progress
        self.arrival = arrival
    }

    public var id: UUID { goal.id }
}

public enum SavingsBoard {
    /// 一本帳最多同時存幾個。
    public static let maxGoals = 5
    /// 算「最近的速度」看幾天。
    static let paceWindow = 90
    /// 紀錄不到這麼多天就不估。
    static let paceMinimum = 28
    /// 估出來要等超過這麼多天就不寫。
    static let paceFarthest = 3650

    /// 這本帳進行中的，先開始的排前面。第一個就是只有一個時的那一個。
    public static func ordered(in goals: [SavingsGoal], ledger: UUID) -> [SavingsGoal] {
        goals.filter { $0.deletedAt == nil && $0.belongs(to: ledger) }.sorted {
            $0.createdAt == $1.createdAt ? $0.id.uuidString < $1.id.uuidString : $0.createdAt < $1.createdAt
        }
    }

    /// 還能不能再開一個。沒買完整版只能有一個；買了最多 maxGoals 個。
    /// 退款之後已經開的都留著，只是不能再加。
    public static func canAdd(active: Int, unlocked: Bool) -> Bool {
        active < maxGoals && (active == 0 || unlocked)
    }

    /// 按「再加一個」要不要先買。
    public static func needsPurchaseToAdd(active: Int, unlocked: Bool) -> Bool {
        active >= 1 && active < maxGoals && !unlocked
    }

    /// 這本帳每個目標存到哪裡，順序同 ordered。不估哪個月會到（arrival 都是 nil）。
    public static func progresses(
        goals: [SavingsGoal], ledger: UUID, transactions: [Txn]
    ) -> [SavingsRow] {
        let list = ordered(in: goals, ledger: ledger)
        guard !list.isEmpty else { return [] }
        let flows = flowList(of: transactions, ledger: ledger)
        var memo: [String: Int] = [:]
        return list.indices.map { index -> SavingsRow in
            let goal = list[index]
            let whole = amountSaved(index, before: nil, goals: list, flows: flows, memo: &memo)
            // 後面還有人排隊時，多出來的已經算給後面的，這裡只寫到滿。只有一個的時候照舊不封頂。
            let shown = index < list.count - 1 ? min(whole, goal.target) : whole
            let hasIncome = flows.contains { $0.isIncome && $0.day >= goal.startsOn && $0.day <= goal.endsOn }
            return SavingsRow(
                goal: goal,
                progress: SavingsProgress(target: goal.target, endsOn: goal.endsOn, saved: shown, hasIncome: hasIncome)
            )
        }
    }

    /// 存錢頁的每一張卡。
    public static func rows(
        goals: [SavingsGoal], ledger: UUID, transactions: [Txn], today: String, days: Days
    ) -> [SavingsRow] {
        let list = progresses(goals: goals, ledger: ledger, transactions: transactions)
        guard !list.isEmpty else { return [] }
        let speed = pace(transactions: transactions, ledger: ledger, today: today, days: days)
        // 錢先算給前面的，所以要等前面還沒滿的都滿了才輪到這一個。
        var ahead = 0
        return list.map { item -> SavingsRow in
            let progress = item.progress
            guard !progress.isReached, !progress.isOver(today: today) else { return item }
            ahead += progress.remaining
            return SavingsRow(
                goal: item.goal, progress: progress,
                arrival: speed.flatMap { arrival(remaining: ahead, pace: $0, today: today, days: days) }
            )
        }
    }

    /// 全部帳本裡現在存到了的目標。送魚用。
    public static func reached(goals: [SavingsGoal], transactions: [Txn]) -> [UUID] {
        let alive = goals.filter { $0.deletedAt == nil }
        var ledgers: [UUID] = []
        for goal in alive where !ledgers.contains(goal.ledgerKey) { ledgers.append(goal.ledgerKey) }
        return ledgers.flatMap { ledger in
            progresses(goals: alive, ledger: ledger, transactions: transactions)
                .filter { $0.progress.isReached }.map { $0.goal.id }
        }
    }

    // MARK: - 最近的速度

    /// 最近 90 天平均一天存多少。紀錄不到 28 天、沒有存下來都是 nil。
    static func pace(transactions: [Txn], ledger: UUID, today: String, days: Days) -> Double? {
        let flows = flowList(of: transactions, ledger: ledger).filter { $0.day <= today }
        guard let first = flows.map(\.day).min() else { return nil }
        let from = max(first, days.adding(days: 1 - paceWindow, to: today))
        guard let start = days.date(of: from), let end = days.date(of: today) else { return nil }
        let span = Int((end.timeIntervalSince(start) / 86_400).rounded()) + 1
        guard span >= paceMinimum else { return nil }
        let net = flows.filter { $0.day >= from }.reduce(0) { $0 + $1.amount }
        guard net > 0 else { return nil }
        return Double(net) / Double(span)
    }

    static func arrival(remaining: Int, pace: Double, today: String, days: Days) -> String? {
        guard remaining > 0, pace > 0 else { return nil }
        let wait = (Double(remaining) / pace).rounded(.up)
        guard wait <= Double(paceFarthest) else { return nil }
        return String(days.adding(days: Int(wait), to: today).prefix(7))
    }

    // MARK: - 錢先算給前面的

    private struct Flow {
        let day: String
        /// 收入是正的，支出是負的。
        let amount: Int
        let isIncome: Bool
    }

    private static func flowList(of transactions: [Txn], ledger: UUID) -> [Flow] {
        transactions.compactMap { row -> Flow? in
            guard row.deletedAt == nil, row.belongs(to: ledger) else { return nil }
            switch row.type {
            case .income: return Flow(day: row.occurredOn, amount: row.amount, isIncome: true)
            case .expense: return Flow(day: row.occurredOn, amount: -row.amount, isIncome: false)
            }
        }
    }

    /// 第 index 個到 limit 那天以前（不含那天，nil 是到現在）存了多少。
    /// 自己那段日子的收入減支出，扣掉這段日子裡前面的人多拿走的。
    private static func amountSaved(
        _ index: Int, before limit: String?, goals: [SavingsGoal], flows: [Flow], memo: inout [String: Int]
    ) -> Int {
        let key = "\(index)|\(limit ?? "")"
        if let known = memo[key] { return known }
        let goal = goals[index]
        var amount = flows.reduce(0) { sum, flow in
            guard flow.day >= goal.startsOn, flow.day <= goal.endsOn else { return sum }
            if let limit, flow.day >= limit { return sum }
            return sum + flow.amount
        }
        // 只看自己那段日子：開始以前前面的已經拿到的不算，目標那天過了以後前面的再拿的也不算。
        // 日期是 yyyy-MM-dd 照字比大小，後面接一個「~」剛好排在那天之後、隔天之前。
        let closed = goal.endsOn + "~"
        let end = limit.map { min($0, closed) } ?? closed
        let start = min(end, goal.startsOn)
        for earlier in 0 ..< index {
            let now = min(
                goals[earlier].target, amountSaved(earlier, before: end, goals: goals, flows: flows, memo: &memo)
            )
            let then = min(
                goals[earlier].target, amountSaved(earlier, before: start, goals: goals, flows: flows, memo: &memo)
            )
            amount -= now - then
        }
        let result = max(0, amount)
        memo[key] = result
        return result
    }
}

/// 同時存好幾個才有的句子。
public enum SavingsBoardText {
    /// 「照最近的速度，大概 3 月會存到。」month 是 yyyy-MM。
    public static func arrival(_ month: String, today: String) -> String {
        let parts = month.split(separator: "-").compactMap { Int($0) }
        let now = today.split(separator: "-").compactMap { Int($0) }
        guard parts.count >= 2, now.count >= 2 else { return "" }
        if parts[0] == now[0], parts[1] == now[1] { return "照最近的速度，這個月就會存到。" }
        let when: String
        if parts[0] == now[0] {
            when = " \(parts[1]) 月"
        } else if parts[0] == now[0] + 1 {
            when = "明年 \(parts[1]) 月"
        } else {
            when = " \(parts[0]) 年 \(parts[1]) 月"
        }
        return "照最近的速度，大概\(when)會存到。"
    }
}
