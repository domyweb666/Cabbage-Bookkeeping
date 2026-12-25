import XCTest
@testable import FinanceCore

/// 分帳結算：誰付多少、該分多少、誰給誰。
final class SplitSettleTests: XCTestCase {
    private let ledger = UUID()

    private func at(_ seconds: Double) -> Date { Date(timeIntervalSince1970: 1_800_000_000 + seconds) }

    private func spend(_ payer: String, _ amount: Int, _ day: String = "2026-12-10", at seconds: Double = 0)
        -> SplitExpense {
        SplitExpense(payer: payer, amount: amount, day: day, recordedAt: at(seconds))
    }

    private func move(_ from: String, _ to: String, _ amount: Int) -> SplitTransfer {
        SplitTransfer(from: from, to: to, amount: amount)
    }

    /// 照清單把錢轉完，每個人應該都變成 0。
    private func leftover(_ balances: [String: Int], after transfers: [SplitTransfer]) -> [String: Int] {
        var left = balances
        for transfer in transfers {
            left[transfer.from, default: 0] += transfer.amount
            left[transfer.to, default: 0] -= transfer.amount
        }
        return left.filter { $0.value != 0 }
    }

    // MARK: - 平分

    func testTwoPeopleOnePaid() {
        let result = SplitSettle.result(members: ["a", "b"], expenses: [spend("a", 100)])
        XCTAssertEqual(result.total, 100)
        XCTAssertEqual(result.count, 1)
        XCTAssertEqual(result.people.map(\.id), ["a", "b"])
        XCTAssertEqual(result.people.map(\.paid), [100, 0])
        XCTAssertEqual(result.people.map(\.share), [50, 50])
        XCTAssertEqual(result.people.map(\.net), [50, -50])
        XCTAssertEqual(result.transfers, [move("b", "a", 50)])
        XCTAssertFalse(result.isEven)
    }

    func testEveryonePaidTheSameNeedsNoTransfer() {
        let result = SplitSettle.result(
            members: ["a", "b", "c"], expenses: [spend("a", 120), spend("b", 120), spend("c", 60), spend("c", 60)]
        )
        XCTAssertEqual(result.people.map(\.net), [0, 0, 0])
        XCTAssertEqual(result.transfers, [])
        XCTAssertTrue(result.isEven)
        XCTAssertFalse(result.isEmpty)
    }

    func testNoExpenses() {
        let result = SplitSettle.result(members: ["a", "b"], expenses: [])
        XCTAssertTrue(result.isEmpty)
        XCTAssertTrue(result.isEven)
        XCTAssertEqual(result.total, 0)
        XCTAssertNil(result.lastDay)
        XCTAssertEqual(result.people.map(\.id), ["a", "b"])
        XCTAssertEqual(result.people.map(\.share), [0, 0])
    }

    func testOnlyOneMember() {
        let result = SplitSettle.result(members: ["a"], expenses: [spend("a", 300), spend("a", 45)])
        XCTAssertEqual(result.people, [SplitShare(id: "a", paid: 345, share: 345, isFormer: false)])
        XCTAssertEqual(result.transfers, [])
    }

    func testZeroAndNegativeAmountsAreIgnored() {
        let result = SplitSettle.result(
            members: ["a", "b"], expenses: [spend("a", 0), spend("b", -50), spend("a", 80)]
        )
        XCTAssertEqual(result.total, 80)
        XCTAssertEqual(result.count, 1)
        XCTAssertEqual(result.transfers, [move("b", "a", 40)])
    }

    // MARK: - 零頭

    func testRemainderGoesToFirstMembersInIdOrder() {
        let one = SplitSettle.result(members: ["a", "b", "c"], expenses: [spend("a", 100)])
        XCTAssertEqual(one.people.map(\.share), [34, 33, 33])
        XCTAssertEqual(one.people.map(\.net), [66, -33, -33])
        XCTAssertEqual(one.transfers, [move("b", "a", 33), move("c", "a", 33)])

        let two = SplitSettle.result(members: ["a", "b", "c"], expenses: [spend("c", 101)])
        XCTAssertEqual(two.people.map(\.share), [34, 34, 33])
        XCTAssertEqual(two.people.map(\.net), [-34, -34, 68])
        XCTAssertEqual(two.transfers, [move("a", "c", 34), move("b", "c", 34)])
    }

