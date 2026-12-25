import Foundation

// 分帳結算（共用帳本，買斷版的功能）。只有算法，不碰 iCloud，也不管有沒有買。
// 第一版的規則：誰記的就是誰付的，由現在一起記的人平分；收入不算。
// 怎麼從 Txn 和共用帳本的狀態接進來在 SplitSettleSource.swift，誰給誰的清單在 SplitSettleTransfers.swift。
// 給接畫面的人看的說明在 docs/分帳結算-程式介面-2026-12-25.md。

/// 一筆要分的支出。
public struct SplitExpense: Hashable, Sendable {
    /// 誰付的（成員的編號）。
    public let payer: String
    /// 新台幣元。0 或負的不算。
    public let amount: Int
    /// 哪一天，yyyy-MM-dd。
    public let day: String
    /// 什麼時候記下的。結清之後才補記的舊帳，靠它認出來。
    public let recordedAt: Date

    public init(payer: String, amount: Int, day: String, recordedAt: Date) {
        self.payer = payer
        self.amount = amount
        self.day = day
        self.recordedAt = recordedAt
    }
}

/// 算哪一段時間。頭尾都算。
public enum SplitPeriod: Hashable, Sendable {
    case all
    /// 那個月。傳那個月的任何一天，或 "2026-12" 都可以。
    case month(String)
    /// 自訂。nil 是那一頭不限。
    case range(from: String?, through: String?)

    public func contains(_ day: String) -> Bool {
        switch self {
        case .all:
            return true
        case .month(let any):
            return any.count >= 7 && day.prefix(7) == any.prefix(7)
        case .range(let from, let through):
            if let from, day < from { return false }
            if let through, day > through { return false }
            return true
        }
    }
}

/// 一筆轉帳：from 給 to 多少。
public struct SplitTransfer: Codable, Hashable, Sendable {
    public let from: String
    public let to: String
    public let amount: Int

    public init(from: String, to: String, amount: Int) {
        self.from = from
        self.to = to
        self.amount = amount
    }
}

/// 按過一次「結清」。之後要跟著共用帳本一起送，所以除了 deletedAt 以外都不會變。
public struct SplitSettlement: Codable, Hashable, Identifiable, Sendable {
    public static let currentSchema = 1

    public let id: UUID
    public let ledgerId: UUID
    /// 結清到哪一天（那天也算）。
    public let throughDay: String
    /// 什麼時候按的。
    public let settledAt: Date
    /// 誰按的（成員的編號）。
    public let settledBy: String
    /// 按的時候有哪些人在分。
    public let members: [String]
    /// 按的時候算出來誰給誰，留著給大家對。
    public let transfers: [SplitTransfer]
    /// 這次結清一共算了多少錢的支出。
    public let total: Int
    /// 收回這次結清。收回之後那些支出會重新算進去。
    public var deletedAt: Date?
    public let schemaVersion: Int

    public init(
        id: UUID = UUID(), ledgerId: UUID, throughDay: String, settledAt: Date, settledBy: String,
        members: [String], transfers: [SplitTransfer], total: Int
    ) {
        self.id = id
        self.ledgerId = ledgerId
        self.throughDay = throughDay
        self.settledAt = settledAt
        self.settledBy = settledBy
        self.members = members
        self.transfers = transfers
        self.total = total
        self.deletedAt = nil
        self.schemaVersion = Self.currentSchema
    }

    public var isActive: Bool { deletedAt == nil }

    /// 這筆支出算不算已經結清：日期在結清那天以前，而且是按結清之前就記下的。
    /// 結清之後才補記的舊帳不算結清，不然那筆錢會沒有人算到。
    public func covers(_ expense: SplitExpense) -> Bool {
        isActive && expense.day <= throughDay && expense.recordedAt <= settledAt
    }

    /// 收回之後的樣子。
    public func cancelled(at date: Date) -> SplitSettlement {
        var copy = self
        copy.deletedAt = date
        return copy
    }
}

/// 一個人的結果。
public struct SplitShare: Hashable, Identifiable, Sendable {
    /// 成員的編號。
    public let id: String
    /// 付了多少。
    public let paid: Int
    /// 該分攤多少。
    public let share: Int
    /// 已經不在這本裡，可是記過的帳還在。這種人不分攤，只算他付過的。
    public let isFormer: Bool

    /// 付的減掉該分攤的。正的是別人要給他，負的是他要給別人，0 是剛好。
    public var net: Int { paid - share }

    public init(id: String, paid: Int, share: Int, isFormer: Bool) {
        self.id = id
        self.paid = paid
        self.share = share
        self.isFormer = isFormer
    }
}

/// 算出來的整張結果。
public struct SplitResult: Hashable, Sendable {
    /// 每個人。現在一起記的排前面，照編號排；已經離開的排後面。
    public let people: [SplitShare]
    /// 誰給誰，筆數最少。空的就是不用給。
    public let transfers: [SplitTransfer]
    /// 算進來的支出一共多少。
    public let total: Int
    /// 算進來幾筆。
    public let count: Int
    /// 這段時間裡因為已經結清而沒算的有幾筆。
    public let settledCount: Int
    /// 算進來的支出裡最晚的一天。按結清時預設結到這天。
    public let lastDay: String?

