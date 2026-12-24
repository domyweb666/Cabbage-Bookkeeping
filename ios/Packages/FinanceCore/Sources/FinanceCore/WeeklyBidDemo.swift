import Foundation

/// 畫面測試用：每週喊價的七個樣子（啟動參數 -bidDemo canBid，AppConfig.bidDemo）。
/// 數字照畫面草稿：吃喝平常一週 2,300，上週 1,980，喊中的是 1,890。
/// 喊的那一週用真的規則喊出來，不是自己拼的，規則改了這裡會跟著變。
public enum WeeklyBidDemo: String, CaseIterable, Sendable {
    /// 週一，還沒喊。
    case canBid
    /// 週三，喊了 1,890，花了 1,250，還能花 640。
    case running
    /// 週四，喊了 1,890，花了 800，可以改喊。
    case canChange
    /// 下週一等揭曉，花了 1,820，守住。
    case waitingKept
    /// 下週一等揭曉，花了 1,970，沒守住，寄居蟹會搬進來。
    case waitingMissed
    /// 下週一等揭曉，那一週只記了兩天。
    case tooFew
    /// 只有一個記完整的週，再記 2 週才能喊。
    case unavailable

    /// 沒帶 -today 時，今天算哪一天。2026-12-21 是週一。
    public var today: String {
        switch self {
        case .canBid, .unavailable: return "2026-12-21"
        case .running: return "2026-12-23"
        case .canChange: return "2026-12-24"
        case .waitingKept, .waitingMissed, .tooFew: return "2026-12-28"
        }
    }

    /// 喊的那一週已經過完了。
    private var isOver: Bool {
        switch self {
        case .waitingKept, .waitingMissed, .tooFew: return true
        case .canBid, .running, .canChange, .unavailable: return false
        }
    }

    /// 喊的那一週，從週一起每天花多少吃喝。
    private var food: [Int] {
        switch self {
        case .canBid, .unavailable: return [120]
        case .running: return [420, 410, 420]
        case .canChange: return [200, 200, 200, 200]
        case .waitingKept: return [260, 260, 260, 260, 260, 260, 260]
        case .waitingMissed: return [270, 270, 270, 270, 270, 270, 350]
        case .tooFew: return [300, 300]
        }
    }

    /// 之前記完整的每一週花多少吃喝，舊的在前。
    private var past: [Int] {
        self == .unavailable ? [1980] : [2400, 2600, 2200, 1980]
    }

    /// 喊的那一週的週一。
    private func week(_ today: String, _ days: Days) -> String {
        let now = Reconcile.weekStart(of: today, days: days)
        return isOver ? days.adding(days: -7, to: now) : now
    }

    public func transactions(today: String, days: Days) -> [Txn] {
        let start = week(today, days)
        var rows: [Txn] = []
        for (index, amount) in past.enumerated() {
            let monday = days.adding(days: -7 * (past.count - index), to: start)
            // 一天一筆，最後一天補滿到剛好。
            let daily = amount / 70 * 10
            for offset in 0..<7 {
                let day = days.adding(days: offset, to: monday)
                rows.append(Self.make("飲食", offset == 6 ? amount - daily * 6 : daily, day, days, order: 1))
                if offset % 2 == 0, offset < 6 { rows.append(Self.make("交通", 220, day, days, order: 2)) }
                if offset == 5 { rows.append(Self.make("購物", 1300, day, days, order: 3)) }
                if offset == 6 { rows.append(Self.make("娛樂", 1000, day, days, order: 4)) }
            }
        }
        for (offset, amount) in food.enumerated() {
            let day = days.adding(days: offset, to: start)
            if day <= today { rows.append(Self.make("飲食", amount, day, days, order: 1)) }
        }
        return rows
    }

    /// 水族館從第一筆紀錄那天開始。喊過價的，照週一那天喊吃喝、中的那一級。
    public func state(today: String, days: Days) -> AquariumState {
        let start = week(today, days)
        var next = AquariumState()
        next.startedOn = days.adding(days: -7 * past.count, to: start)
        switch self {
        case .canBid, .unavailable:
            break
        case .running, .canChange, .waitingKept, .waitingMissed, .tooFew:
            let monday = WeeklyBidInput(
                transactions: transactions(today: today, days: days), ledger: Ledger.mainID, book: CategoryBook(),
                days: days, today: start
            )
            WeeklyBidRules.place(.food, level: .medium, state: &next.bids, monday)
        }
        return next
    }

    private static func make(_ name: String, _ amount: Int, _ day: String, _ days: Days, order: Int) -> Txn {
        let category = Categories.named(name)
        let base = days.date(of: day) ?? Date(timeIntervalSince1970: 0)
        return Txn(
            fields: TxnFields(type: category.kind, amount: amount, occurredOn: day, categoryId: category.id),
            createdAt: base.addingTimeInterval(Double(order) * 60), timeZone: days.timeZone.identifier
        )
    }
}
