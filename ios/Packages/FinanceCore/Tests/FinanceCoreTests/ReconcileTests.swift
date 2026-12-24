@testable import FinanceCore
import XCTest

/// 對帳：帳上算的、第一次對帳、少了／多了／對上、補差額、補記和刪除之後會變、一週從週一算、跨年的週。
final class ReconcileTests: XCTestCase {
    private let days = Days.taipei
    private let main = Ledger.mainID
    private let trip = UUID()

    /// 一筆手動記的。分類是收入的名字（薪水）就是收入。
    private func row(
        _ amount: Int, on day: String, _ category: String = "飲食", ledger: UUID? = nil, minute: Int = 0
    ) -> Txn {
        let c = Categories.named(category)
        let base = days.date(of: day) ?? Date(timeIntervalSince1970: 0)
        return Txn(
            fields: TxnFields(type: c.kind, amount: amount, occurredOn: day, categoryId: c.id),
            createdAt: base.addingTimeInterval(Double(minute) * 60), timeZone: "Asia/Taipei", ledgerId: ledger
        )
    }

    /// 一次對帳的紀錄。createdAt 是那天中午加幾分鐘。
    private func done(
        _ day: String, balance: Int = 0, bookNet: Int = 0, difference: Int = 0, ledger: UUID? = nil,
        adjustment: UUID? = nil, minute: Int = 0
    ) -> Reconciliation {
        let base = days.date(of: day) ?? Date(timeIntervalSince1970: 0)
        return Reconciliation(
            ledgerId: ledger, day: day, balance: balance, bookNet: bookNet, difference: difference,
            adjustmentId: adjustment, createdAt: base.addingTimeInterval(Double(minute) * 60)
        )
    }

    // MARK: - 帳上算的

    func testBookNetIsIncomeMinusExpenseOfOneLedger() {
        var deleted = row(5000, on: "2026-11-21")
        deleted.deletedAt = Date()
        let rows = [
            row(42000, on: "2026-11-05", "薪水"),
            row(300, on: "2026-11-10"),
            row(200, on: "2026-11-12", "交通"),
            row(999, on: "2026-11-12", ledger: trip),
            deleted,
        ]
        XCTAssertEqual(Reconcile.bookNet(of: rows, ledger: main), 41500)
        XCTAssertEqual(Reconcile.bookNet(of: rows, ledger: trip), -999)
        XCTAssertEqual(Reconcile.bookNet(of: [], ledger: main), 0)
    }

    // MARK: - 第一次

    func testFirstReconcileHasNoDifference() {
        XCTAssertNil(Reconcile.expected(latest: nil, bookNet: 41500))
        let check = Reconcile.check(actual: 50000, latest: nil, bookNet: 41500)
        XCTAssertTrue(check.isFirst)
        XCTAssertNil(check.expected)
        XCTAssertEqual(check.difference, 0)
        XCTAssertTrue(check.isMatched)
        XCTAssertEqual(check.missing, 0)
        XCTAssertEqual(check.extra, 0)
        XCTAssertNil(Reconcile.adjustment(for: check, day: "2026-12-01", note: "對帳差額"), "第一次不用補")
    }

    // MARK: - 對上、少了、多了

    func testMatchedMissingAndExtra() {
        // 上次對帳：真實餘額 50,000，那時帳上收入減支出是 41,500。之後又記了一筆 340 的支出。
        let last = done("2026-12-01", balance: 50000, bookNet: 41500)
        let bookNet = 41160
        XCTAssertEqual(Reconcile.expected(latest: last, bookNet: bookNet), 49660)

        let matched = Reconcile.check(actual: 49660, latest: last, bookNet: bookNet)
        XCTAssertFalse(matched.isFirst)
        XCTAssertTrue(matched.isMatched)
        XCTAssertEqual(matched.difference, 0)
        XCTAssertNil(Reconcile.adjustment(for: matched, day: "2026-12-08", note: "對帳差額"))

        let missing = Reconcile.check(actual: 49320, latest: last, bookNet: bookNet)
        XCTAssertEqual(missing.expected, 49660)
        XCTAssertEqual(missing.difference, -340)
        XCTAssertFalse(missing.isMatched)
        XCTAssertEqual(missing.missing, 340)
        XCTAssertEqual(missing.extra, 0)
        let expense = Reconcile.adjustment(for: missing, day: "2026-12-08", note: "對帳差額")
        XCTAssertEqual(expense?.type, .expense)
        XCTAssertEqual(expense?.amount, 340)
        XCTAssertEqual(expense?.categoryId, Categories.named("其他").id)
        XCTAssertEqual(expense?.occurredOn, "2026-12-08")
        XCTAssertEqual(expense?.note, "對錢時補的")
        XCTAssertEqual(expense?.isOneOff, false)

        let extra = Reconcile.check(actual: 50000, latest: last, bookNet: bookNet)
        XCTAssertEqual(extra.difference, 340)
        XCTAssertEqual(extra.missing, 0)
        XCTAssertEqual(extra.extra, 340)
        let income = Reconcile.adjustment(for: extra, day: "2026-12-08", note: "對帳差額")
        XCTAssertEqual(income?.type, .income)
        XCTAssertEqual(income?.amount, 340)
        XCTAssertEqual(income?.categoryId, Categories.named("其他收入").id)
    }