    func testRemainderDoesNotDependOnMemberOrder() {
        let expenses = [spend("b", 100), spend("c", 1)]
        let sorted = SplitSettle.result(members: ["a", "b", "c"], expenses: expenses)
        let shuffled = SplitSettle.result(members: ["c", "a", "b", "a", ""], expenses: expenses.reversed())
        XCTAssertEqual(sorted, shuffled)
        XCTAssertEqual(sorted.people.map(\.share), [34, 34, 33])
    }

    func testRemainderIsSplitOnTheTotalNotPerExpense() {
        // 三筆各 10 元、三個人分：照總額分是 10、10、10，不會每筆都多算第一個人 1 元。
        let result = SplitSettle.result(
            members: ["a", "b", "c"], expenses: [spend("a", 10), spend("a", 10), spend("a", 10)]
        )
        XCTAssertEqual(result.people.map(\.share), [10, 10, 10])
    }

    func testEvenSharesAlwaysAddUp() {
        for count in 1...7 {
            for total in 0...60 {
                let parts = SplitSettle.evenShares(of: total, count: count)
                XCTAssertEqual(parts.count, count)
                XCTAssertEqual(parts.reduce(0, +), total)
                XCTAssertLessThanOrEqual((parts.max() ?? 0) - (parts.min() ?? 0), 1)
                XCTAssertEqual(parts, parts.sorted(by: >))
            }
        }
        XCTAssertEqual(SplitSettle.evenShares(of: 10, count: 0), [])
    }

    func testSharesAndNetsAlwaysBalance() {
        var seed: UInt64 = 20_261_225
        func next(_ limit: Int) -> Int {
            seed = seed &* 6_364_136_223_846_793_005 &+ 1_442_695_040_888_963_407
            return Int((seed >> 33) % UInt64(limit))
        }
        let names = ["a", "b", "c", "d", "e", "f"]
        for _ in 0..<200 {
            let members = Array(names.prefix(1 + next(6)))
            let expenses = (0..<next(12)).map { _ in spend(names[next(6)], 1 + next(999)) }
            let result = SplitSettle.result(members: members, expenses: expenses)
            XCTAssertEqual(result.people.reduce(0) { $0 + $1.paid }, result.total)
            XCTAssertEqual(result.people.reduce(0) { $0 + $1.share }, result.total)
            XCTAssertEqual(result.people.reduce(0) { $0 + $1.net }, 0)
            var balances: [String: Int] = [:]
            for person in result.people { balances[person.id] = person.net }
            XCTAssertEqual(leftover(balances, after: result.transfers), [:])
            let owing = balances.values.filter { $0 != 0 }.count
            XCTAssertLessThanOrEqual(result.transfers.count, max(owing - 1, 0))
            XCTAssertTrue(result.transfers.allSatisfy { $0.amount > 0 && $0.from != $0.to })
        }
    }

    // MARK: - 誰給誰

    func testFewestTransfersBeatsBiggestFirst() {
        // 欠最多的先給多付最多的要 4 筆；分成兩組（a 和 e、b c 和 d）只要 3 筆。
        let balances = ["a": 3, "b": 2, "c": 2, "d": -4, "e": -3]
        let transfers = SplitSettle.transfers(balances: balances)
        XCTAssertEqual(transfers, [move("d", "b", 2), move("d", "c", 2), move("e", "a", 3)])
        XCTAssertEqual(leftover(balances, after: transfers), [:])
    }

    func testTransfersPairUpExactMatches() {
        let balances = ["a": 10, "b": -10, "c": 20, "d": -20, "e": 0]
        XCTAssertEqual(SplitSettle.transfers(balances: balances), [move("b", "a", 10), move("d", "c", 20)])
    }

    func testTransfersRejectUnbalancedInput() {
        XCTAssertEqual(SplitSettle.transfers(balances: ["a": 10, "b": -9]), [])
        XCTAssertEqual(SplitSettle.transfers(balances: [:]), [])
        XCTAssertEqual(SplitSettle.transfers(balances: ["a": 0, "b": 0]), [])
    }

    func testBigGroupStillBalances() {
        // 超過保證最少筆數的人數，改用簡單的配法，錢還是要對得上。
        var balances: [String: Int] = [:]
        for index in 0..<14 { balances[String(format: "m%02d", index)] = index % 2 == 0 ? 7 + index : -(8 + index) }
        let sum = balances.values.reduce(0, +)
        balances["z"] = -sum
        let transfers = SplitSettle.transfers(balances: balances)
        XCTAssertEqual(leftover(balances, after: transfers), [:])
        XCTAssertLessThanOrEqual(transfers.count, balances.count - 1)
    }

    // MARK: - 已經離開的人

