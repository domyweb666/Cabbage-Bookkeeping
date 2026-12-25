import FinanceCore
import Foundation

// 帳本要問館的事：那天拿了什麼、哪幾天沒開、這個月開了幾天。規則在 FinanceCore 的 MuseumOpenDays.swift。
// 材料全 app 一份，不分帳本，所以旅行帳本和共用帳本都不畫，免得以為是那一本拿的。

/// 連續幾天館都沒開，清單上合成一列，不會洗出一長串。只有一天時 first 就是那天。
struct LedgerQuietRun: Hashable {
    /// 最近的那一天。
    let last: MuseumQuietDay
    /// 最早的那一天，yyyy-MM-dd。
    let first: String
    let count: Int
}

/// 算過的「自己記過帳的日子」。共用帳本誰記的變了就不能再用。
struct RecordedDaysCache {
    let authors: [UUID: String]
    let days: Set<String>
}

/// 帳本清單上的一天。
enum LedgerDayItem: Identifiable, Hashable {
    /// 有帳的一天。
    case section(DaySection)
    /// 沒有帳的一天：館沒開，或按過「今天沒花錢」。
    case quiet(LedgerQuietRun)

    var date: String {
        switch self {
        case .section(let section): section.day
        case .quiet(let quiet): quiet.last.day
        }
    }

    var id: String {
        switch self {
        case .section(let section): section.day
        case .quiet(let quiet): "quiet-" + quiet.last.day
        }
    }
}

/// 一天的標題右邊多畫什麼。
enum LedgerDayExtra: Hashable {
    case nothing
    /// 那天拿到的材料和門票。
    case marks(MuseumDayLog)
    /// 共用帳本，那天都是別人記的。
    case note(String)
}

extension LedgerModel {
    /// 這一本要不要畫館的東西：一般的帳本才要。
    private var showsMuseumDays: Bool {
        MuseumLayer.isOn && !loadFailed && travel == nil && !SharedLedgers.shared.isShared(currentLedgerId)
    }

    /// 有帳的日子，全部帳本自己記的都算。只記在別本的那天，也不能說沒記。
    /// 算一次就留著，紀錄變了才重算（changed()），不在每次重畫時掃整本帳。
    private var recordedDays: Set<String> {
        // 用算過的時候也要讀一下，紀錄變了畫面才會跟著重畫。
        _ = allTransactions
        let authors = SharedLedgers.shared.authors
        if let saved = cachedRecordedDays, saved.authors == authors { return saved.days }
        let made = Set(myTransactions.filter { $0.deletedAt == nil }.map(\.occurredOn))
        cachedRecordedDays = RecordedDaysCache(authors: authors, days: made)
        return made
    }

    /// 連著沒開的日子合成一段。按過「今天沒花錢」的那天自己一列。
    private func quietRuns(_ quiet: [MuseumQuietDay]) -> [LedgerQuietRun] {
        var runs: [LedgerQuietRun] = []
        for day in quiet {
            if !day.isNoSpend, let run = runs.last, !run.last.isNoSpend,
               days.adding(days: 1, to: run.last.day) == day.day {
                runs[runs.count - 1] = LedgerQuietRun(last: day, first: run.first, count: run.count + 1)
            } else {
                runs.append(LedgerQuietRun(last: day, first: day.day, count: 1))
            }
        }
        return runs
    }

    /// 帳本清單由上到下的每一天。這個月沒有帳的日子也插進來，以前的月份不插，清單才不會多出一堆空的。
    func ledgerDays(_ sections: [DaySection]) -> [LedgerDayItem] {
        let plain = sections.map { LedgerDayItem.section($0) }
        guard showsMuseumDays else { return plain }
        let recorded = recordedDays.union(sections.map(\.day))
        let quiet = museum.quietDays(month: today, today: today, recorded: recorded, days: days)
        guard !quiet.isEmpty else { return plain }
        return (plain + quietRuns(quiet).map { LedgerDayItem.quiet($0) }).sorted { $0.date > $1.date }
    }

    /// 那個月沒有帳的日子，月曆用。
    func museumQuietDays(month: String) -> [MuseumQuietDay] {
        guard showsMuseumDays else { return [] }
        return museum.quietDays(month: month, today: today, recorded: recordedDays, days: days)
    }

    /// 那個月館開了幾天。這一本不畫、那個月還沒有紀錄都是 nil。
    func museumOpenDays(month: String) -> MuseumMonthOpen? {
        guard showsMuseumDays else { return nil }
        return museum.openDays(month: month, days: days)
    }

    /// 那天拿到的材料和門票。更新前的日子沒有紀錄，是 nil，不用推的。
    func museumLog(on day: String) -> MuseumDayLog? {
        guard showsMuseumDays, let log = museum.dayLog(on: day), log.hasGains else { return nil }
        return log
    }

    func ledgerDayExtra(_ section: DaySection) -> LedgerDayExtra {
        if let log = museumLog(on: section.day) { return .marks(log) }
        let shared = SharedLedgers.shared
        guard MuseumLayer.isOn, shared.isShared(currentLedgerId) else { return .nothing }
        let writers = section.items.compactMap { shared.writer(of: $0) }
        guard let first = writers.first, writers.count == section.items.count else { return .nothing }
        let isOne = writers.allSatisfy { $0 == first }
        return .note(isOne ? Words.LedgerDay.noMaterials(by: first) : Words.LedgerDay.noMaterialsByOthers)
    }
}