    func testBalanceCanBeZeroOrNegative() {
        let last = done("2026-12-01", balance: 0, bookNet: 0)
        XCTAssertEqual(Reconcile.check(actual: 0, latest: last, bookNet: 0).difference, 0)
        // 帳上多記了 500 的支出，真實餘額還是 0：多了 500。
        XCTAssertEqual(Reconcile.check(actual: 0, latest: last, bookNet: -500).extra, 500)
        XCTAssertEqual(Reconcile.check(actual: -200, latest: last, bookNet: 0).missing, 200)
    }

    // MARK: - 對完之後帳又動了

    func testBackfillAndDeleteChangeWhatIsExpected() {
        var rows = [row(42000, on: "2026-11-05", "薪水"), row(500, on: "2026-11-10")]
        let last = done("2026-11-15", balance: 50000, bookNet: Reconcile.bookNet(of: rows, ledger: main))
        XCTAssertEqual(last.bookNet, 41500)
        XCTAssertEqual(Reconcile.expected(latest: last, bookNet: Reconcile.bookNet(of: rows, ledger: main)), 50000)

        // 補記一筆對帳以前的日期：不用管它的日期，帳上應該有的就少 200。
        rows.append(row(200, on: "2026-11-08"))
        XCTAssertEqual(Reconcile.expected(latest: last, bookNet: Reconcile.bookNet(of: rows, ledger: main)), 49800)

        // 刪掉原本那筆 500：帳上應該有的多 500。
        rows[1].deletedAt = Date()
        XCTAssertEqual(Reconcile.expected(latest: last, bookNet: Reconcile.bookNet(of: rows, ledger: main)), 50300)

        // 別本帳記的不影響。
        rows.append(row(9999, on: "2026-11-20", ledger: trip))
        XCTAssertEqual(Reconcile.expected(latest: last, bookNet: Reconcile.bookNet(of: rows, ledger: main)), 50300)
    }

    func testAdjustmentBringsTheBookBack() throws {
        var rows = [row(42000, on: "2026-11-05", "薪水"), row(500, on: "2026-11-10")]
        let first = done("2026-11-15", balance: 50000, bookNet: 41500)

        // 一週後真實餘額是 49,660，帳上沒動：少了 340。
        let check = Reconcile.check(actual: 49660, latest: first, bookNet: Reconcile.bookNet(of: rows, ledger: main))
        XCTAssertEqual(check.missing, 340)
        let fields = try XCTUnwrap(Reconcile.adjustment(for: check, day: "2026-11-22", note: "對帳差額"))
        let fix = Txn(fields: fields, createdAt: Date(), timeZone: "Asia/Taipei")
        rows.append(fix)
        let net = Reconcile.bookNet(of: rows, ledger: main)
        XCTAssertEqual(net, 41160)
        let second = done(
            "2026-11-22", balance: 49660, bookNet: net, difference: check.difference, adjustment: fix.id, minute: 1
        )
        XCTAssertEqual(second.difference, -340)
        XCTAssertEqual(second.adjustmentId, fix.id)

        // 補完之後馬上再對一次，同一個餘額就對上了。
        let again = Reconcile.check(actual: 49660, latest: second, bookNet: Reconcile.bookNet(of: rows, ledger: main))
        XCTAssertTrue(again.isMatched)
        XCTAssertEqual(again.expected, 49660)
    }

    // MARK: - 最後一次

    func testLatestIsPerLedgerAndByCreationTime() {
        let early = done("2026-12-01", balance: 1)
        let late = done("2026-12-08", balance: 2)
        let sameDayLater = done("2026-12-08", balance: 3, minute: 5)
        let other = done("2026-12-10", balance: 4, ledger: trip)
        let list = [late, sameDayLater, early, other]
        XCTAssertEqual(Reconcile.latest(in: list, ledger: main)?.balance, 3)
        XCTAssertEqual(Reconcile.latest(in: [late, early], ledger: main)?.balance, 2)
        XCTAssertEqual(Reconcile.latest(in: list, ledger: trip)?.balance, 4)
        XCTAssertNil(Reconcile.latest(in: list, ledger: UUID()))
        XCTAssertNil(Reconcile.latest(in: [], ledger: main))
        // ledgerId 是 nil 的算「我的帳本」；直接寫「我的帳本」編號的也是同一本。
        let explicit = done("2026-12-12", balance: 5, ledger: Ledger.mainID)
        XCTAssertEqual(Reconcile.latest(in: list + [explicit], ledger: main)?.balance, 5)
    }

    // MARK: - 一週從週一算

