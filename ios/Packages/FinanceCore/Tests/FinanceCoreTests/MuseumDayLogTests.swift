@testable import FinanceCore
import XCTest

/// 每天的營業紀錄，和今天那幾筆各拿了什麼。
final class MuseumDayLogTests: XCTestCase {
    private let days = Days.taipei
    private let firstDay = "2026-12-23"
    private let nextDay = "2026-12-24"

    private func fresh() -> MuseumState { MuseumState(openedOn: firstDay) }

    private func row(_ category: String, on day: String = "2026-12-23", minute: Int = 0) -> Txn {
        let kind = Categories.named(category)
        let noon = days.date(of: day) ?? Date(timeIntervalSince1970: 0)
        return Txn(
            fields: TxnFields(type: kind.kind, amount: 100, occurredOn: day, categoryId: kind.id),
            createdAt: noon.addingTimeInterval(Double(minute) * 60), timeZone: "Asia/Taipei"
        )
    }

    private func credit(_ state: inout MuseumState, _ rows: [Txn], today: String = "2026-12-23") {
        MuseumRules.creditEntries(&state, today: today, transactions: rows, days: days)
    }

    private func gains(_ state: MuseumState, _ rows: [Txn], today: String = "2026-12-23") -> [MuseumGain] {
        MuseumRules.todayGains(state, today: today, transactions: rows, days: days)
    }

    // MARK: 營業紀錄

    func testEntriesAddUpAndFourthGivesNothing() {
        var state = fresh()
        XCTAssertEqual(state.log, [], "剛開館沒有紀錄，開館送的不算")
        let rows = [
            row("飲食", minute: 0), row("交通", minute: 1), row("居住", minute: 2), row("購物", minute: 3),
        ]
        credit(&state, Array(rows.prefix(1)))
        XCTAssertEqual(state.log, [MuseumDayLog(day: firstDay, mats: MuseumMats(food: 2))])
        credit(&state, Array(rows.prefix(2)))
        XCTAssertEqual(state.log, [MuseumDayLog(day: firstDay, mats: MuseumMats(food: 2, ride: 1))])
        credit(&state, Array(rows.prefix(3)))
        let three = [MuseumDayLog(day: firstDay, mats: MuseumMats(food: 2, ride: 1), free: 1)]
        XCTAssertEqual(state.log, three)
        credit(&state, rows)
        XCTAssertEqual(state.log, three, "第四筆沒有材料，也不記")
    }

    func testNoSpendDay() {
        var state = fresh()
        MuseumRules.creditNoSpend(&state, today: firstDay, days: days)
        MuseumRules.creditNoSpend(&state, today: firstDay, days: days)
        XCTAssertEqual(state.log, [MuseumDayLog(day: firstDay, free: 4, noSpend: true)], "按兩次只算一次")
    }

    func testReconcileAndMonthCloseAddToThatDay() {
        var state = fresh()
        credit(&state, [row("飲食")])
        MuseumRules.creditReconcile(&state, day: firstDay, days: days)
        MuseumRules.creditMonthClose(&state, month: "2026-11", on: firstDay)
        MuseumRules.creditReconcile(&state, day: nextDay, days: days)
        XCTAssertEqual(
            state.log, [MuseumDayLog(day: firstDay, mats: MuseumMats(food: 2), free: 15)], "這週對過了，隔天不會多一筆"
        )
    }

    func testTicketsGoToTheDayThatSoldThem() {
        var state = fresh()
        credit(&state, [row("飲食")])
        credit(&state, [row("交通", on: nextDay)], today: nextDay)
        XCTAssertEqual(state.log, [
            MuseumDayLog(day: firstDay, mats: MuseumMats(food: 2), tickets: 5),
            MuseumDayLog(day: nextDay, mats: MuseumMats(ride: 2)),
        ])
        let saved = state.log
        MuseumIncome.settle(&state, today: nextDay, days: days)
        MuseumIncome.collect(&state)
        XCTAssertEqual(state.log, saved, "重跑、收門票都不改紀錄")
    }

    func testDayWithNothingHasNoLog() {
        var state = fresh()
        credit(&state, [])
        MuseumIncome.settle(&state, today: "2026-12-30", days: days)
        XCTAssertEqual(state.log, [])
    }

