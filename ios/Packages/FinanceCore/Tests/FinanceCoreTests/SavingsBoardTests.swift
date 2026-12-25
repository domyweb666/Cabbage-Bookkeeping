import XCTest
@testable import FinanceCore

private let days = Days.taipei
private let epoch = Date(timeIntervalSince1970: 0)
private let trip = UUID()

private func tx(_ amount: Int, _ day: String, _ category: String = "飲食", ledger: UUID? = nil) -> Txn {
    let c = Categories.named(category)
    return Txn(
        fields: TxnFields(type: c.kind, amount: amount, occurredOn: day, categoryId: c.id),
        createdAt: epoch, timeZone: "Asia/Taipei", ledgerId: ledger
    )
}

/// order 越小越早開始，排越前面。
private func goal(
    _ target: Int, order: Int = 0, from: String = "2026-11-10", to: String = "2027-01-31", ledger: UUID? = nil
) -> SavingsGoal {
    SavingsGoal(
        ledgerId: ledger, name: "", target: target, startsOn: from, endsOn: to,
        createdAt: Date(timeIntervalSince1970: Double(order))
    )
}

/// 同時存好幾個：誰排前面、錢怎麼分、能不能再加、大概幾月會到。
final class SavingsBoardTests: XCTestCase {
    private func saved(_ goals: [SavingsGoal], _ rows: [Txn], ledger: UUID = Ledger.mainID) -> [Int] {
        SavingsBoard.progresses(goals: goals, ledger: ledger, transactions: rows).map(\.progress.saved)
    }

    // MARK: - 舊存檔

    /// 舊存檔只有一個目標：格式沒變，讀進來就是第一個，數字跟以前的算法一模一樣（多出來的也不封頂）。
    func testOldSingleGoalIsTheFirstOneUnchanged() throws {
        let json = """
        {"id":"0A0A0A0A-0000-0000-0000-000000000001","name":"日本","target":30000,"startsOn":"2026-11-10",
         "endsOn":"2027-01-31","createdAt":0,"schemaVersion":1}
        """
        let old = try JSONDecoder().decode(SavingsGoal.self, from: Data(json.utf8))
        XCTAssertNil(old.ledgerId, "舊資料沒有帳本那一欄，算我的帳本")
        let rows = [
            tx(50000, "2026-11-05", "薪水"), tx(40000, "2026-11-10", "薪水"), tx(12000, "2026-11-12", "居住"),
            tx(999, "2026-11-20", ledger: trip),
        ]
        let list = SavingsBoard.progresses(goals: [old], ledger: Ledger.mainID, transactions: rows)
        XCTAssertEqual(list.map(\.goal), [old])
        XCTAssertEqual(list.first?.progress, Savings.progress(of: old, transactions: rows))
        XCTAssertEqual(SavingsBoard.ordered(in: [old], ledger: Ledger.mainID).first, Savings.active(in: [old], ledger: Ledger.mainID))

        let over = SavingsBoard.progresses(
            goals: [goal(1000)], ledger: Ledger.mainID, transactions: [tx(5000, "2026-11-11", "薪水")]
        )
        XCTAssertEqual(over.first?.progress.saved, 5000, "只有一個的時候，存超過照舊寫實際的")
        XCTAssertEqual(try JSONDecoder().decode(SavingsGoal.self, from: JSONEncoder().encode(old)), old)
    }

    // MARK: - 排序、能不能再加

    func testOrderedByStartAndOnlyThisLedger() {
        let first = goal(100, order: 1)
        let second = goal(200, order: 2)
        var stopped = goal(300, order: 0)
        stopped.deletedAt = epoch
        let other = goal(400, order: 0, ledger: trip)
        XCTAssertEqual(SavingsBoard.ordered(in: [second, other, stopped, first], ledger: Ledger.mainID), [first, second])
        XCTAssertEqual(SavingsBoard.ordered(in: [second, other, stopped, first], ledger: trip), [other])
    }