    func testWeekStartsOnMonday() {
        // 2026-12-14 是週一，12-20 是週日。
        XCTAssertEqual(days.weekday(of: "2026-12-14"), 1)
        XCTAssertEqual(days.weekday(of: "2026-12-20"), 0)
        XCTAssertEqual(Reconcile.weekStart(of: "2026-12-14", days: days), "2026-12-14")
        XCTAssertEqual(Reconcile.weekStart(of: "2026-12-16", days: days), "2026-12-14")
        XCTAssertEqual(Reconcile.weekStart(of: "2026-12-20", days: days), "2026-12-14")
        XCTAssertEqual(Reconcile.weekStart(of: "2026-12-21", days: days), "2026-12-21")
        // 跨月。
        XCTAssertEqual(Reconcile.weekStart(of: "2026-12-01", days: days), "2026-11-30")
        // 閏年：2024-03-01 是週五。
        XCTAssertEqual(Reconcile.weekStart(of: "2024-03-01", days: days), "2024-02-26")
    }

    func testWeekAcrossNewYear() {
        // 2027-01-01 是週五，那一週從 2026-12-28（週一）到 2027-01-03（週日）。
        XCTAssertEqual(Reconcile.weekStart(of: "2026-12-28", days: days), "2026-12-28")
        XCTAssertEqual(Reconcile.weekStart(of: "2026-12-31", days: days), "2026-12-28")
        XCTAssertEqual(Reconcile.weekStart(of: "2027-01-01", days: days), "2026-12-28")
        XCTAssertEqual(Reconcile.weekStart(of: "2027-01-03", days: days), "2026-12-28")
        XCTAssertEqual(Reconcile.weekStart(of: "2027-01-04", days: days), "2027-01-04")

        let list = [done("2026-12-29")]
        XCTAssertTrue(Reconcile.doneThisWeek(list, ledger: main, today: "2027-01-03", days: days))
        XCTAssertFalse(Reconcile.doneThisWeek(list, ledger: main, today: "2027-01-04", days: days))
        XCTAssertFalse(Reconcile.doneThisWeek(list, ledger: main, today: "2026-12-27", days: days))
    }

    func testDoneThisWeek() {
        let list = [done("2026-12-14")]
        XCTAssertTrue(Reconcile.doneThisWeek(list, ledger: main, today: "2026-12-14", days: days))
        XCTAssertTrue(Reconcile.doneThisWeek(list, ledger: main, today: "2026-12-20", days: days))
        XCTAssertFalse(Reconcile.doneThisWeek(list, ledger: main, today: "2026-12-21", days: days), "下週一就是新的一週")
        XCTAssertFalse(Reconcile.doneThisWeek(list, ledger: main, today: "2026-12-13", days: days), "上週日是上一週")
        XCTAssertFalse(Reconcile.doneThisWeek(list, ledger: trip, today: "2026-12-16", days: days), "別本帳的不算")
        XCTAssertFalse(Reconcile.doneThisWeek([], ledger: main, today: "2026-12-16", days: days))
        // 週日對的，同一週的週一到週日都算對過。
        let sunday = [done("2026-12-20")]
        XCTAssertTrue(Reconcile.doneThisWeek(sunday, ledger: main, today: "2026-12-14", days: days))
        XCTAssertFalse(Reconcile.doneThisWeek(sunday, ledger: main, today: "2026-12-21", days: days))
    }

    // MARK: - 一個月對了幾次

    func testCountInMonth() {
        let list = [
            done("2026-11-02"), done("2026-11-30"), done("2026-12-01"), done("2026-11-15", ledger: trip),
        ]
        XCTAssertEqual(Reconcile.count(inMonthOf: "2026-11", list, ledger: main), 2)
        XCTAssertEqual(Reconcile.count(inMonthOf: "2026-11-20", list, ledger: main), 2)
        XCTAssertEqual(Reconcile.count(inMonthOf: "2026-12-05", list, ledger: main), 1)
        XCTAssertEqual(Reconcile.count(inMonthOf: "2026-11", list, ledger: trip), 1)
        XCTAssertEqual(Reconcile.count(inMonthOf: "2026-10", list, ledger: main), 0)
    }

    // MARK: - 存檔

    func testCodable() throws {
        let fix = UUID()
        let item = done("2026-12-08", balance: 49660, bookNet: 41160, difference: -340, ledger: trip, adjustment: fix)
        let back = try JSONDecoder().decode(Reconciliation.self, from: JSONEncoder().encode(item))
        XCTAssertEqual(back, item)
        XCTAssertEqual(back.schemaVersion, Reconciliation.currentSchema)
        XCTAssertNil(back.accountId)
        XCTAssertEqual(back.ledgerKey, trip)

        // 沒有帳本、沒補差額的那幾欄是 nil，存出去沒有那幾個鍵，也要讀得回來。
        let plain = done("2026-12-01", balance: 50000, bookNet: 41500)
        var json = try XCTUnwrap(
            JSONSerialization.jsonObject(with: JSONEncoder().encode(plain)) as? [String: Any]
        )
        json["ledgerId"] = nil
        json["accountId"] = nil
        json["adjustmentId"] = nil
        let old = try JSONDecoder().decode(Reconciliation.self, from: JSONSerialization.data(withJSONObject: json))
        XCTAssertEqual(old, plain)
        XCTAssertEqual(old.ledgerKey, Ledger.mainID)
        XCTAssertNil(old.adjustmentId)
    }
}