    func testFormerMemberIsPaidBackButDoesNotShare() {
        let result = SplitSettle.result(members: ["a", "b"], expenses: [spend("c", 90)])
        XCTAssertEqual(result.people, [
            SplitShare(id: "a", paid: 0, share: 45, isFormer: false),
            SplitShare(id: "b", paid: 0, share: 45, isFormer: false),
            SplitShare(id: "c", paid: 90, share: 0, isFormer: true),
        ])
        XCTAssertEqual(result.transfers, [move("a", "c", 45), move("b", "c", 45)])
    }

    func testFormerMemberAlongsideCurrentPayer() {
        let result = SplitSettle.result(members: ["a", "b"], expenses: [spend("a", 100), spend("c", 100)])
        XCTAssertEqual(result.people.map(\.net), [0, -100, 100])
        XCTAssertEqual(result.transfers, [move("b", "c", 100)])
        XCTAssertEqual(result.person("c")?.isFormer, true)
        XCTAssertNil(result.person("x"))
    }

    func testNoMembersMeansEveryonePaysTheirOwn() {
        let result = SplitSettle.result(members: [], expenses: [spend("a", 70), spend("b", 30)])
        XCTAssertEqual(result.people.map(\.net), [0, 0])
        XCTAssertEqual(result.transfers, [])
        XCTAssertEqual(result.total, 100)
    }

    // MARK: - 期間

    func testMonthPeriod() {
        let expenses = [spend("a", 100, "2026-11-30"), spend("a", 60, "2026-12-01"), spend("b", 20, "2026-12-31"),
                        spend("b", 999, "2027-01-01")]
        let result = SplitSettle.result(members: ["a", "b"], expenses: expenses, period: .month("2026-12-15"))
        XCTAssertEqual(result.total, 80)
        XCTAssertEqual(result.lastDay, "2026-12-31")
        XCTAssertEqual(result.transfers, [move("b", "a", 20)])
        let short = SplitSettle.result(members: ["a", "b"], expenses: expenses, period: .month("2026-12"))
        XCTAssertEqual(short, result)
        XCTAssertTrue(SplitSettle.result(members: ["a", "b"], expenses: expenses, period: .month("")).isEmpty)
    }

    func testRangePeriodIncludesBothEnds() {
        let expenses = [spend("a", 1, "2026-12-04"), spend("a", 10, "2026-12-05"), spend("a", 100, "2026-12-10"),
                        spend("a", 1_000, "2026-12-11")]
        func total(_ from: String?, _ through: String?) -> Int {
            SplitSettle.result(members: ["a", "b"], expenses: expenses, period: .range(from: from, through: through))
                .total
        }
        XCTAssertEqual(total("2026-12-05", "2026-12-10"), 110)
        XCTAssertEqual(total(nil, "2026-12-05"), 11)
        XCTAssertEqual(total("2026-12-10", nil), 1_100)
        XCTAssertEqual(total(nil, nil), 1_111)
        XCTAssertEqual(total("2026-12-11", "2026-12-04"), 0)
    }

    // MARK: - 結清

    private func settled(through day: String, at seconds: Double, total: Int = 0) -> SplitSettlement {
        SplitSettlement(
            ledgerId: ledger, throughDay: day, settledAt: at(seconds), settledBy: "a", members: ["a", "b"],
            transfers: [], total: total
        )
    }

    func testSettledExpensesAreNotCountedAgain() {
        let expenses = [spend("a", 100, "2026-12-01", at: 10), spend("b", 40, "2026-12-10", at: 20),
                        spend("b", 60, "2026-12-12", at: 200)]
        let record = settled(through: "2026-12-10", at: 100)
        let result = SplitSettle.result(members: ["a", "b"], expenses: expenses, settlements: [record])
        XCTAssertEqual(result.total, 60)
        XCTAssertEqual(result.count, 1)
        XCTAssertEqual(result.settledCount, 2)
        XCTAssertEqual(result.transfers, [move("a", "b", 30)])
        XCTAssertEqual(SplitSettle.lastSettledDay([record]), "2026-12-10")
    }

    func testRecordedAfterSettlingStillCountsEvenWithAnOldDate() {
        // 結清之後才補記 12/05 的帳，和結清當天晚一點記的，都還要算。
        let expenses = [spend("a", 100, "2026-12-01", at: 10), spend("a", 50, "2026-12-05", at: 500),
                        spend("b", 20, "2026-12-10", at: 600)]
        let result = SplitSettle.result(
            members: ["a", "b"], expenses: expenses, settlements: [settled(through: "2026-12-10", at: 100)]
        )
        XCTAssertEqual(result.total, 70)
        XCTAssertEqual(result.settledCount, 1)
        XCTAssertEqual(result.transfers, [move("b", "a", 15)])
    }

