import XCTest
@testable import FinanceCore

/// 「水族館玩了一個多月」的示範資料：畫面測試靠它走月結、早上揭曉、買造景、深度，這裡先確認條件真的成立。
final class AquariumDemoTests: XCTestCase {
    private let days = Days.taipei

    private func make(_ today: String) -> (demo: AquariumDemo, rows: [Txn]) {
        let rows = DemoData.byCategory.transactions(today: today, days: days)
        return (AquariumDemo(today: today, transactions: rows, days: days), rows)
    }

    func testLastMonthCanBeClosed() {
        let (demo, rows) = make("2026-12-03")
        XCTAssertEqual(
            MonthClose.pending(today: "2026-12-03", state: demo.state, transactions: rows, days: days), "2026-11"
        )
    }

    func testHasANightToRevealAndCanBuy() throws {
        let (demo, _) = make("2026-11-25")
        XCTAssertEqual(AquariumNight.due(demo.state, today: "2026-11-25"), "2026-11-24")
        XCTAssertEqual(demo.state.swimming(in: .daily).map(\.id), ["D01", "D02"])
        let stone = try XCTUnwrap(Decor.named("G02"))
        XCTAssertNil(AquariumRules.buyProblem(stone, state: demo.state))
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