    func testKeepsOnlyTheLatestDays() {
        var state = fresh()
        for index in 0..<402 {
            state.note(on: days.adding(days: index, to: firstDay)) { $0.free += 1 }
        }
        XCTAssertEqual(state.log.count, 400)
        XCTAssertEqual(state.log.first?.day, "2026-12-25", "丟最舊的兩天")
        XCTAssertEqual(state.log.last?.day, days.adding(days: 401, to: firstDay))
    }

    func testLogStaysInOrder() {
        var state = fresh()
        state.note(on: nextDay) { $0.free += 1 }
        state.note(on: firstDay) { $0.free += 2 }
        XCTAssertEqual(state.log.map(\.day), [firstDay, nextDay])
        XCTAssertEqual(state.log.map(\.free), [2, 1])
    }

    // MARK: 存檔

    func testLogIsSaved() throws {
        var state = fresh()
        credit(&state, [row("飲食"), row("居住", minute: 1)])
        MuseumIncome.settle(&state, today: nextDay, days: days)
        MuseumRules.creditNoSpend(&state, today: nextDay, days: days)
        let read = try JSONDecoder().decode(MuseumState.self, from: JSONEncoder().encode(state))
        XCTAssertEqual(read.log.count, 2)
        XCTAssertEqual(read, state)
    }

    func testOldSaveWithoutLog() throws {
        var state = fresh()
        state.tickets = 77
        let data = try JSONEncoder().encode(state)
        var json = try XCTUnwrap(JSONSerialization.jsonObject(with: data) as? [String: Any])
        XCTAssertNotNil(json.removeValue(forKey: "log"))
        let read = try JSONDecoder().decode(MuseumState.self, from: JSONSerialization.data(withJSONObject: json))
        XCTAssertEqual(read, state, "其他欄位都在，紀錄是空的")
    }

    func testBrokenLogOnlyLosesTheBrokenDays() throws {
        let json = """
        {"tickets":77,"log":[{"day":"2026-12-24","free":-3,"tickets":"壞了"},7,null,{"day":"zzz","free":1},{"free":1},
        {"day":"2026-12-23","mats":{"food":2},"noSpend":true,"tickets":5},{"day":"2026-12-24","free":9}]}
        """
        let read = try JSONDecoder().decode(MuseumState.self, from: Data(json.utf8))
        XCTAssertEqual(read.tickets, 77)
        XCTAssertEqual(read.log, [
            MuseumDayLog(day: firstDay, mats: MuseumMats(food: 2), noSpend: true, tickets: 5),
            MuseumDayLog(day: nextDay),
        ], "壞的日期丟掉、同一天只留一筆、照日子排")
        let broken = try JSONDecoder().decode(MuseumState.self, from: Data(#"{"tickets":77,"log":"壞了"}"#.utf8))
        XCTAssertEqual(broken.tickets, 77)
        XCTAssertEqual(broken.log, [])
    }

    // MARK: 今天那幾筆各拿了什麼

    func testTodayGains() {
        var state = fresh()
        let rows = [
            row("購物", minute: 3), row("飲食", minute: 0), row("交通", minute: 1), row("居住", minute: 2),
        ]
        XCTAssertEqual(gains(state, rows), [], "還沒發過")
        credit(&state, rows)
        let all = [MuseumGain(kind: .food, count: 2), MuseumGain(kind: .ride, count: 1), MuseumGain(free: 1)]
        XCTAssertEqual(gains(state, rows), all, "照記下的先後，第四筆不算")
        XCTAssertEqual(
            MuseumRules.todayGains(state, today: firstDay, transactions: rows, days: days, kindOf: { _ in .shop })
                .map(\.kind),
            [.shop, .shop, .shop], "分類怎麼對可以由 App 決定"
        )
        XCTAssertEqual(gains(state, rows, today: nextDay), [], "隔天重新算")
    }

    func testTodayGainsAfterDeleting() {
        var state = fresh()
        let first = row("飲食", minute: 0)
        let second = row("交通", minute: 1)
        credit(&state, [first, second])
        XCTAssertEqual(gains(state, [first]), [MuseumGain(kind: .food, count: 2)], "只回還在的那一筆")
        XCTAssertEqual(gains(state, []), [])
    }

    func testTodayGainsOnNoSpendDay() {
        var state = fresh()
        MuseumRules.creditNoSpend(&state, today: firstDay, days: days)
        XCTAssertEqual(gains(state, [row("飲食")]), [], "按過沒花錢，之後記的沒有拿")
    }
}