    /// 沒有東西可以算。
    public var isEmpty: Bool { count == 0 }
    /// 不用誰給誰。
    public var isEven: Bool { transfers.isEmpty }

    public func person(_ id: String) -> SplitShare? { people.first { $0.id == id } }
}

public enum SplitSettle {
    /// 算一次。
    /// members：現在一起記的人的編號（已經加入的）。順序不影響結果。
    /// expenses：這一本所有的支出，不用先篩日期。付的人不在 members 裡的，算已經離開的人。
    /// settlements：這一本按過的結清，收回的也可以一起傳。
    public static func result(
        members: [String], expenses: [SplitExpense], period: SplitPeriod = .all,
        settlements: [SplitSettlement] = []
    ) -> SplitResult {
        let active = settlements.filter(\.isActive)
        var paid: [String: Int] = [:]
        var total = 0
        var count = 0
        var settledCount = 0
        var lastDay: String?
        for expense in expenses where expense.amount > 0 && period.contains(expense.day) {
            if active.contains(where: { $0.covers(expense) }) {
                settledCount += 1
                continue
            }
            paid[expense.payer, default: 0] += expense.amount
            total += expense.amount
            count += 1
            lastDay = max(lastDay ?? expense.day, expense.day)
        }
        let sharers = ordered(members)
        let people = shares(sharers: sharers, paid: paid, total: total)
        var balances: [String: Int] = [:]
        for person in people { balances[person.id] = person.net }
        return SplitResult(
            people: people, transfers: transfers(balances: balances), total: total, count: count,
            settledCount: settledCount, lastDay: lastDay
        )
    }

    /// 把 total 元平分成 count 份。除不盡時，前面幾份各多 1 元。加起來一定等於 total。
    public static func evenShares(of total: Int, count: Int) -> [Int] {
        guard count > 0, total >= 0 else { return [] }
        let base = total / count
        let extra = total % count
        return (0..<count).map { $0 < extra ? base + 1 : base }
    }

    /// 分零頭的固定順序：照編號由小到大。重複的、空白的拿掉。
    /// 每支手機排出來要一樣，所以不照傳進來的順序。
    public static func ordered(_ members: [String]) -> [String] {
        Array(Set(members.filter { !$0.isEmpty })).sorted()
    }

    /// 這一本有效的結清裡，結到最晚的那一天。
    public static func lastSettledDay(_ settlements: [SplitSettlement]) -> String? {
        settlements.filter(\.isActive).map(\.throughDay).max()
    }

    /// 按「結清」時要存的那一份。那天以前沒有還沒結的支出就回 nil，不用存。
    /// 大家剛好不用互相給也會回一份，代表那天以前的都對過了。
    public static func settle(
        ledger: UUID, through day: String, at now: Date, by member: String,
        members: [String], expenses: [SplitExpense], settlements: [SplitSettlement] = [],
        id: UUID = UUID()
    ) -> SplitSettlement? {
        // 現在這一刻以後才記的不會被蓋到，所以只拿現在以前記下的來算。
        let known = expenses.filter { $0.recordedAt <= now }
        let open = result(
            members: members, expenses: known, period: .range(from: nil, through: day), settlements: settlements
        )
        guard !open.isEmpty else { return nil }
        return SplitSettlement(
            id: id, ledgerId: ledger, throughDay: day, settledAt: now, settledBy: member,
            members: ordered(members), transfers: open.transfers, total: open.total
        )
    }

    /// 結清之後，那次算到的支出有沒有變：別人離線時記的晚到了、有人改了金額、有人刪了一筆。
    /// 回傳現在的總額減掉按的時候的總額。0 是沒變；不是 0 就該提醒大家收回重結。
    /// 同一筆被好幾次結清蓋到時，算在最早按的那一次。
    public static func drift(
        of settlement: SplitSettlement, expenses: [SplitExpense], settlements: [SplitSettlement]
    ) -> Int {
        guard settlement.isActive else { return 0 }
        let mine = settlement.id.uuidString
        let earlier = settlements.filter { other in
            guard other.isActive, other.id != settlement.id else { return false }
            if other.settledAt != settlement.settledAt { return other.settledAt < settlement.settledAt }
            return other.id.uuidString < mine
        }
        var now = 0
        for expense in expenses where expense.amount > 0 && settlement.covers(expense) {
            if earlier.contains(where: { $0.covers(expense) }) { continue }
            now += expense.amount
        }
        return now - settlement.total
    }

    // MARK: - 每個人付多少、分多少

    private static func shares(sharers: [String], paid: [String: Int], total: Int) -> [SplitShare] {
        let former = paid.keys.filter { !sharers.contains($0) }.sorted()
        // 沒有人在分（成員清單還沒下載到）：各付各的，誰都不用給誰。
        guard !sharers.isEmpty else {
            return former.map { SplitShare(id: $0, paid: paid[$0] ?? 0, share: paid[$0] ?? 0, isFormer: true) }
        }
        let parts = evenShares(of: total, count: sharers.count)
        var people: [SplitShare] = []
        for (index, id) in sharers.enumerated() {
            people.append(SplitShare(id: id, paid: paid[id] ?? 0, share: parts[index], isFormer: false))
        }
        for id in former {
            people.append(SplitShare(id: id, paid: paid[id] ?? 0, share: 0, isFormer: true))
        }
        return people
    }
}
