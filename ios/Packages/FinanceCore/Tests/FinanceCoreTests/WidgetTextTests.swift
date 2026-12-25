import XCTest
@testable import FinanceCore

/// 鎖定畫面小工具上的字：有預算、超出、沒訂預算、還沒打開過 App。
final class WidgetTextTests: XCTestCase {
    private func status(budget: Int, spent: Int) -> BudgetStatus {
        BudgetStatus(budget: budget, spent: spent, pending: 0, yearlyShare: 0, yearlyPaid: 0, daysLeft: 10)
    }

    private func withBudget(_ budget: Int, spent: Int) -> HomeFigures {
        HomeFigures(expense: spent, budget: status(budget: budget, spent: spent))
    }

    func testLeftToSpend() {
        let figures = withBudget(8500, spent: 7266)
        XCTAssertEqual(WidgetText.inline(figures), "還能花 1,234")
        XCTAssertEqual(WidgetText.spoken(figures), "還能花 NT$1,234，點一下記一筆")
    }

    /// 剛好花完是 0，還不算超出。
    func testExactlySpent() {
        let figures = withBudget(8500, spent: 8500)
        XCTAssertEqual(WidgetText.inline(figures), "還能花 0")
    }

    /// 超出時講超出多少，數字是正的，不出現減號。
    func testOverBudget() {
        let figures = withBudget(8500, spent: 9000)
        XCTAssertEqual(WidgetText.inline(figures), "超出 500")
        XCTAssertFalse(WidgetText.inline(figures).contains("-"))
    }

    /// 先留給固定支出的也算進去。
    func testReservedCounts() {
        let reserved = BudgetStatus(budget: 10000, spent: 3000, pending: 2000, yearlyShare: 500, yearlyPaid: 0, daysLeft: 5)
        XCTAssertEqual(WidgetText.inline(HomeFigures(expense: 3000, budget: reserved)), "還能花 4,500")
    }

    func testNoBudgetShowsSpending() {
        let figures = HomeFigures(expense: 3200, budget: nil)
        XCTAssertEqual(WidgetText.inline(figures), "本月支出 3,200")
    }

    /// 沒訂預算、這個月也還沒記：照樣有數字，是 0。
    func testNoBudgetNothingSpent() {
        XCTAssertEqual(WidgetText.inline(HomeFigures(expense: 0, budget: nil)), "本月支出 0")
    }

    func testNotStarted() {
        XCTAssertEqual(WidgetText.inline(nil), "點一下記一筆")
        XCTAssertEqual(WidgetText.spoken(nil), "點一下記一筆")
    }

    func testBigNumbersKeepCommas() {
        XCTAssertEqual(WidgetText.inline(withBudget(2_000_000, spent: 765_433)), "還能花 1,234,567")
    }

    /// 時間上面那一行很窄，最長的情況也要在 14 個字以內。
    func testInlineStaysShort() {
        let longest = WidgetText.inline(HomeFigures(expense: 9_999_999, budget: nil))
        XCTAssertLessThanOrEqual(longest.count, 14)
        XCTAssertLessThanOrEqual(WidgetText.notStarted.count, 14)
    }

    /// 空的快照（剛裝好、一筆都沒有）算得出數字，不會落到「還沒打開過」。
    func testEmptySnapshotStillHasFigures() {
        let snapshot = WidgetSnapshot(today: "2026-12-25", transactions: [], budgets: [], fixed: [])
        let figures = snapshot.figures(today: "2026-12-25", days: Days.taipei)
        XCTAssertEqual(WidgetText.inline(figures), "本月支出 0")
    }
}
