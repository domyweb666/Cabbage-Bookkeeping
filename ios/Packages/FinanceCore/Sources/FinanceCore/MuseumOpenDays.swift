import Foundation

// 帳本要問的：某一天有沒有開館、這個月開了幾天、哪幾天沒開。
// 只看每天的營業紀錄（MuseumDayLog.swift）。開始有紀錄之前的日子一律不知道，不說沒開。

extension MuseumDayLog {
    /// 那天館有沒有開：記過帳，或按過「今天沒花錢」。只對帳、只月結也會有紀錄，但那不算開。
    public var isOpen: Bool {
        if noSpend || tickets > 0 || gross > 0 || MuseumKind.allCases.contains(where: { mats[$0] > 0 }) { return true }
        // 只拿到自選材料：記帳一天最多 4 份，對帳一次 5 份、月結一次 10 份，
        // 所以剛好是 5 的倍數就只是對帳或月結。
        return free % MuseumParams.standard.reconcile != 0
    }

    /// 那天有沒有拿到東西。
    public var hasGains: Bool {
        free > 0 || tickets > 0 || gross > 0 || MuseumKind.allCases.contains { mats[$0] > 0 }
    }
}

/// 沒有紀錄的一天：館沒開，或按過「今天沒花錢」。
public struct MuseumQuietDay: Hashable, Sendable {
    /// yyyy-MM-dd
    public let day: String
    public let isNoSpend: Bool
}

/// 一個月開了幾天。
public struct MuseumMonthOpen: Hashable, Sendable {
    public let count: Int
    /// 從這一天起才有紀錄，之前開了幾天不知道。整個月都知道是 nil。
    public let since: String?
}

extension MuseumState {
    public func dayLog(on day: String) -> MuseumDayLog? { log.last { $0.day == day } }

    /// month 那個月裡沒有帳的日子，早的在前。recorded 是有帳的日子。
    /// 開始有紀錄之前的不列；今天還沒過完，只有按過「今天沒花錢」才列。
    public func quietDays(month: String, today: String, recorded: Set<String>, days: Days) -> [MuseumQuietDay] {
        guard let first = log.first?.day else { return [] }
        let start = days.monthStart(of: month)
        let logs = Dictionary(log.map { ($0.day, $0) }, uniquingKeysWith: { one, _ in one })
        var result: [MuseumQuietDay] = []
        for number in 0..<days.length(ofMonth: start) {
            let day = days.adding(days: number, to: start)
            guard day >= first, day <= today, !recorded.contains(day) else { continue }
            if logs[day]?.noSpend == true {
                result.append(MuseumQuietDay(day: day, isNoSpend: true))
            } else if day < today, logs[day]?.isOpen != true {
                result.append(MuseumQuietDay(day: day, isNoSpend: false))
            }
        }
        return result
    }

    /// month 那個月開了幾天。那個月還沒有紀錄是 nil。
    public func openDays(month: String, days: Days) -> MuseumMonthOpen? {
        let start = days.monthStart(of: month)
        let prefix = String(start.prefix(7))
        guard let first = log.first?.day, String(first.prefix(7)) <= prefix else { return nil }
        let count = log.filter { $0.day.hasPrefix(prefix) && $0.isOpen }.count
        // 月初或開館那天起就有紀錄，這個月才算全部知道。
        let known = max(start, openedOn ?? start)
        return MuseumMonthOpen(count: count, since: first > known ? first : nil)
    }
}
