import Foundation

// 完整版的兩頁：長期趨勢（最近三個月比前三個月）和年度回顧。
// 題目、算法、句子在 .analytics/10-長期趨勢與年度回顧-暫定.md 的 M15 到 M17，畫面在 design/analysis-plus/index.html。
//
// 兩頁共用的規則：
// - 這個月還沒過完，不拿來比。
// - 第一筆紀錄以前的月份不算有資料；之後沒有紀錄的月份算 0。
// - 找不到分類的算在「其他」，刪掉的自訂分類照原本的名字，改過名的用新名字（CategoryBook.category）。

/// 趨勢的一排：全部，或某一類，每個月花多少。
public struct TrendLine: Identifiable, Hashable, Sendable {
    /// nil 是全部。
    public let category: TxCategory?
    /// 跟 TrendReport.months 一樣長、一樣的順序。
    public let amounts: [Int]

    public var id: String { category?.id.uuidString ?? "all" }
    /// 最近三個月。
    public var recent: Int { amounts.suffix(LongView.compareMonths).reduce(0, +) }
    /// 再前面三個月。
    public var previous: Int {
        amounts.dropLast(LongView.compareMonths).suffix(LongView.compareMonths).reduce(0, +)
    }
    /// 正的是變多，負的是變少。
    public var difference: Int { recent - previous }
}

/// 長期趨勢（M15）。都不含一次性。
public struct TrendReport: Hashable, Sendable {
    /// 過完的月份（yyyy-MM-01），舊的在前，6 到 12 個。
    public let months: [String]
    public let all: TrendLine
    /// 這幾個月有花過的每一類，差最多的在前。差額加起來等於 all 的差額。
    public let lines: [TrendLine]

    /// 句子講的那一類：跟全部同方向裡差最多的。全部剛好一樣多時，拿差最多的那一類。都沒有差就是 nil。
    public var lead: TrendLine? {
        let changed = lines.filter { $0.difference != 0 }
        guard all.difference != 0 else { return changed.first }
        return changed.first { $0.difference.signum() == all.difference.signum() }
    }

    /// 圖上的三段：更早的、前三個月、最近三個月。滿六個月還沒有更早的，就是兩段。
    public var periods: [Range<Int>] {
        let recent = months.count - LongView.compareMonths
        let previous = recent - LongView.compareMonths
        return [0..<previous, previous..<recent, recent..<months.count].filter { !$0.isEmpty }
    }
}

public enum TrendStatus: Hashable, Sendable {
    /// 過完的月份不到六個，還差幾個。
    case notEnough(monthsNeeded: Int)
    case ready(TrendReport)
}

/// 一整年裡的一類。
public struct YearLine: Identifiable, Hashable, Sendable {
    public let category: TxCategory
    public let total: Int

    public var id: UUID { category.id }
}

public struct MonthSpend: Hashable, Sendable {
    /// yyyy-MM-01
    public let month: String
    public let amount: Int
}

/// 年度回顧（M16、M17）。都含一次性，跟每個月的總數加起來對得上。
public struct YearReview: Hashable, Sendable {
    public let year: Int
    /// 今年還沒過完，數字算到今天。
    public let isCurrent: Bool
    public let total: Int
    /// 花最多的在前，加起來等於 total。
    public let lines: [YearLine]
    /// 那一年不是從一月開始記，是從哪個月。
    public let startMonth: String?
    /// 過完了但一筆紀錄都沒有的月份。
    public let missing: [String]
    /// 過完的月份裡花最少、最多的，沒有紀錄的不列。有紀錄的不到三個月就沒有。一樣多取前面的月份。
    public let lowest: MonthSpend?
    public let highest: MonthSpend?
}

public enum LongView {
    /// 幾個月比幾個月。
    public static let compareMonths = 3
    /// 趨勢圖最多畫幾個月。
    public static let trendMonths = 12
    /// 趨勢先列幾類。
    public static let topTrendLines = 4
    /// 一年至少幾個過完的月份才有回顧。
    public static let minReviewMonths = 3
    /// 回顧先列幾類。
    public static let topYearLines = 5

    // MARK: - 長期趨勢

    public static func trend(today: String, transactions: [Txn], book: CategoryBook, days: Days) -> TrendStatus {
        let alive = transactions.filter { $0.deletedAt == nil }
        let months = finishedMonths(today: today, firstDay: firstDay(of: alive), days: days)
        let needed = compareMonths * 2 - months.count
        guard needed <= 0 else { return .notEnough(monthsNeeded: needed) }

        let slots = Dictionary(uniqueKeysWithValues: months.enumerated().map { ($0.element.prefix(7), $0.offset) })
        let empty = Array(repeating: 0, count: months.count)
        var all = empty
        var categories: [UUID: TxCategory] = [:]
        var amounts: [UUID: [Int]] = [:]
        for row in alive where row.type == .expense && !row.isOneOff {
            guard let slot = slots[row.occurredOn.prefix(7)] else { continue }
            let category = book.category(of: row)
            categories[category.id] = category
            amounts[category.id, default: empty][slot] += row.amount
            all[slot] += row.amount
        }
        let lines = categories.values
            .map { TrendLine(category: $0, amounts: amounts[$0.id] ?? empty) }
            .sorted(by: isBiggerChange)
        return .ready(TrendReport(months: months, all: TrendLine(category: nil, amounts: all), lines: lines))
    }