    func testFreeHasOneGoalAndFullHasFive() {
        XCTAssertTrue(SavingsBoard.canAdd(active: 0, unlocked: false), "免費的第一個")
        XCTAssertFalse(SavingsBoard.canAdd(active: 1, unlocked: false), "免費只能有一個")
        XCTAssertTrue(SavingsBoard.needsPurchaseToAdd(active: 1, unlocked: false))
        XCTAssertFalse(SavingsBoard.needsPurchaseToAdd(active: 0, unlocked: false))
        XCTAssertTrue(SavingsBoard.canAdd(active: 4, unlocked: true))
        XCTAssertFalse(SavingsBoard.canAdd(active: 5, unlocked: true), "最多五個")
        XCTAssertFalse(SavingsBoard.needsPurchaseToAdd(active: 5, unlocked: false), "滿了就不用再推完整版")
        // 退款之後：已經開的三個都還在算，只是不能再加。
        XCTAssertFalse(SavingsBoard.canAdd(active: 3, unlocked: false))
        XCTAssertEqual(
            saved([goal(1000, order: 0), goal(1000, order: 1), goal(1000, order: 2)], [tx(2500, "2026-11-11", "薪水")]),
            [1000, 1000, 500]
        )
    }

    // MARK: - 錢先算給前面的

    func testMoneyFillsTheFirstThenTheNext() {
        let goals = [goal(30000, order: 0), goal(10000, order: 1), goal(5000, order: 2)]
        XCTAssertEqual(saved(goals, [tx(20000, "2026-11-11", "薪水")]), [20000, 0, 0])
        XCTAssertEqual(saved(goals, [tx(35000, "2026-11-11", "薪水")]), [30000, 5000, 0], "第一個滿了才輪到第二個")
        XCTAssertEqual(saved(goals, [tx(50000, "2026-11-11", "薪水")]), [30000, 10000, 10000], "最後一個照舊不封頂")
        // 花掉的先從後面的扣。
        XCTAssertEqual(
            saved(goals, [tx(50000, "2026-11-11", "薪水"), tx(12000, "2026-11-12", "居住")]), [30000, 8000, 0]
        )
        XCTAssertEqual(saved(goals, [tx(3000, "2026-11-12", "居住")]), [0, 0, 0], "花得比賺得多是 0")
    }

    /// 後來才加的那一個從自己開始那天起算；那天以前第一個已經存到的不會被分走。
    func testLaterGoalCountsFromItsOwnStart() {
        let goals = [goal(30000, order: 0), goal(10000, order: 1, from: "2026-12-01")]
        let before = [tx(20000, "2026-11-11", "薪水")]
        XCTAssertEqual(saved(goals, before), [20000, 0])
        // 12 月多了 8,000：第一個還差 10,000，全部先給它。
        XCTAssertEqual(saved(goals, before + [tx(8000, "2026-12-05", "薪水")]), [28000, 0])
        // 12 月多了 15,000：第一個補滿 10,000，剩 5,000 給第二個。
        XCTAssertEqual(saved(goals, before + [tx(15000, "2026-12-05", "薪水")]), [30000, 5000])
        // 第一個在第二個開始以前就滿了：12 月存的全是第二個的。
        XCTAssertEqual(
            saved(goals, [tx(40000, "2026-11-11", "薪水"), tx(4000, "2026-12-05", "薪水")]), [30000, 4000]
        )
    }

    /// 前面那一個不存了，它占的就還給後面的。目標那天過了的不再拿新的錢。
    func testStoppedOrExpiredGoalsStopTaking() {
        var first = goal(30000, order: 0)
        let second = goal(10000, order: 1)
        let rows = [tx(20000, "2026-11-11", "薪水")]
        XCTAssertEqual(saved([first, second], rows), [20000, 0])
        first.deletedAt = epoch
        XCTAssertEqual(saved([first, second], rows), [10000 + 10000], "只剩一個，照舊不封頂")

        let short = goal(30000, order: 0, to: "2026-11-30")
        let later = goal(10000, order: 1)
        XCTAssertEqual(
            saved([short, later], [tx(20000, "2026-11-11", "薪水"), tx(6000, "2026-12-05", "薪水")]), [20000, 6000],
            "第一個 11/30 就到期了，12 月存的給第二個"
        )
    }

    func testEachLedgerOnItsOwn() {
        let mine = goal(1000, order: 0)
        let theirs = goal(1000, order: 1, ledger: trip)
        let rows = [tx(5000, "2026-11-11", "薪水"), tx(300, "2026-11-11", "薪水", ledger: trip)]
        XCTAssertEqual(saved([mine, theirs], rows), [5000])
        XCTAssertEqual(saved([mine, theirs], rows, ledger: trip), [300])
        XCTAssertEqual(SavingsBoard.reached(goals: [mine, theirs], transactions: rows), [mine.id])
        var stopped = mine
        stopped.deletedAt = epoch
        XCTAssertEqual(SavingsBoard.reached(goals: [stopped, theirs], transactions: rows), [], "不存了的不算存到")
    }

