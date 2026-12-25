import XCTest
@testable import FinanceCore

private let days = Days.taipei
private let epoch = Date(timeIntervalSince1970: 0)

private func item(_ amount: Int, _ schedule: FixedSchedule, note: String = "Netflix") -> FixedExpense {
    FixedExpense(
        fields: FixedFields(amount: amount, categoryId: Categories.named("居住").id, note: note, schedule: schedule),
        startsOn: "2026-01-01", createdAt: epoch
    )
}

/// 那一天的幾點（台北）。
private func at(_ day: String, hour: Int = 12) -> Date {
    (days.date(of: day) ?? epoch).addingTimeInterval(Double(hour - 12) * 3600)
}

private func plan(
    _ items: [FixedExpense], _ lead: FixedReminderLead = .oneDay, now: Date, limit: Int = FixedReminderPlan.limit
) -> [FixedReminder] {
    FixedReminderPlan.upcoming(
        items: items, leads: Dictionary(uniqueKeysWithValues: items.map { ($0.id, lead) }),
        now: now, days: days, limit: limit, title: { $0.note }
    )
}

final class FixedReminderTests: XCTestCase {
    func testDayBeforeAtNine() {
        let netflix = item(390, .monthly(day: 5))
        let rows = plan([netflix], now: at("2026-11-25", hour: 10))
        XCTAssertEqual(rows.count, 12)
        let first = rows[0]
        XCTAssertEqual(first.due, "2026-12-05")
        XCTAssertEqual(first.fireDay, "2026-12-04")
        XCTAssertEqual([first.year, first.month, first.day, first.hour], [2026, 12, 4, 9])
        XCTAssertEqual(first.body, "明天扣 Netflix NT$390")
        XCTAssertEqual(first.id, "fixedReminder.\(netflix.id.uuidString).2026-12-05")
        XCTAssertEqual(first.itemId, netflix.id)
        XCTAssertEqual(rows.last?.due, "2027-11-05")
    }

    func testThreeDaysBeforeCrossesMonth() {
        let rows = plan([item(12000, .monthly(day: 1), note: "房租")], .threeDays, now: at("2026-11-10"))
        XCTAssertEqual(rows.prefix(4).map(\.fireDay), ["2026-11-28", "2026-12-29", "2027-01-29", "2027-02-26"])
        XCTAssertEqual(rows[0].body, "3 天後扣 房租 NT$12,000")
    }

    /// 沒有 31 號的月份，到期日是最後一天，提醒跟著往前。
    func testShortMonthsUseLastDay() {
        let rows = plan([item(699, .monthly(day: 31))], now: at("2026-11-01", hour: 8))
        XCTAssertEqual(
            rows.prefix(6).map(\.due),
            ["2026-11-30", "2026-12-31", "2027-01-31", "2027-02-28", "2027-03-31", "2027-04-30"]
        )
        XCTAssertEqual(
            rows.prefix(6).map(\.fireDay),
            ["2026-11-29", "2026-12-30", "2027-01-30", "2027-02-27", "2027-03-30", "2027-04-29"]
        )
    }

    /// 當天 9 點前還排得進去，9 點一到就看下一期。
    func testPassedTimeSkipsThatPeriod() {
        let netflix = item(390, .monthly(day: 5))
        XCTAssertEqual(plan([netflix], now: at("2026-12-04", hour: 8)).first?.fireDay, "2026-12-04")
        XCTAssertEqual(plan([netflix], now: at("2026-12-04", hour: 9)).first?.fireDay, "2027-01-04")
        XCTAssertEqual(plan([netflix], now: at("2026-12-05", hour: 8)).first?.fireDay, "2027-01-04")
        // 前三天的，剩兩天才打開：這一期不補發。
        XCTAssertEqual(plan([netflix], .threeDays, now: at("2026-12-03")).first?.fireDay, "2027-01-02")
    }

    func testEndedOrOffAreNotScheduled() {
        let netflix = item(390, .monthly(day: 5))
        let now = at("2026-11-25")
        XCTAssertTrue(plan([netflix.ended(on: "2026-11-25")], now: now).isEmpty)
        let none = FixedReminderPlan.upcoming(items: [netflix], leads: [:], now: now, days: days) { $0.note }
        XCTAssertTrue(none.isEmpty)
        // 復原刪除就排回來。
        XCTAssertFalse(plan([netflix.ended(on: "2026-11-25").resumed()], now: now).isEmpty)
    }

    func testYearly() {
        let rows = plan([item(12000, .yearly(month: 3, day: 15), note: "車險")], .threeDays, now: at("2026-11-25"))
        XCTAssertEqual(rows.map(\.due), ["2027-03-15", "2028-03-15"])
        XCTAssertEqual(rows.map(\.fireDay), ["2027-03-12", "2028-03-12"])
        let leap = plan([item(500, .yearly(month: 2, day: 29))], now: at("2026-11-25"))
        XCTAssertEqual(leap.map(\.due), ["2027-02-28", "2028-02-29"])
        XCTAssertEqual(leap.map(\.fireDay), ["2027-02-27", "2028-02-28"])
    }

    /// 很多項的時候拿最近的，不超過上限。
    func testKeepsNearestWithinLimit() {
        let items = (1...10).map { item(100 * $0, .monthly(day: $0), note: "第 \($0) 項") }
        let rows = plan(items, now: at("2026-11-25"))
        XCTAssertEqual(rows.count, FixedReminderPlan.limit)
        XCTAssertLessThan(FixedReminderPlan.limit, 64)
        XCTAssertEqual(Set(rows.map(\.id)).count, rows.count)
        XCTAssertEqual(rows.map(\.fireDay), rows.map(\.fireDay).sorted())
        XCTAssertEqual(rows.first?.fireDay, "2026-11-30")
        XCTAssertEqual(rows.last?.fireDay, "2027-03-09")
        XCTAssertEqual(plan(items, now: at("2026-11-25"), limit: 3).map(\.due), ["2026-12-01", "2026-12-02", "2026-12-03"])
        XCTAssertTrue(rows.allSatisfy { $0.id.hasPrefix(FixedReminderPlan.idPrefix) })
    }

    /// 改了金額，提醒上是新的金額。
    func testUsesCurrentAmount() {
        let netflix = item(390, .monthly(day: 5))
        var fields = netflix.fields
        fields.amount = 450
        let rows = plan([netflix.applying(fields, on: "2026-11-25")], now: at("2026-11-25"))
        XCTAssertEqual(rows.first?.body, "明天扣 Netflix NT$450")
    }

    func testMomentIsNineLocal() {
        XCTAssertEqual(FixedReminderPlan.moment(of: "2026-12-04", days: days), at("2026-12-04", hour: 9))
        XCTAssertNil(FixedReminderPlan.moment(of: "壞掉", days: days))
    }

    func testWordsHaveNoForbiddenOnes() {
        let lines = FixedReminderLead.allCases.map { FixedReminderPlan.body(lead: $0, title: "房租", amount: 12000) }
        for line in lines {
            for word in AnalysisText.forbidden {
                XCTAssertFalse(line.contains(word), "「\(line)」裡有禁用字「\(word)」")
            }
        }
    }
}