    /// 差得多的在前；一樣多就看花得多的，再照名字，順序每次都一樣。
    private static func isBiggerChange(_ a: TrendLine, _ b: TrendLine) -> Bool {
        let changeA = abs(a.difference)
        let changeB = abs(b.difference)
        if changeA != changeB { return changeA > changeB }
        let totalA = a.amounts.reduce(0, +)
        let totalB = b.amounts.reduce(0, +)
        if totalA != totalB { return totalA > totalB }
        let nameA = a.category?.name ?? ""
        let nameB = b.category?.name ?? ""
        return nameA == nameB ? a.id < b.id : nameA < nameB
    }

    /// 最近過完的月份，舊的在前，最多 trendMonths 個。
    private static func finishedMonths(today: String, firstDay: String?, days: Days) -> [String] {
        guard let firstDay else { return [] }
        let firstMonth = days.monthStart(of: firstDay)
        return (1...trendMonths).reversed()
            .map { days.adding(months: -$0, toMonthOf: today) }
            .filter { $0 >= firstMonth }
    }

    // MARK: - 年度回顧

    /// 有回顧可以看的年份，舊的在前，中間不會跳號。
    public static func reviewYears(today: String, transactions: [Txn], days: Days) -> [Int] {
        guard let first = firstDay(of: transactions.filter({ $0.deletedAt == nil })) else { return [] }
        let start = year(of: first)
        let end = year(of: today)
        guard start <= end else { return [] }
        return (start...end).filter {
            finishedMonths(inYear: $0, today: today, firstDay: first, days: days).count >= minReviewMonths
        }
    }

    /// 打開時先看哪一年：最近過完的那一年，沒有就看今年。
    public static func openingYear(in years: [Int], today: String) -> Int? {
        years.last { $0 < year(of: today) } ?? years.last
    }

    /// 還沒有回顧可以看時，最快哪一年會有。今年剩的月份不夠就是明年。
    public static func firstReviewYear(today: String, transactions: [Txn]) -> Int {
        let first = firstDay(of: transactions.filter { $0.deletedAt == nil }) ?? today
        let start = max(first, String(format: "%04d-01-01", year(of: today)))
        return monthNumber(of: start) + minReviewMonths - 1 <= 12 ? year(of: start) : year(of: start) + 1
    }

    public static func review(
        year: Int, today: String, transactions: [Txn], book: CategoryBook, days: Days
    ) -> YearReview {
        let alive = transactions.filter { $0.deletedAt == nil }
        let first = firstDay(of: alive)
        let prefix = String(format: "%04d-", year)
        let rows = alive.filter { $0.occurredOn.hasPrefix(prefix) && $0.occurredOn <= today }

        var recorded = Set<String>()
        var byMonth: [String: Int] = [:]
        var categories: [UUID: TxCategory] = [:]
        var totals: [UUID: Int] = [:]
        for row in rows {
            let month = days.monthStart(of: row.occurredOn)
            recorded.insert(month)
            guard row.type == .expense else { continue }
            let category = book.category(of: row)
            categories[category.id] = category
            totals[category.id, default: 0] += row.amount
            byMonth[month, default: 0] += row.amount
        }
        let lines = categories.values
            .map { YearLine(category: $0, total: totals[$0.id] ?? 0) }
            .sorted(by: isBiggerTotal)

        let finished = finishedMonths(inYear: year, today: today, firstDay: first, days: days)
        let months = finished.filter { recorded.contains($0) }.map { MonthSpend(month: $0, amount: byMonth[$0] ?? 0) }
        let canRank = months.count >= minReviewMonths
        let start = first.flatMap { day in
            day.hasPrefix(prefix) && monthNumber(of: day) > 1 ? days.monthStart(of: day) : nil
        }
        return YearReview(
            year: year,
            isCurrent: year == Self.year(of: today),
            total: lines.reduce(0) { $0 + $1.total },
            lines: lines,
            startMonth: start,
            missing: finished.filter { !recorded.contains($0) },
            lowest: canRank ? months.min { ($0.amount, $0.month) < ($1.amount, $1.month) } : nil,
            highest: canRank ? months.min { (-$0.amount, $0.month) < (-$1.amount, $1.month) } : nil
        )
    }

    private static func isBiggerTotal(_ a: YearLine, _ b: YearLine) -> Bool {
        if a.total != b.total { return a.total > b.total }
        if a.category.name != b.category.name { return a.category.name < b.category.name }
        return a.id.uuidString < b.id.uuidString
    }

    /// 那一年過完的月份，第一筆紀錄以前的不算。
    private static func finishedMonths(inYear year: Int, today: String, firstDay: String?, days: Days) -> [String] {
        guard let firstDay else { return [] }
        let firstMonth = days.monthStart(of: firstDay)
        let current = days.monthStart(of: today)
        return (1...12)
            .map { String(format: "%04d-%02d-01", year, $0) }
            .filter { $0 >= firstMonth && $0 < current }
    }

    // MARK: - 小工具

    static func year(of day: String) -> Int { Int(day.prefix(4)) ?? 0 }

    private static func monthNumber(of day: String) -> Int { Int(day.dropFirst(5).prefix(2)) ?? 0 }

    private static func firstDay(of rows: [Txn]) -> String? { rows.map(\.occurredOn).min() }
}