    func testCancelledSettlementCountsEverythingAgain() {
        let expenses = [spend("a", 100, "2026-12-01", at: 10)]
        let record = settled(through: "2026-12-10", at: 100)
        XCTAssertTrue(SplitSettle.result(members: ["a", "b"], expenses: expenses, settlements: [record]).isEmpty)
        let undone = record.cancelled(at: at(300))
        XCTAssertFalse(undone.isActive)
        let result = SplitSettle.result(members: ["a", "b"], expenses: expenses, settlements: [undone])
        XCTAssertEqual(result.total, 100)
        XCTAssertEqual(result.settledCount, 0)
        XCTAssertNil(SplitSettle.lastSettledDay([undone]))
    }

    func testSettleBuildsARecordAndClearsTheBoard() throws {
        let expenses = [spend("a", 100, "2026-12-01", at: 10), spend("b", 30, "2026-12-09", at: 20),
                        spend("b", 500, "2026-12-20", at: 30)]
        let record = try XCTUnwrap(SplitSettle.settle(
            ledger: ledger, through: "2026-12-10", at: at(100), by: "b", members: ["b", "a"], expenses: expenses
        ))
        XCTAssertEqual(record.ledgerId, ledger)
        XCTAssertEqual(record.throughDay, "2026-12-10")
        XCTAssertEqual(record.settledBy, "b")
        XCTAssertEqual(record.members, ["a", "b"])
        XCTAssertEqual(record.total, 130)
        XCTAssertEqual(record.transfers, [move("b", "a", 35)])
        XCTAssertEqual(record.schemaVersion, SplitSettlement.currentSchema)

        let after = SplitSettle.result(members: ["a", "b"], expenses: expenses, settlements: [record])
        XCTAssertEqual(after.total, 500)
        XCTAssertEqual(after.transfers, [move("a", "b", 250)])
        // 同一天以前沒有新的，就不用再存一份。
        XCTAssertNil(SplitSettle.settle(
            ledger: ledger, through: "2026-12-10", at: at(200), by: "a", members: ["a", "b"], expenses: expenses,
            settlements: [record]
        ))
    }

    func testSettleWithNothingToSettleReturnsNil() {
        XCTAssertNil(SplitSettle.settle(
            ledger: ledger, through: "2026-12-10", at: at(100), by: "a", members: ["a", "b"], expenses: []
        ))
        XCTAssertNil(SplitSettle.settle(
            ledger: ledger, through: "2026-12-10", at: at(100), by: "a", members: ["a", "b"],
            expenses: [spend("a", 100, "2026-12-11", at: 10)]
        ))
    }

    func testDriftShowsLateOrChangedExpenses() throws {
        let known = [spend("a", 100, "2026-12-01", at: 10)]
        let record = try XCTUnwrap(SplitSettle.settle(
            ledger: ledger, through: "2026-12-10", at: at(100), by: "a", members: ["a", "b"], expenses: known
        ))
        XCTAssertEqual(SplitSettle.drift(of: record, expenses: known, settlements: [record]), 0)
        // 另一個人離線時記的，結清之後才送到。
        let late = known + [spend("b", 40, "2026-12-03", at: 50)]
        XCTAssertEqual(SplitSettle.drift(of: record, expenses: late, settlements: [record]), 40)
        // 那筆後來被刪了。
        XCTAssertEqual(SplitSettle.drift(of: record, expenses: [], settlements: [record]), -100)
        XCTAssertEqual(SplitSettle.drift(of: record.cancelled(at: at(900)), expenses: late, settlements: []), 0)
    }

    func testDriftCountsEachExpenseUnderTheEarliestSettlement() {
        let expenses = [spend("a", 100, "2026-12-01", at: 10), spend("b", 60, "2026-12-15", at: 150)]
        let first = settled(through: "2026-12-10", at: 100, total: 100)
        let second = settled(through: "2026-12-20", at: 200, total: 60)
        XCTAssertEqual(SplitSettle.drift(of: first, expenses: expenses, settlements: [second, first]), 0)
        XCTAssertEqual(SplitSettle.drift(of: second, expenses: expenses, settlements: [second, first]), 0)
    }

