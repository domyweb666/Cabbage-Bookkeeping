import XCTest
@testable import FinanceCore

/// 「水族館玩了一個多月」的示範資料：畫面測試靠它走月結、孵化、買造景、深度，這裡先確認條件真的成立。
final class AquariumDemoTests: XCTestCase {
    private let days = Days.taipei

    private func make(_ today: String) -> (demo: AquariumDemo, rows: [Txn]) {
        let rows = DemoData.byCategory.transactions(today: today, days: days)
        return (AquariumDemo(today: today, transactions: rows, days: days), rows)
    }

    func testLastMonthCanBeClosedAndVisitorStays() {
        let (demo, rows) = make("2026-12-03")
        let pending = MonthClose.pending(today: "2026-12-03", state: demo.state, transactions: rows, days: days)
        XCTAssertEqual(pending, "2026-11")
        var state = demo.state
        let settled = Visitors.settle(
            &state, today: "2026-12-03", transactions: rows, reconciliations: demo.reconciliations,
            book: CategoryBook(), days: days
        )
        XCTAssertEqual(settled.count, 1)
        XCTAssertEqual(state.visitors["2026-11"]?.stayed, true)
    }

    func testCanHatchAndBuy() throws {
        let (demo, rows) = make("2026-11-25")
        let snapshot = AquariumSnapshot(
            transactions: rows, budgets: [], fixed: [], reconciliations: demo.reconciliations, goals: [demo.goal],
            state: demo.state, book: CategoryBook(), today: "2026-11-25", days: days
        )
        var state = demo.state
        AquariumRules.refresh(&state, snapshot: snapshot, on: "2026-11-25")
        let butterfly = try XCTUnwrap(Fish.named("D03"))
        XCTAssertNil(AquariumRules.hatchProblem(butterfly, state: state))
        let stone = try XCTUnwrap(Decor.named("G02"))
        XCTAssertNil(AquariumRules.buyProblem(stone, state: state))
    }

    /// 這個月 5 號領了薪水，再對一次帳會比月初那次深。
    func testReconcilingAgainGoesDeeper() {
        let (demo, rows) = make("2026-11-25")
        let before = Depth.percent(goal: demo.goal, transactions: rows, reconciliations: demo.reconciliations)
        let net = Reconcile.bookNet(of: rows, ledger: Ledger.mainID)
        let again = Reconciliation(
            ledgerId: nil, day: "2026-11-25", balance: 20000 + net, bookNet: net, difference: 0, adjustmentId: nil,
            createdAt: Date(timeIntervalSince1970: 2_000_000_000)
        )
        let after = Depth.percent(
            goal: demo.goal, transactions: rows, reconciliations: demo.reconciliations + [again]
        )
        XCTAssertGreaterThan(before, 0)
        XCTAssertGreaterThan(after, before)
    }
}
