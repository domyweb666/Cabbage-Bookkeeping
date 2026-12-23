import Foundation

/// 畫面測試與示範用的假資料。三種使用者對應 .analytics/09-驗證/驗證計畫.md。
public enum DemoData: String, CaseIterable, Sendable {
    /// 剛開始用，資料不夠。
    case fresh
    /// 用了四個月，有平常範圍、有過門檻的觀察。
    case steady
    /// 中間空了一段才回來。
    case returning
    /// 用了四個月，也設了固定支出。
    case planned
    /// 用了四個月，預算訂得比花的少，看「超出」（2026-12-15）。
    case over
    /// 用了四個月，沒訂總預算，飲食、交通、居住、購物各訂一個（2026-12-15）。
    case byCategory
    /// 記了一年多，看長期趨勢和年度回顧，要配 -today 2027-01-05（LongViewDemo.swift）。
    case wholeYear

    public func transactions(today: String, days: Days) -> [Txn] {
        switch self {
        case .fresh:
            return Self.fresh(today: today, days: days)
        case .steady, .planned, .over, .byCategory:
            return Self.history(today: today, days: days, skipping: nil)
        case .returning:
            return Self.history(today: today, days: days, skipping: 4...16)
        case .wholeYear:
            return Self.wholeYearRows(today: today, days: days)
        }
    }

    public func budgets(today: String, days: Days) -> [Budget] {
        let month = days.adding(months: -2, toMonthOf: today)
        let created = days.date(of: month) ?? Date()
        switch self {
        case .fresh, .returning, .wholeYear:
            return []
        case .steady:
            return [Budget(month: month, amount: 24000, createdAt: created)]
        case .planned:
            return [Budget(month: month, amount: 36000, createdAt: created)]
        case .over:
            return [Budget(month: month, amount: 20000, createdAt: created)]
        case .byCategory:
            // 今天是 25 號時：飲食花 6,670 超出 670，居住 9,000 剛好用完，交通 5,450 還剩 550，購物 800 還剩 1,200。
            // 四類加起來 23,000 就是整個月的預算，這個月共花 23,090。
            let amounts: [(name: String, amount: Int)] = [("飲食", 6000), ("交通", 6000), ("居住", 9000), ("購物", 2000)]
            return amounts.map { item in
                Budget(month: month, amount: item.amount, createdAt: created, categoryId: Categories.named(item.name).id)
            }
        }
    }

    /// 一項這個月記過了、兩項還沒到、一項一年一次。
    public func fixed(today: String, days: Days) -> [FixedExpense] {
        guard self == .planned else { return [] }
        let month = days.monthStart(of: today)
        func item(_ name: String, _ amount: Int, _ note: String, _ schedule: FixedSchedule, order: Int) -> FixedExpense {
            FixedExpense(
                fields: FixedFields(
                    amount: amount, categoryId: Categories.named(name).id, note: note, schedule: schedule
                ),
                startsOn: month,
                createdAt: (days.date(of: month) ?? Date(timeIntervalSince1970: 0)).addingTimeInterval(Double(order))
            )
        }
        return [
            item("停車", 1500, "停車月租", .monthly(day: 3), order: 1),
            item("運動", 1200, "健身房", .monthly(day: 28), order: 2),
            item("居住", 699, "網路", .monthly(day: 30), order: 3),
            item("保險", 12000, "車險", .yearly(month: 3, day: 15), order: 4),
        ]
    }

    private static func make(
        _ name: String, _ amount: Int, _ day: String, _ days: Days, note: String = "", oneOff: Bool = false, order: Int = 0
    ) -> Txn {
        let category = Categories.named(name)
        let base = days.date(of: day) ?? Date(timeIntervalSince1970: 0)
        return Txn(
            fields: TxnFields(
                type: category.kind, amount: amount, occurredOn: day, categoryId: category.id, note: note, isOneOff: oneOff
            ),
            createdAt: base.addingTimeInterval(Double(order) * 60),
            timeZone: days.timeZone.identifier
        )
    }

    private static func fresh(today: String, days: Days) -> [Txn] {
        // 都放在這個月，月初那幾天也不會跑到上個月去。
        let start = days.monthStart(of: today)
        func day(_ back: Int) -> String { max(start, days.adding(days: -back, to: today)) }
        return [
            make("飲食", 65, day(2), days, note: "早餐", order: 1),
            make("交通", 500, day(2), days, note: "加油", order: 2),
            make("交通", 4650, day(1), days, note: "機車維修", oneOff: true, order: 3),
            make("訂閱", 390, day(1), days, note: "影音月費", order: 4),
            make("飲食", 120, day(0), days, note: "便當", order: 5),
            make("購物", 1280, day(0), days, note: "外套", order: 6),
        ]
    }

    /// 三個完整的月份加上這個月。這個月的飲食刻意多一些，用來看觀察那一句。
    private static func history(today: String, days: Days, skipping: ClosedRange<Int>?) -> [Txn] {
        var rows: [Txn] = []
        for back in (0...3).reversed() {
            let month = days.adding(months: -back, toMonthOf: today)
            let last = back == 0 ? Days.number(of: today) : days.length(ofMonth: month)
            let prefix = String(month.prefix(8))
            for number in 1...max(1, last) {
                if back == 0, let skipping, skipping.contains(number) { continue }
                let day = prefix + String(format: "%02d", number)
                let lunch = back == 0 ? 190 : 110 + back * 5
                rows.append(make("飲食", lunch, day, days, note: "午餐", order: 1))
                if number % 2 == 0 { rows.append(make("飲食", back == 0 ? 160 : 90, day, days, note: "飲料", order: 2)) }
                if number % 3 == 0 { rows.append(make("交通", 100 + back * 5, day, days, order: 3)) }
                if number % 7 == 0 { rows.append(make("日用", 260 + back * 20, day, days, order: 4)) }
                if number == 1 { rows.append(make("居住", 9000, day, days, note: "房租", order: 5)) }
                if number == 5 { rows.append(make("薪水", 42000, day, days, order: 6)) }
                if number == 6 { rows.append(make("訂閱", 390, day, days, note: "影音月費", order: 7)) }
                if number == 12 { rows.append(make("購物", 800 + back * 150, day, days, order: 8)) }
                if back == 0, number == 18 {
                    rows.append(make("交通", 4650, day, days, note: "機車維修", oneOff: true, order: 9))
                }
            }
        }
        return rows
    }
}
