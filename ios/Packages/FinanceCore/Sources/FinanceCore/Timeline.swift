import Foundation

/// 明細上的一天。
public struct DaySection: Identifiable, Hashable, Sendable {
    public let day: String
    public let items: [Txn]
    public let expenseTotal: Int
    public let incomeTotal: Int

    public var id: String { day }
}

public enum Timeline {
    /// 依日期分組並算每日小計，最新的在最上面。已刪除的不列入。
    public static func sections(from transactions: [Txn]) -> [DaySection] {
        let alive = transactions.filter { $0.deletedAt == nil }
        let grouped = Dictionary(grouping: alive, by: \.occurredOn)
        return grouped.keys.sorted(by: >).map { day in
            let items = grouped[day]!.sorted { a, b in
                a.rank == b.rank ? a.id.uuidString > b.id.uuidString : a.rank > b.rank
            }
            return DaySection(
                day: day,
                items: items,
                expenseTotal: items.filter { $0.type == .expense }.reduce(0) { $0 + $1.amount },
                incomeTotal: items.filter { $0.type == .income }.reduce(0) { $0 + $1.amount }
            )
        }
    }

    /// 新排的數字一筆隔多少。沒拖過的用記下的秒數排，所以隔一秒。
    private static let rankStep: Double = 1

    /// 把同一天的第 source 筆拖到 destination（SwiftUI onMove 給的位置：拿走之前的編號）。
    /// 回傳要存的紀錄。通常只有被拖的那一筆，排在新鄰居中間；
    /// 鄰居的數字擠在一起分不開時，整天從上到下重新編號。位置沒變就是空的。
    public static func moved(_ items: [Txn], from source: Int, to destination: Int) -> [Txn] {
        guard items.indices.contains(source), (0...items.count).contains(destination) else { return [] }
        let index = destination > source ? destination - 1 : destination
        guard index != source else { return [] }
        var next = items
        let row = next.remove(at: source)
        next.insert(row, at: index)
        let above = index > 0 ? next[index - 1].rank : nil
        let below = index < next.count - 1 ? next[index + 1].rank : nil
        let rank: Double
        switch (above, below) {
        case let (above?, below?): rank = (above + below) / 2
        case let (above?, nil): rank = above - rankStep
        case let (nil, below?): rank = below + rankStep
        case (nil, nil): return []
        }
        let fitsAbove = above.map { rank < $0 } ?? true
        let fitsBelow = below.map { rank > $0 } ?? true
        if fitsAbove && fitsBelow { return [row.reordered(to: rank)] }
        let top = next.map(\.rank).max() ?? 0
        return next.enumerated().map { offset, item in
            item.reordered(to: top - Double(offset) * rankStep)
        }
    }
}

/// 記帳鍵盤上的金額。只收整數，最多八位。
public struct AmountPad: Hashable, Sendable {
    public static let maxDigits = 8

    public private(set) var value: Int

    public init(value: Int = 0) {
        self.value = value
    }

    /// 按數字鍵（"0" 到 "9"、"00"）。超過位數就不理會。
    public mutating func press(_ key: String) {
        guard !key.isEmpty, key.allSatisfy({ $0.isASCII && $0.isNumber }) else { return }
        let text = value == 0 ? key : String(value) + key
        guard let next = Int(text), String(next).count <= Self.maxDigits else { return }
        value = next
    }

    public mutating func backspace() {
        value /= 10
    }
}