    func testNoIncomeYetIsToldPerGoal() {
        let goals = [goal(30000, order: 0), goal(10000, order: 1, from: "2026-12-01")]
        let list = SavingsBoard.progresses(
            goals: goals, ledger: Ledger.mainID, transactions: [tx(20000, "2026-11-11", "薪水")]
        )
        XCTAssertEqual(list.map(\.progress.hasIncome), [true, false], "第二個開始以後還沒記過收入")
    }

    // MARK: - 大概幾月會到

    func testArrivalFollowsRecentPace() {
        // 60 天存了 30,000，一天 500。
        let rows = [tx(40000, "2026-11-01", "薪水"), tx(10000, "2026-11-20", "居住")]
        let today = "2026-12-30"
        XCTAssertEqual(SavingsBoard.pace(transactions: rows, ledger: Ledger.mainID, today: today, days: days), 500)
        let goals = [
            goal(40000, order: 0, from: "2026-11-01", to: "2027-06-30"),
            goal(30000, order: 1, from: "2026-11-01", to: "2027-06-30"),
        ]
        let board = SavingsBoard.rows(goals: goals, ledger: Ledger.mainID, transactions: rows, today: today, days: days)
        XCTAssertEqual(board.map(\.progress.saved), [30000, 0])
        // 第一個還差 10,000 要 20 天；第二個要等第一個滿，再存 30,000，共 80 天。
        XCTAssertEqual(board.map(\.arrival), ["2027-01", "2027-03"])
        XCTAssertEqual(SavingsBoardText.arrival("2027-01", today: today), "照最近的速度，大概明年 1 月會存到。")
        XCTAssertEqual(SavingsBoardText.arrival("2027-03", today: "2027-01-02"), "照最近的速度，大概 3 月會存到。")
        XCTAssertEqual(SavingsBoardText.arrival("2026-12", today: today), "照最近的速度，這個月就會存到。")
        XCTAssertEqual(SavingsBoardText.arrival("2029-05", today: today), "照最近的速度，大概 2029 年 5 月會存到。")
    }

    func testNoArrivalWithoutEnoughRecords() {
        let goals = [goal(30000, from: "2026-11-01")]
        func arrival(_ rows: [Txn], today: String) -> String? {
            SavingsBoard.rows(goals: goals, ledger: Ledger.mainID, transactions: rows, today: today, days: days)
                .first?.arrival
        }
        XCTAssertNil(arrival([tx(20000, "2026-11-10", "薪水")], today: "2026-11-26"), "記不到 28 天不估")
        XCTAssertNil(arrival([tx(100, "2026-11-01", "薪水"), tx(900, "2026-11-02")], today: "2026-12-30"), "沒存下來不估")
        XCTAssertNil(arrival([tx(40000, "2026-11-01", "薪水")], today: "2026-12-30"), "存到了不用估")
        XCTAssertNil(arrival([tx(20000, "2026-11-01", "薪水")], today: "2027-02-01"), "過了那天不估")
        XCTAssertNil(arrival([tx(1, "2026-11-01", "薪水")], today: "2026-12-30"), "要等十年以上不寫")
        XCTAssertNil(arrival([], today: "2026-12-30"))
    }
}

/// 存到了送魚：一個目標只送一次。
final class MuseumSavingsTests: XCTestCase {
    private func state() -> MuseumState { MuseumState(openedOn: "2026-12-23") }

    func testReachedGoalGetsOneFishInStore() {
        var museum = state()
        let first = UUID()
        XCTAssertFalse(MuseumRules.owesSavingsFish(museum, reached: []))
        XCTAssertTrue(MuseumRules.owesSavingsFish(museum, reached: [first]))
        XCTAssertEqual(MuseumRules.giveSavingsFish(&museum, reached: [first]), ["S03"])
        XCTAssertEqual(museum.store, ["S03"], "送進收起來的魚，放進缸不用門票")
        XCTAssertEqual(museum.gifted, [first.uuidString])
        XCTAssertEqual(museum.tickets, state().tickets, "門票不動")
        XCTAssertNotNil(MuseumFish.named("S03"))

        XCTAssertFalse(MuseumRules.owesSavingsFish(museum, reached: [first]))
        XCTAssertEqual(MuseumRules.giveSavingsFish(&museum, reached: [first]), [], "同一個目標不送第二次")
        XCTAssertEqual(museum.store, ["S03"])
    }

