import Foundation

// 對帳：輸入帳戶現在真的有多少，跟帳上算的比一比，差多少補一筆就對上。
// 一本帳一個餘額。這是工具功能，水族館關掉也照樣能用。
// 這個檔只有定義和算法，不碰存檔和畫面。

/// 一次對帳的紀錄。一本帳一個帳戶餘額（accountId 留給之後多帳戶，現在都是 nil）。
public struct Reconciliation: Codable, Identifiable, Hashable, Sendable, LedgerOwned {
    public static let currentSchema = 1

    public let id: UUID
    public let ledgerId: UUID?
    public let accountId: UUID?
    /// 對帳那天（yyyy-MM-dd）。
    public let day: String
    /// 使用者輸入的真實餘額。
    public let balance: Int
    /// 對完那一刻，這本帳全部還在的紀錄「收入減支出」（含剛補的差額那筆）。下次對帳拿它當起點。
    public let bookNet: Int
    /// 真實餘額減帳上算的。第一次對帳是 0。
    public let difference: Int
    /// 補差額的那一筆。沒補是 nil。
    public let adjustmentId: UUID?
    public let createdAt: Date
    public let schemaVersion: Int

    public init(
        id: UUID = UUID(), ledgerId: UUID?, day: String, balance: Int, bookNet: Int, difference: Int,
        adjustmentId: UUID?, createdAt: Date
    ) {
        self.id = id
        self.ledgerId = ledgerId
        self.accountId = nil
        self.day = day
        self.balance = balance
        self.bookNet = bookNet
        self.difference = difference
        self.adjustmentId = adjustmentId
        self.createdAt = createdAt
        self.schemaVersion = Self.currentSchema
    }
}

/// 輸入真實餘額之後，跟帳上比的結果。
public struct ReconcileCheck: Hashable, Sendable {
    public let actual: Int
    /// 帳上算出來現在應該有多少。第一次對帳沒有起點，是 nil。
    public let expected: Int?

    public init(actual: Int, expected: Int?) {
        self.actual = actual
        self.expected = expected
    }

    public var isFirst: Bool { expected == nil }

    /// 真實餘額減帳上算的。第一次是 0。
    public var difference: Int {
        guard let expected else { return 0 }
        return actual - expected
    }

    public var isMatched: Bool { difference == 0 }

    /// 少了多少（帳上比較多，可能有支出忘了記）。沒少是 0。
    public var missing: Int { max(0, -difference) }

    /// 多了多少（可能有收入忘了記）。沒多是 0。
    public var extra: Int { max(0, difference) }
}

public enum Reconcile {
    /// 這本帳還在的紀錄，收入減支出。
    public static func bookNet(of transactions: [Txn], ledger: UUID) -> Int {
        var net = 0
        for row in transactions where row.deletedAt == nil && row.belongs(to: ledger) {
            if row.type == .income {
                net += row.amount
            } else {
                net -= row.amount
            }
        }
        return net
    }

    /// 這本帳最後一次對帳（createdAt 最新的）。
    public static func latest(in list: [Reconciliation], ledger: UUID) -> Reconciliation? {
        var newest: Reconciliation?
        for item in list where item.belongs(to: ledger) {
            if let kept = newest, kept.createdAt > item.createdAt { continue }
            newest = item
        }
        return newest
    }

    /// 帳上現在應該有多少 = 上次的真實餘額 + (現在的 bookNet - 上次的 bookNet)。沒對過是 nil。
    public static func expected(latest: Reconciliation?, bookNet: Int) -> Int? {
        guard let latest else { return nil }
        return latest.balance + (bookNet - latest.bookNet)
    }

    public static func check(actual: Int, latest: Reconciliation?, bookNet: Int) -> ReconcileCheck {
        ReconcileCheck(actual: actual, expected: expected(latest: latest, bookNet: bookNet))
    }

    /// 補差額那一筆要填的內容：少了記一筆支出「其他」，多了記一筆收入「其他收入」，金額是差額的絕對值。
    /// 對上了、第一次對帳是 nil。
    public static func adjustment(for check: ReconcileCheck, day: String, note: String) -> TxnFields? {
        if check.missing > 0 {
            return TxnFields(
                type: .expense, amount: check.missing, occurredOn: day, categoryId: Categories.named("其他").id,
                note: note
            )
        }
        if check.extra > 0 {
            return TxnFields(
                type: .income, amount: check.extra, occurredOn: day, categoryId: Categories.named("其他收入").id,
                note: note
            )
        }
        return nil
    }

    /// 那一天所在那一週的週一（yyyy-MM-dd）。一週從週一算到週日。
    public static func weekStart(of day: String, days: Days) -> String {
        // Days.weekday：0 是週日、1 是週一。換成「離週一幾天」：週一 0、週日 6。
        let sinceMonday = (days.weekday(of: day) + 6) % 7
        return days.adding(days: -sinceMonday, to: day)
    }

    /// 這本帳這一週對過了沒。
    public static func doneThisWeek(_ list: [Reconciliation], ledger: UUID, today: String, days: Days) -> Bool {
        let start = weekStart(of: today, days: days)
        let end = days.adding(days: 6, to: start)
        return list.contains { $0.belongs(to: ledger) && $0.day >= start && $0.day <= end }
    }

    /// 這本帳某個月（yyyy-MM 或那個月任一天）對過幾次。
    public static func count(inMonthOf day: String, _ list: [Reconciliation], ledger: UUID) -> Int {
        let month = String(day.prefix(7))
        var count = 0
        for item in list where item.belongs(to: ledger) && item.day.hasPrefix(month) {
            count += 1
        }
        return count
    }
}