    func testSettlementSurvivesEncoding() throws {
        let record = SplitSettlement(
            ledgerId: ledger, throughDay: "2026-12-25", settledAt: at(100), settledBy: "a", members: ["a", "b"],
            transfers: [move("b", "a", 35)], total: 130
        )
        let data = try JSONEncoder().encode(record)
        XCTAssertEqual(try JSONDecoder().decode(SplitSettlement.self, from: data), record)
        let undone = record.cancelled(at: at(200))
        let again = try JSONDecoder().decode(SplitSettlement.self, from: JSONEncoder().encode(undone))
        XCTAssertEqual(again, undone)
        XCTAssertEqual(again.id, record.id)
    }

    // MARK: - 從 app 的資料接進來

    private func txn(
        _ amount: Int, _ day: String = "2026-12-10", type: TxType = .expense, fixed: Bool = false,
        ledgerId: UUID? = nil
    ) -> Txn {
        Txn(
            fields: TxnFields(type: type, amount: amount, occurredOn: day, categoryId: UUID()),
            createdAt: at(Double(amount)), timeZone: "Asia/Taipei",
            fixed: fixed ? FixedOrigin(itemId: UUID(), period: String(day.prefix(7)), isYearly: false) : nil,
            ledgerId: ledgerId ?? ledger
        )
    }

    private var people: [SharedMember] {
        [
            SharedMember(id: "__defaultOwner__", name: "多米", isMe: true, isOwner: true, hasJoined: true),
            SharedMember(id: "_friend", name: "小美", isMe: false, isOwner: false, hasJoined: true),
            SharedMember(id: "_wait", name: "", isMe: false, isOwner: false, hasJoined: false),
        ]
    }

    func testSourceKeepsOnlyThisLedgersLiveExpenses() {
        let mine = txn(100)
        let hers = txn(60)
        let income = txn(5_000, type: .income)
        var deleted = txn(70)
        deleted.deletedAt = at(900)
        let elsewhere = txn(80, ledgerId: UUID())
        let rent = txn(12_000, fixed: true)
        let source = SplitSettle.source(
            ledger: ledger, txns: [mine, hers, income, deleted, elsewhere, rent], members: people,
            authors: [hers.id: "_friend"], myId: "_me"
        )
        XCTAssertEqual(source.me, "_me")
        XCTAssertEqual(source.members, ["_friend", "_me"])
        XCTAssertEqual(source.fixedSkipped, 1)
        XCTAssertEqual(source.expenses, [
            SplitExpense(payer: "_me", amount: 100, day: "2026-12-10", recordedAt: at(100)),
            SplitExpense(payer: "_friend", amount: 60, day: "2026-12-10", recordedAt: at(60)),
        ])
        let result = SplitSettle.result(source)
        XCTAssertEqual(result.total, 160)
        XCTAssertEqual(result.transfers, [move("_friend", "_me", 20)])
    }

    func testSourceCanIncludeFixedAndFallsBackToTheMemberListForMe() {
        let rent = txn(12_000, fixed: true)
        let source = SplitSettle.source(
            ledger: ledger, txns: [rent], members: people, authors: [:], includeFixed: true
        )
        XCTAssertEqual(source.me, "__defaultOwner__")
        XCTAssertEqual(source.members, ["__defaultOwner__", "_friend"])
        XCTAssertEqual(source.fixedSkipped, 0)
        XCTAssertEqual(source.expenses.map(\.payer), ["__defaultOwner__"])

        let alone = SplitSettle.source(ledger: ledger, txns: [rent], members: [], authors: [:], includeFixed: true)
        XCTAssertEqual(alone.me, SplitSettle.unknownMe)
        XCTAssertEqual(alone.members, [])
        XCTAssertTrue(SplitSettle.result(alone).isEven)
    }

    func testSourceFromSharedStateTreatsLeftMembersAsFormer() {
        var state = SharedLedgerState(ledgerId: ledger, isOwner: true, zoneOwner: "__defaultOwner__", isReady: true)
        state.members = Array(people.prefix(1))
        let hers = txn(90)
        _ = state.receive(SharedEntry(item: .txn(hers), editedAt: at(1), author: "_friend", tag: nil))
        let source = SplitSettle.source(state: state, txns: [hers], myId: "_me")
        XCTAssertEqual(source.members, ["_me"])
        let result = SplitSettle.result(source)
        XCTAssertEqual(result.people.map(\.id), ["_me", "_friend"])
        XCTAssertEqual(result.person("_friend")?.isFormer, true)
        XCTAssertEqual(result.transfers, [move("_me", "_friend", 90)])
    }
}