    /// 大的、中的各只送一次，之後都是小的：訂很小的金額一直存到也洗不到大魚。
    func testOnlyTheFirstTwoAreBigOnes() {
        var museum = state()
        let goals = (0 ..< 5).map { _ in UUID() }
        XCTAssertEqual(MuseumRules.giveSavingsFish(&museum, reached: goals), ["S03", "S02", "S01", "S01", "S01"])
        XCTAssertEqual(MuseumRules.savingsFish(after: 0), "S03")
        XCTAssertEqual(MuseumRules.savingsFish(after: 99), "S01")
        for id in MuseumRules.savingsFish { XCTAssertNotNil(MuseumFish.named(id), "\(id) 要是目錄裡的魚") }
    }

    /// 存到拿了魚，把金額改高掉回沒存到，再改低回來又存到：不會再送。
    func testLoweringTheTargetDoesNotGiveAnotherFish() {
        var museum = state()
        let rows = [tx(5000, "2026-11-11", "薪水")]
        var saving = goal(5000)
        func give() -> [String] {
            MuseumRules.giveSavingsFish(
                &museum, reached: SavingsBoard.reached(goals: [saving], transactions: rows)
            )
        }
        XCTAssertEqual(give(), ["S03"])
        saving = saving.changed(name: "", target: 9000, endsOn: saving.endsOn)
        XCTAssertEqual(give(), [], "改高了，還沒存到")
        saving = saving.changed(name: "", target: 1000, endsOn: saving.endsOn)
        XCTAssertEqual(give(), [], "改低又存到，同一個目標不再送")
        saving = saving.changed(name: "", target: 1, endsOn: saving.endsOn)
        XCTAssertEqual(give(), [])
        XCTAssertEqual(museum.store, ["S03"])
        XCTAssertEqual(museum.gifted.count, 1)
    }

    /// 舊存檔已經存到的目標：打開時補送一次，之後不再送。
    func testAlreadyReachedGoalFromOldSaveGetsItOnce() throws {
        var old = AquariumState()
        old.museum = state()
        let data = try JSONEncoder().encode(old)
        var json = try XCTUnwrap(JSONSerialization.jsonObject(with: data) as? [String: Any])
        var museum = try XCTUnwrap(json["museum"] as? [String: Any])
        museum["gifted"] = nil
        json["museum"] = museum
        let read = try JSONDecoder().decode(AquariumState.self, from: JSONSerialization.data(withJSONObject: json))
        var opened = try XCTUnwrap(read.museum)
        XCTAssertEqual(opened.gifted, [], "舊存檔沒有這一欄，當沒送過")
        XCTAssertEqual(opened.store, state().store, "其他照舊")

        let reached = SavingsBoard.reached(goals: [goal(1000)], transactions: [tx(5000, "2026-11-11", "薪水")])
        XCTAssertEqual(MuseumRules.giveSavingsFish(&opened, reached: reached), ["S03"])
        XCTAssertEqual(MuseumRules.giveSavingsFish(&opened, reached: reached), [])

        var saved = read
        saved.museum = opened
        let again = try JSONDecoder().decode(AquariumState.self, from: JSONEncoder().encode(saved))
        XCTAssertEqual(again.museum?.gifted, opened.gifted, "送過哪幾個存得起來")
        XCTAssertEqual(again.museum?.store, opened.store)
    }

    func testFishFromSavingsCanGoInATank() {
        var museum = state()
        MuseumRules.giveSavingsFish(&museum, reached: [UUID(), UUID(), UUID()])
        XCTAssertEqual(museum.store, ["S03", "S02", "S01"])
        let tickets = museum.tickets
        // 第一缸 4 格，已經有兩條小魚：放得下小的燈籠魚，不用門票，也不用開到深海館。
        XCTAssertTrue(MuseumRules.addFish("S01", to: 0, state: &museum))
        XCTAssertEqual(museum.tickets, tickets)
        XCTAssertEqual(museum.store, ["S03", "S02"])
        XCTAssertFalse(MuseumRules.addFish("S01", to: 0, state: &museum), "沒有收著的了，深海館還沒開，買不到")
    }
}
