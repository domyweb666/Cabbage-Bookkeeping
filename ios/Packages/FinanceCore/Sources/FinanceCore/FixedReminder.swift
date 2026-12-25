import Foundation

// 固定支出到期前的提醒：哪一天、幾點、寫什麼。
// 這裡只算，不碰系統的通知；排進手機是 app 那邊的事（Features/Fixed/FixedReminders.swift）。

/// 提前幾天提醒。
public enum FixedReminderLead: Int, Codable, CaseIterable, Hashable, Sendable {
    case oneDay = 1
    case threeDays = 3
}

/// 一則要發的提醒。
public struct FixedReminder: Hashable, Sendable {
    /// 同一項、同一期永遠是同一個，重排的時候不會變成兩則。
    public let id: String
    public let itemId: UUID
    /// 到期（自動記）的那天。
    public let due: String
    /// 發提醒的那天。
    public let fireDay: String
    /// 幾點發。
    public let hour: Int
    public let body: String

    public var year: Int { Int(fireDay.prefix(4)) ?? 0 }
    public var month: Int { Int(fireDay.dropFirst(5).prefix(2)) ?? 0 }
    public var day: Int { Days.number(of: fireDay) }
}

public enum FixedReminderPlan {
    /// 早上 9 點發。
    public static let hour = 9
    /// 這個 app 排的提醒都用這個開頭，清的時候靠它認。
    public static let idPrefix = "fixedReminder."
    /// 一支 app 最多 64 則待發的通知，留一些給別的用。
    public static let limit = 40
    /// 每月的往後排幾期。很久沒開 app 也還收得到。
    static let monthlyPeriods = 12
    static let yearlyPeriods = 2

    /// 從現在起要發的提醒，照時間排，最多 limit 則。
    /// - 沒開提醒的、刪掉的不排。
    /// - 沒有那一天的月份，到期日是那個月最後一天，提醒從那天往前算。
    /// - 發的時間已經過了的那一期不排。
    public static func upcoming(
        items: [FixedExpense], leads: [UUID: FixedReminderLead], now: Date, days: Days,
        limit: Int = FixedReminderPlan.limit, title: (FixedExpense) -> String,
        money: (FixedExpense) -> String = { Money.twd($0.amount) }
    ) -> [FixedReminder] {
        let today = days.day(of: now)
        var rows: [FixedReminder] = []
        for item in items where item.endedOn == nil {
            guard let lead = leads[item.id] else { continue }
            let name = title(item)
            var from = today
            for _ in 0..<(item.schedule.isYearly ? yearlyPeriods : monthlyPeriods) {
                guard let due = item.nextDue(from: from, days: days) else { break }
                let fireDay = days.adding(days: -lead.rawValue, to: due)
                if let moment = moment(of: fireDay, days: days), moment > now {
                    rows.append(FixedReminder(
                        id: id(item: item.id, due: due), itemId: item.id, due: due, fireDay: fireDay, hour: hour,
                        body: body(lead: lead, title: name, money: money(item))
                    ))
                }
                let next = days.adding(days: 1, to: due)
                // 日期壞掉時 adding 會原樣回傳，不能一直繞。
                guard next > due else { break }
                from = next
            }
        }
        rows.sort { ($0.fireDay, $0.id) < ($1.fireDay, $1.id) }
        return Array(rows.prefix(max(0, limit)))
    }

    public static func id(item: UUID, due: String) -> String {
        idPrefix + item.uuidString + "." + due
    }

    /// 通知上的那一句：「明天扣 Netflix NT$390」。
    public static func body(lead: FixedReminderLead, title: String, amount: Int) -> String {
        body(lead: lead, title: title, money: Money.twd(amount))
    }

    /// money 是寫好的金額。提醒是每一本帳的固定支出都會發，不能看「現在開著哪一本」，所以要呼叫的人講清楚是哪一種錢。
    public static func body(lead: FixedReminderLead, title: String, money: String) -> String {
        let when: String
        switch lead {
        case .oneDay: when = "明天"
        case .threeDays: when = "3 天後"
        }
        return "\(when)扣 \(title) \(money)"
    }

    /// 那一天發提醒的時間點。
    static func moment(of day: String, days: Days) -> Date? {
        let parts = day.split(separator: "-").compactMap { Int($0) }
        guard parts.count == 3 else { return nil }
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = days.timeZone
        var at = DateComponents()
        at.year = parts[0]
        at.month = parts[1]
        at.day = parts[2]
        at.hour = hour
        return calendar.date(from: at)
    }
}
