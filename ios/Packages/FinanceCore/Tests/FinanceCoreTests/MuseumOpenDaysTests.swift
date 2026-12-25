@testable import FinanceCore
import XCTest

/// 帳本上的「館開了幾天」「這天沒記，館沒開」。
final class MuseumOpenDaysTests: XCTestCase {
    private let days = Days.taipei
    private let today = "2026-12-23"

    private func make(openedOn day: String? = "2026-12-01", _ log: [MuseumDayLog]) -> MuseumState {
        var state = MuseumState(openedOn: day)
        state.log = log
        return state
    }

    private func quiet(_ state: MuseumState, recorded: Set<String> = [], month: String = "2026-12-23") -> [String] {
        state.quietDays(month: month, today: today, recorded: recorded, days: days)
            .map { $0.isNoSpend ? "\($0.day) 沒花錢" : $0.day }
    }

    /// isOpen 靠這兩個數字分出記帳和對帳、月結。改了數值這裡會先紅。
    func testNumbersCanBeToldApart() {
        let params = MuseumParams.standard
        XCTAssertLessThan(params.perEntry.reduce(0, +), params.reconcile)
        XCTAssertEqual(params.monthClose % params.reconcile, 0)
    }

    func testWhatCountsAsOpen() {
        XCTAssertTrue(MuseumDayLog(day: today, mats: MuseumMats(shop: 1)).isOpen)
        XCTAssertTrue(MuseumDayLog(day: today, free: 4, noSpend: true).isOpen)
        XCTAssertTrue(MuseumDayLog(day: today, tickets: 5).isOpen, "賣了門票就是有開")
        XCTAssertTrue(MuseumDayLog(day: today, free: 2).isOpen, "只記了其他類的帳")
        XCTAssertTrue(MuseumDayLog(day: today, free: 7).isOpen, "記了一筆其他，又對帳")
        XCTAssertFalse(MuseumDayLog(day: today, free: 5).isOpen, "只對帳")
        XCTAssertFalse(MuseumDayLog(day: today, free: 10).isOpen, "只月結")
        XCTAssertFalse(MuseumDayLog(day: today, free: 15).isOpen, "對帳加月結")
        XCTAssertFalse(MuseumDayLog(day: today).isOpen)
    }

    func testQuietDays() {
        let state = make([
            MuseumDayLog(day: "2026-12-18", mats: MuseumMats(food: 2)),
            MuseumDayLog(day: "2026-12-20", free: 5),
            MuseumDayLog(day: "2026-12-21", free: 4, noSpend: true),
        ])
        XCTAssertEqual(
            quiet(state, recorded: ["2026-12-19"]),
            ["2026-12-20", "2026-12-21 沒花錢", "2026-12-22"],
            "18 號以前不知道，18 號有開，19 號有帳，今天還沒過完"
        )
        XCTAssertEqual(quiet(state, month: "2026-11-01"), [], "開始有紀錄之前的月份")
        XCTAssertEqual(quiet(make([])), [], "剛更新，一天紀錄都沒有")
    }

    func testNoSpendToday() {
        let state = make([MuseumDayLog(day: today, free: 4, noSpend: true)])
        XCTAssertEqual(quiet(state), ["2026-12-23 沒花錢"])
        XCTAssertEqual(quiet(state, recorded: [today]), [], "後來又有帳就照平常的一天")
    }

    func testOpenDaysInMonth() {
        let log = [
            MuseumDayLog(day: "2026-11-30", mats: MuseumMats(food: 2)),
            MuseumDayLog(day: "2026-12-01", mats: MuseumMats(food: 2)),
            MuseumDayLog(day: "2026-12-02", free: 5),
            MuseumDayLog(day: "2026-12-05", free: 4, noSpend: true),
        ]
        let old = make(openedOn: "2026-11-30", log)
        XCTAssertEqual(old.openDays(month: today, days: days), MuseumMonthOpen(count: 2, since: nil))
        XCTAssertEqual(old.openDays(month: "2026-11-01", days: days), MuseumMonthOpen(count: 1, since: nil))
        XCTAssertNil(old.openDays(month: "2026-10-01", days: days))
        XCTAssertNil(make([]).openDays(month: today, days: days))
    }

    /// 月中才更新：前面開了幾天不知道，要說從哪天算起。
    func testOpenDaysSinceUpdate() {
        let state = make(openedOn: "2026-11-01", [MuseumDayLog(day: "2026-12-20", mats: MuseumMats(food: 2))])
        XCTAssertEqual(state.openDays(month: today, days: days), MuseumMonthOpen(count: 1, since: "2026-12-20"))
    }

    /// 示範資料是照規則玩出來的，帳本的畫面測試靠這些：昨天有門票、12 月有沒開的日子。
    func testDemoHasLogs() throws {
        let content = MuseumDemo.mid.content(today: today, days: days)
        let museum = try XCTUnwrap(content.state.museum)
        let yesterday = try XCTUnwrap(museum.dayLog(on: "2026-12-22"))
        XCTAssertGreaterThan(yesterday.tickets, 0)
        XCTAssertTrue(yesterday.hasGains)
        XCTAssertNil(museum.dayLog(on: today))
        let recorded = Set(content.transactions.map(\.occurredOn))
        XCTAssertEqual(
            quiet(museum, recorded: recorded), ["2026-12-03", "2026-12-07", "2026-12-10", "2026-12-14", "2026-12-17"]
        )
        XCTAssertEqual(museum.openDays(month: today, days: days), MuseumMonthOpen(count: 17, since: nil))
    }
}
