@testable import FinanceCore
import XCTest

// 水族館：目錄、狀態存檔、規則、快照每個數字、魚缸、深度、月結、訪客。一年模擬在 AquariumYearSimTests。

private let days = Days.taipei
private let mainLedger = Ledger.mainID
private let trip = UUID()
private let epoch = Date(timeIntervalSince1970: 0)

private func noon(_ day: String) -> Date {
    days.date(of: day) ?? epoch
}

/// 一筆手動記的。分類是收入的名字（薪水）就是收入。written 是哪一天打開來記的，不給就是紀錄的那一天。
private func row(
    _ amount: Int = 100, on day: String, _ category: String = "飲食", written: String? = nil, ledger: UUID? = nil,
    minute: Int = 0, estimate: DayRange? = nil
) -> Txn {
    let c = Categories.named(category)
    return Txn(
        fields: TxnFields(type: c.kind, amount: amount, occurredOn: day, categoryId: c.id),
        createdAt: noon(written ?? day).addingTimeInterval(Double(minute) * 60), timeZone: "Asia/Taipei",
        estimate: estimate, ledgerId: ledger
    )
}

/// 固定支出自動記的一筆（居住）。
private func posted(
    _ amount: Int, on day: String, item: UUID = UUID(), yearly: Bool = false, ledger: UUID? = nil
) -> Txn {
    let c = Categories.named("居住")
    return Txn(
        fields: TxnFields(type: .expense, amount: amount, occurredOn: day, categoryId: c.id),
        createdAt: noon(day), timeZone: "Asia/Taipei",
        fixed: FixedOrigin(itemId: item, period: String(day.prefix(yearly ? 4 : 7)), isYearly: yearly),
        ledgerId: ledger
    )
}

/// 某個月從 1 號起連續幾天，每天記一筆。
private func daily(
    _ prefix: String, days count: Int, amount: Int, _ category: String = "飲食", ledger: UUID? = nil
) -> [Txn] {
    (1...count).map { row(amount, on: prefix + String(format: "-%02d", $0), category, ledger: ledger) }
}

private func rec(_ day: String, ledger: UUID? = nil, minute: Int = 0) -> Reconciliation {
    Reconciliation(
        ledgerId: ledger, day: day, balance: 0, bookNet: 0, difference: 0, adjustmentId: nil,
        createdAt: noon(day).addingTimeInterval(Double(minute) * 60)
    )
}

/// 一筆預算。category 不給是整個月的總預算。
private func budget(_ amount: Int, from month: String, _ category: String? = nil, ledger: UUID? = nil) -> Budget {
    Budget(
        month: month, amount: amount, createdAt: noon(month), ledgerId: ledger,
        categoryId: category.map { Categories.named($0).id }
    )
}

private func started(_ day: String = "2026-12-01") -> AquariumState {
    var state = AquariumState()
    AquariumRules.start(&state, on: day)
    return state
}

private func shot(
    _ transactions: [Txn] = [], budgets: [Budget] = [], fixed: [FixedExpense] = [],
    reconciliations: [Reconciliation] = [], goals: [SavingsGoal] = [], state: AquariumState = AquariumState(),
    today: String = "2026-12-15"
) -> AquariumSnapshot {
    AquariumSnapshot(
        transactions: transactions, budgets: budgets, fixed: fixed, reconciliations: reconciliations,
        goals: goals, state: state, book: CategoryBook(), today: today, days: days
    )
}

private func fish(_ id: String) -> Fish {
    guard let found = Fish.named(id) else {
        XCTFail("沒有 \(id) 這條魚")
        return Fish.all[0]
    }
    return found
}

private func decor(_ id: String) -> Decor {
    guard let found = Decor.named(id) else {
        XCTFail("沒有 \(id) 這個造景")
        return Decor.all[0]
    }
    return found
}

// MARK: - 目錄、狀態、規則

final class AquariumRulesTests: XCTestCase {
    func testCatalogIsWellFormed() {
        XCTAssertEqual(Fish.all.count, 18)
        XCTAssertEqual(Set(Fish.all.map(\.id)).count, 18, "代號不能重複")
        XCTAssertEqual(Fish.of(.daily).count, 12)
        XCTAssertEqual(Fish.of(.fixed).map(\.id), ["F01", "F02", "F03"])
        XCTAssertEqual(Fish.of(.deep).map(\.id), ["S01", "S02", "S03"])
        XCTAssertEqual(Fish.totalCost, 380)
        XCTAssertTrue(Fish.all.allSatisfy { $0.goal >= 1 && $0.cost > 0 })
        XCTAssertEqual(fish("D01").imageName, "Fish-D01")
        XCTAssertNil(fish("D01").special, "日常缸的魚不用開缸")
        XCTAssertEqual(fish("F02").special, SpecialTank.fixed)
        XCTAssertEqual(fish("S03").special, SpecialTank.deep)
        XCTAssertEqual(fish("S03").cost, 40)
        XCTAssertFalse(fish("D01").isCumulative)
        XCTAssertTrue(fish("D02").isCumulative)
        XCTAssertNil(Fish.named("Z99"))

        XCTAssertEqual(Decor.all.count, 8)
        XCTAssertEqual(Set(Decor.all.map(\.id)).count, 8)
        XCTAssertEqual(Decor.totalCost, 260)
        XCTAssertEqual(decor("G08").cost, 60)
        XCTAssertEqual(decor("G01").imageName, "Decor-G01")
        XCTAssertNil(Decor.named("G99"))
    }

    func testStandardParams() {
        let p = AquariumParams.standard
        XCTAssertEqual(p.feedPerDay, 3)
        XCTAssertEqual(p.pearlsPerReconcile, 5)
        XCTAssertEqual(p.pearlsPerMonthClose, 10)
        XCTAssertEqual(p.tankCost, 30)
        XCTAssertEqual(p.maxDailyTanks, 4)
        XCTAssertEqual(p.crowdedPercent, 85)
        XCTAssertEqual(p.reconciledMonthMin, 2)
        XCTAssertEqual(p.maxFishDrawn, 12)
        // 兩個缸加全部造景要 320 顆珍珠。
        XCTAssertEqual(Decor.totalCost + p.tankCost * SpecialTank.allCases.count, 320)
    }

    func testStateStartsEmpty() {
        let state = AquariumState()
        XCTAssertFalse(state.hasStarted)
        XCTAssertEqual(state.feed, 0)
        XCTAssertEqual(state.pearls, 0)
        XCTAssertEqual(state.deepest, 0)
        XCTAssertTrue(state.met.isEmpty)
        XCTAssertTrue(state.guestbook.isEmpty)
        XCTAssertEqual(state.schemaVersion, AquariumState.currentSchema)
    }

    func testBalancesNeverGoBelowZero() {
        var state = AquariumState()
        state.feedEarned = 3
        state.feedSpent = 5
        state.pearlsEarned = 10
        state.pearlsSpent = 30
        XCTAssertEqual(state.feed, 0)
        XCTAssertEqual(state.pearls, 0)
    }

    func testStateRoundTrip() throws {
        var state = started()
        state.feedEarned = 30
        state.feedSpent = 5
        state.pearlsEarned = 15
        state.pearlsSpent = 0
        state.lastFedDay = "2026-12-10"
        state.lastPearlWeek = "2026-12-07"
        state.closedMonths["2026-11"] = "2026-12-01"
        state.met["D01"] = "2026-12-01"
        state.hatched["D01"] = "2026-12-02"
        state.opened[SpecialTank.fixed.rawValue] = "2026-12-05"
        state.decor["G01"] = "2026-12-06"
        state.moves = ["2026-12-03"]
        state.visitors["2026-12"] = VisitorRecord(
            kind: .puffer, ledgerId: trip, categoryId: Categories.named("飲食").id, baseline: 5000, stayed: true
        )
        state.visitors["2027-01"] = VisitorRecord(kind: .sunfish, ledgerId: nil, baseline: 12)
        state.deepest = 40
        let back = try JSONDecoder().decode(AquariumState.self, from: JSONEncoder().encode(state))
        XCTAssertEqual(back, state)
        XCTAssertEqual(back.feed, 25)
        XCTAssertEqual(back.guestbook.map { $0.month }, ["2026-12"])
        XCTAssertTrue(back.isOpen(.fixed))
        XCTAssertFalse(back.isOpen(.deep))
        XCTAssertTrue(back.owns(decor("G01")))
        XCTAssertNil(back.visitors["2027-01"]?.stayed)
    }

    /// 之後加欄位，舊資料少幾欄也要讀得出來。
    func testOldStateWithMissingFieldsStillLoads() throws {
        let old = Data(#"{"startedOn":"2026-12-01","feedEarned":9,"met":{"D01":"2026-12-01"}}"#.utf8)
        let state = try JSONDecoder().decode(AquariumState.self, from: old)
        XCTAssertEqual(state.startedOn, "2026-12-01")
        XCTAssertEqual(state.feedEarned, 9)
        XCTAssertEqual(state.feed, 9)
        XCTAssertEqual(state.met, ["D01": "2026-12-01"])
        XCTAssertEqual(state.pearls, 0)
        XCTAssertTrue(state.closedMonths.isEmpty)
        XCTAssertTrue(state.hatched.isEmpty)
        XCTAssertTrue(state.moves.isEmpty)
        XCTAssertTrue(state.visitors.isEmpty)
        XCTAssertNil(state.lastFedDay)
        XCTAssertEqual(state.deepest, 0)
        XCTAssertEqual(state.schemaVersion, 1)

        let empty = try JSONDecoder().decode(AquariumState.self, from: Data("{}".utf8))
        XCTAssertEqual(empty, AquariumState())

        // 訪客是比這一版新的種類：只丟掉訪客，其他照留。
        let newer = Data(#"{"feedEarned":3,"visitors":{"2026-12":{"kind":"whale","baseline":1}}}"#.utf8)
        let kept = try JSONDecoder().decode(AquariumState.self, from: newer)
        XCTAssertEqual(kept.feedEarned, 3)
        XCTAssertTrue(kept.visitors.isEmpty)
    }

    func testStartOnlyOnce() {
        var state = AquariumState()
        AquariumRules.start(&state, on: "2026-12-01")
        AquariumRules.start(&state, on: "2026-12-09")
        XCTAssertEqual(state.startedOn, "2026-12-01")
        XCTAssertTrue(state.hasStarted)
    }

    // MARK: 珍珠

    func testReconcilePearlsOncePerWeek() {
        var idle = AquariumState()
        XCTAssertEqual(AquariumRules.creditReconcile(&idle, day: "2026-12-14", days: days), 0, "還沒打開水族館不給")
        XCTAssertEqual(idle.pearls, 0)

        var state = started()
        XCTAssertEqual(AquariumRules.creditReconcile(&state, day: "2026-12-14", days: days), 5)
        XCTAssertEqual(state.lastPearlWeek, "2026-12-14")
        XCTAssertEqual(AquariumRules.creditReconcile(&state, day: "2026-12-20", days: days), 0, "同一週的週日")
        XCTAssertEqual(AquariumRules.creditReconcile(&state, day: "2026-12-21", days: days), 5, "下週一")
        XCTAssertEqual(state.pearls, 10)
        XCTAssertEqual(AquariumRules.creditReconcile(&state, day: "2026-12-16", days: days), 0, "日期倒退不會多拿")
        // 跨年的那一週（2026-12-28 到 2027-01-03）只給一次。
        XCTAssertEqual(AquariumRules.creditReconcile(&state, day: "2026-12-31", days: days), 5)
        XCTAssertEqual(AquariumRules.creditReconcile(&state, day: "2027-01-03", days: days), 0)
        XCTAssertEqual(AquariumRules.creditReconcile(&state, day: "2027-01-04", days: days), 5)
        XCTAssertEqual(state.pearlsEarned, 20)

        var custom = AquariumParams()
        custom.pearlsPerReconcile = 8
        var other = started()
        XCTAssertEqual(AquariumRules.creditReconcile(&other, day: "2026-12-14", days: days, params: custom), 8)
    }

    // MARK: 飼料

    func testFeedOncePerDayWithOwnRecord() {
        let today = "2026-12-15"
        var state = started()
        XCTAssertEqual(AquariumRules.feed(&state, today: today, transactions: [], days: days), 0, "今天沒記")

        // 固定支出自動記的、刪掉的、昨天記的、日期填今天但其實是昨天記的，都不算。
        var gone = row(on: today)
        gone.deletedAt = Date()
        let notMine = [posted(699, on: today), gone, row(on: "2026-12-14"), row(on: today, written: "2026-12-14")]
        XCTAssertEqual(AquariumRules.feed(&state, today: today, transactions: notMine, days: days), 0)
        XCTAssertNil(state.lastFedDay)

        // 今天打開來補記昨天的：算今天有記。
        let backfill = [row(on: "2026-12-14", written: today)]
        XCTAssertEqual(AquariumRules.feed(&state, today: today, transactions: backfill, days: days), 3)
        XCTAssertEqual(state.feed, 3)
        XCTAssertEqual(state.lastFedDay, today)

        // 同一天再記十筆大的也不會再給。
        let many = backfill + (0..<10).map { row(9999, on: today, minute: $0) }
        XCTAssertEqual(AquariumRules.feed(&state, today: today, transactions: many, days: days), 0)
        XCTAssertEqual(state.feedEarned, 3)

        // 隔天有記再給一次；日期倒退不會多拿。
        let next = many + [row(1, on: "2026-12-16")]
        XCTAssertEqual(AquariumRules.feed(&state, today: "2026-12-16", transactions: next, days: days), 3)
        XCTAssertEqual(state.feedEarned, 6)
        XCTAssertEqual(AquariumRules.feed(&state, today: today, transactions: next, days: days), 0)

        var idle = AquariumState()
        XCTAssertEqual(AquariumRules.feed(&idle, today: today, transactions: many, days: days), 0, "還沒打開水族館不給")
    }

    func testIncomeAlsoCountsAsARecordForFeed() {
        var state = started()
        let salary = [row(42000, on: "2026-12-15", "薪水")]
        XCTAssertEqual(AquariumRules.feed(&state, today: "2026-12-15", transactions: salary, days: days), 3)
    }

    // MARK: 遇到

    func testMeetingKeepsTheDate() {
        var one = AquariumSnapshot()
        one.records = 1
        XCTAssertEqual(AquariumRules.newlyMet(one, state: AquariumState()).map(\.id), ["D01"])
        XCTAssertTrue(AquariumRules.isMet(fish("D01"), in: one))
        XCTAssertFalse(AquariumRules.isMet(fish("D02"), in: one))

        var idle = AquariumState()
        XCTAssertEqual(AquariumRules.markMet(one, state: &idle, on: "2026-12-01").map(\.id), [], "還沒打開水族館不記")

        var state = started()
        XCTAssertEqual(AquariumRules.markMet(one, state: &state, on: "2026-12-02").map(\.id), ["D01"])
        XCTAssertEqual(state.met["D01"], "2026-12-02")
        XCTAssertEqual(AquariumRules.markMet(one, state: &state, on: "2026-12-03").map(\.id), [], "不會再說一次")

        // 之後紀錄刪光了：遇到的留著、日期不變。
        XCTAssertEqual(AquariumRules.markMet(AquariumSnapshot(), state: &state, on: "2026-12-04").map(\.id), [])
        XCTAssertEqual(state.met["D01"], "2026-12-02")

        // 再多做幾件事，只說新的。
        var more = one
        more.recordDays = 7
        more.reconciliations = 4
        more.deepest = 50
        XCTAssertEqual(AquariumRules.progress(of: fish("D03"), in: more), 7)
        XCTAssertEqual(AquariumRules.progress(of: fish("D02"), in: more), 7)
        XCTAssertEqual(
            AquariumRules.markMet(more, state: &state, on: "2026-12-10").map(\.id), ["D02", "D05", "D06", "S01", "S02"]
        )
        XCTAssertEqual(state.met["S02"], "2026-12-10")
        XCTAssertEqual(state.met.count, 6)
    }

    func testEveryMetricReachesItsFish() {
        var all = AquariumSnapshot()
        all.records = 1
        all.recordDays = 100
        all.reconciliations = 12
        all.calmMonths = 1
        all.movesInMonth = 3
        all.monthsClosed = 3
        all.catchUps = 3
        all.fixedItems = 1
        all.fixedEnded = 1
        all.fixedShareDrops = 1
        all.deepest = 100
        XCTAssertEqual(AquariumRules.newlyMet(all, state: AquariumState()).count, 18)
        // 每一條都差一點。
        var almost = AquariumSnapshot()
        almost.recordDays = 6
        almost.movesInMonth = 2
        almost.catchUps = 2
        almost.deepest = 24
        XCTAssertEqual(AquariumRules.newlyMet(almost, state: AquariumState()).map(\.id), [])
    }

    // MARK: 孵化

    func testHatchSpendsFeed() {
        var state = started()
        let guppy = fish("D01")
        XCTAssertEqual(AquariumRules.hatchProblem(guppy, state: state), HatchProblem.notMet)
        state.met["D01"] = "2026-12-01"
        XCTAssertEqual(AquariumRules.hatchProblem(guppy, state: state), HatchProblem.notEnoughFeed(short: 5))
        state.feedEarned = 3
        XCTAssertEqual(AquariumRules.hatchProblem(guppy, state: state), HatchProblem.notEnoughFeed(short: 2))
        XCTAssertFalse(AquariumRules.hatch(guppy, state: &state, on: "2026-12-01"))
        XCTAssertEqual(state.feedSpent, 0)
        XCTAssertTrue(state.hatched.isEmpty)

        state.feedEarned = 6
        XCTAssertNil(AquariumRules.hatchProblem(guppy, state: state))
        XCTAssertTrue(AquariumRules.hatch(guppy, state: &state, on: "2026-12-02"))
        XCTAssertEqual(state.feed, 1)
        XCTAssertEqual(state.hatched["D01"], "2026-12-02")
        XCTAssertTrue(state.hasMet(guppy))
        XCTAssertTrue(state.hasHatched(guppy))
        XCTAssertEqual(state.swimming(in: .daily).map(\.id), ["D01"])

        XCTAssertEqual(AquariumRules.hatchProblem(guppy, state: state), HatchProblem.alreadyHatched)
        XCTAssertFalse(AquariumRules.hatch(guppy, state: &state, on: "2026-12-03"))
        XCTAssertEqual(state.feed, 1, "不會扣第二次")
        XCTAssertEqual(state.hatched["D01"], "2026-12-02")
    }

    func testSpecialTankFishNeedTheTankOpen() {
        var state = started()
        state.met["F01"] = "2026-12-01"
        state.met["S01"] = "2026-12-01"
        state.feedEarned = 100
        let anemone = fish("F01")
        XCTAssertEqual(AquariumRules.hatchProblem(anemone, state: state), HatchProblem.tankClosed(.fixed))

        XCTAssertEqual(AquariumRules.openProblem(.fixed, state: state, available: false), TankOpenProblem.unavailable)
        XCTAssertEqual(
            AquariumRules.openProblem(.fixed, state: state, available: true), TankOpenProblem.notEnoughPearls(short: 30)
        )
        state.pearlsEarned = 25
        XCTAssertEqual(
            AquariumRules.openProblem(.fixed, state: state, available: true), TankOpenProblem.notEnoughPearls(short: 5)
        )
        XCTAssertFalse(AquariumRules.open(.fixed, state: &state, available: true, on: "2026-12-05"))
        XCTAssertEqual(state.pearlsSpent, 0)

        state.pearlsEarned = 35
        XCTAssertFalse(AquariumRules.open(.fixed, state: &state, available: false, on: "2026-12-05"), "沒有固定支出不能開")
        XCTAssertNil(AquariumRules.openProblem(.fixed, state: state, available: true))
        XCTAssertTrue(AquariumRules.open(.fixed, state: &state, available: true, on: "2026-12-05"))
        XCTAssertEqual(state.pearls, 5)
        XCTAssertEqual(state.opened["fixed"], "2026-12-05")
        XCTAssertTrue(state.isOpen(.fixed))
        XCTAssertEqual(AquariumRules.openProblem(.fixed, state: state, available: true), TankOpenProblem.alreadyOpen)
        XCTAssertFalse(AquariumRules.open(.fixed, state: &state, available: true, on: "2026-12-06"))
        XCTAssertEqual(state.pearls, 5)

        // 固定缸開了，海葵可以孵；深海還沒開，燈籠魚不行。
        XCTAssertNil(AquariumRules.hatchProblem(anemone, state: state))
        XCTAssertTrue(AquariumRules.hatch(anemone, state: &state, on: "2026-12-05"))
        XCTAssertEqual(state.feed, 90)
        XCTAssertEqual(AquariumRules.hatchProblem(fish("S01"), state: state), HatchProblem.tankClosed(.deep))
    }

    func testBuyingDecor() {
        var state = started()
        let weed = decor("G01")
        XCTAssertEqual(AquariumRules.buyProblem(weed, state: state), DecorBuyProblem.notEnoughPearls(short: 15))
        state.pearlsEarned = 10
        XCTAssertEqual(AquariumRules.buyProblem(weed, state: state), DecorBuyProblem.notEnoughPearls(short: 5))
        XCTAssertFalse(AquariumRules.buy(weed, state: &state, on: "2026-12-06"))
        state.pearlsEarned = 20
        XCTAssertTrue(AquariumRules.buy(weed, state: &state, on: "2026-12-06"))
        XCTAssertEqual(state.pearls, 5)
        XCTAssertEqual(state.decor["G01"], "2026-12-06")
        XCTAssertTrue(state.owns(weed))
        XCTAssertEqual(AquariumRules.buyProblem(weed, state: state), DecorBuyProblem.alreadyBought)
        XCTAssertFalse(AquariumRules.buy(weed, state: &state, on: "2026-12-07"))
        XCTAssertEqual(state.pearls, 5)
    }

    func testMovesAndDeepestOnlyGrow() {
        var state = started()
        AquariumRules.recordMove(&state, on: "2026-11-30")
        AquariumRules.recordMove(&state, on: "2026-12-03")
        AquariumRules.recordMove(&state, on: "2026-12-03")
        XCTAssertEqual(state.moves.count, 3)
        XCTAssertEqual(AquariumRules.moves(inMonthOf: "2026-12-15", state: state), 2)
        XCTAssertEqual(AquariumRules.moves(inMonthOf: "2026-11", state: state), 1)

        XCTAssertTrue(AquariumRules.updateDeepest(&state, percent: 30))
        XCTAssertEqual(state.deepest, 30)
        XCTAssertFalse(AquariumRules.updateDeepest(&state, percent: 20), "變淺不會倒退")
        XCTAssertEqual(state.deepest, 30)
        XCTAssertFalse(AquariumRules.updateDeepest(&state, percent: 30))
        XCTAssertTrue(AquariumRules.updateDeepest(&state, percent: 150))
        XCTAssertEqual(state.deepest, 100)
        XCTAssertFalse(AquariumRules.updateDeepest(&state, percent: -5))
    }
}

// MARK: - 快照的每個數字

final class AquariumSnapshotTests: XCTestCase {
    func testNothingAtStart() {
        let empty = shot()
        XCTAssertEqual(empty, AquariumSnapshot())
        XCTAssertEqual(AquariumRules.newlyMet(empty, state: AquariumState()).map(\.id), [])
    }

    func testCountsFromRecordsAndState() {
        let today = "2026-12-15"
        var gone = row(on: "2026-12-13")
        gone.deletedAt = Date()
        let gap = DayRange(from: "2026-12-01", to: "2026-12-10")
        let rows = [
            row(on: "2026-12-14"), row(on: today), posted(699, on: today), gone,
            row(1400, on: "2026-12-10", "其他", written: today, minute: 3, estimate: gap),
        ]
        var state = AquariumState()
        state.closedMonths = ["2026-10": "2026-11-01", "2026-11": "2026-12-01"]
        state.moves = ["2026-11-03", "2026-11-10", "2026-12-01", "2026-12-02", "2026-12-03"]
        state.deepest = 40
        let recs = [rec("2026-12-01"), rec("2026-12-08"), rec("2026-12-09", ledger: trip)]
        let s = shot(rows, reconciliations: recs, state: state, today: today)
        XCTAssertEqual(s.records, 3, "自動記的、刪掉的不算")
        XCTAssertEqual(s.recordDays, 2)
        XCTAssertEqual(s.reconciliations, 3, "全部帳本一起算")
        XCTAssertEqual(s.monthsClosed, 2)
        XCTAssertEqual(s.movesInMonth, 3, "調最多次的那個月")
        XCTAssertEqual(s.catchUps, 1, "今天才補的那筆大概，日期是 12/10")
        XCTAssertEqual(s.fixedItems, 1, "看得出設過固定支出")
        XCTAssertEqual(s.fixedEnded, 0)
        XCTAssertEqual(s.calmMonths, 0)
        XCTAssertEqual(s.fixedShareDrops, 0)
        XCTAssertEqual(s.depth, 0)
        XCTAssertEqual(s.deepest, 40)

        XCTAssertEqual(s.value(.records), 3)
        XCTAssertEqual(s.value(.recordDays), 2)
        XCTAssertEqual(s.value(.reconciliations), 3)
        XCTAssertEqual(s.value(.calmMonths), 0)
        XCTAssertEqual(s.value(.movesInMonth), 3)
        XCTAssertEqual(s.value(.monthsClosed), 2)
        XCTAssertEqual(s.value(.catchUps), 1)
        XCTAssertEqual(s.value(.fixedItems), 1)
        XCTAssertEqual(s.value(.fixedEnded), 0)
        XCTAssertEqual(s.value(.fixedShareDrops), 0)
        XCTAssertEqual(s.value(.deepest), 40)
    }

    /// 飛魚：回頭補記過 3 筆以前的帳。看的是「記下那天比紀錄的日期晚」。
    func testCatchUpsCountRecordsWrittenLater() {
        let late = [
            row(on: "2026-12-01", written: "2026-12-10", minute: 1),
            row(on: "2026-12-02", written: "2026-12-10", minute: 2),
            row(on: "2026-12-09", written: "2026-12-10", minute: 3),
        ]
        let two = shot(Array(late.prefix(2)))
        XCTAssertEqual(two.catchUps, 2)
        XCTAssertFalse(AquariumRules.isMet(fish("D12"), in: two))
        XCTAssertEqual(AquariumRules.progress(of: fish("D12"), in: two), 2)
        let three = shot(late)
        XCTAssertEqual(three.catchUps, 3)
        XCTAssertTrue(AquariumRules.isMet(fish("D12"), in: three))

        // 當天記的、先記未來日期的、固定支出自動記的、刪掉的，都不算補記。
        var gone = row(on: "2026-12-03", written: "2026-12-10")
        gone.deletedAt = Date()
        let others = [
            row(on: "2026-12-10"), row(on: "2026-12-20", written: "2026-12-10"), posted(699, on: "2026-12-05"), gone,
        ]
        XCTAssertEqual(shot(others).catchUps, 0)
        XCTAssertEqual(shot(late + others).catchUps, 3)
    }

    func testFixedItemsAndEnded() {
        func item(_ startsOn: String, ended: String? = nil) -> FixedExpense {
            let made = FixedExpense(
                fields: FixedFields(amount: 500, categoryId: Categories.named("訂閱").id, schedule: .monthly(day: 5)),
                startsOn: startsOn, createdAt: epoch
            )
            guard let ended else { return made }
            return made.ended(on: ended)
        }
        let active = item("2026-10-01")
        let mistake = item("2026-11-03", ended: "2026-11-03")
        let nextMonth = item("2026-10-20", ended: "2026-11-02")
        let used = item("2026-11-01", ended: "2026-11-20")
        let rows = [posted(500, on: "2026-11-05", item: used.id)]

        XCTAssertEqual(shot(fixed: [active]).fixedItems, 1)
        XCTAssertEqual(shot(fixed: [active]).fixedEnded, 0)
        XCTAssertEqual(shot(fixed: [active, mistake]).fixedEnded, 0, "設錯當天就刪的不算停掉")
        XCTAssertEqual(shot(fixed: [active, mistake, nextMonth]).fixedEnded, 1, "隔月才停的算")
        let all = shot(rows, fixed: [active, mistake, nextMonth, used])
        XCTAssertEqual(all.fixedItems, 4)
        XCTAssertEqual(all.fixedEnded, 2, "自動記過再停的算")
        XCTAssertEqual(shot(rows, fixed: [used.resumed()]).fixedEnded, 0, "復原了就不算")
        // 清單裡找不到、但自動記過的（例如別的裝置留下的紀錄）也算設過。
        XCTAssertEqual(shot([posted(500, on: "2026-11-05")]).fixedItems, 1)
        XCTAssertEqual(shot(rows, fixed: [used]).fixedItems, 1, "同一項不會算兩次")
    }

    func testCalmMonths() {
        let food = [budget(3000, from: "2026-10-01", "飲食")]
        let twice = [rec("2026-11-08"), rec("2026-11-22")]
        let november = daily("2026-11", days: 10, amount: 300)

        XCTAssertEqual(shot(november, budgets: food, reconciliations: twice).calmMonths, 1, "剛好用完不算滿出來")
        XCTAssertEqual(shot(november, budgets: food, reconciliations: [rec("2026-11-08")]).calmMonths, 0, "只對一次不算")
        XCTAssertEqual(shot(november, budgets: food).calmMonths, 0, "沒對帳不算")
        let over = november + [row(1, on: "2026-11-20")]
        XCTAssertEqual(shot(over, budgets: food, reconciliations: twice).calmMonths, 0, "多 1 元就滿出來")
        let few = daily("2026-11", days: 9, amount: 300)
        XCTAssertEqual(shot(few, budgets: food, reconciliations: twice).calmMonths, 0, "那個月記太少")
        let totalOnly = [budget(3000, from: "2026-10-01")]
        XCTAssertEqual(shot(november, budgets: totalOnly, reconciliations: twice).calmMonths, 0, "只訂總預算沒有分類缸")
        let later = [budget(3000, from: "2026-12-01", "飲食")]
        XCTAssertEqual(shot(november, budgets: later, reconciliations: twice).calmMonths, 0, "預算是之後才訂的")
        XCTAssertEqual(shot(november, reconciliations: twice).calmMonths, 0, "沒訂預算")

        // 這個月還沒過完，不算。
        let december = daily("2026-12", days: 10, amount: 100)
        let decemberRecs = [rec("2026-12-01"), rec("2026-12-08")]
        XCTAssertEqual(shot(december, budgets: food, reconciliations: decemberRecs).calmMonths, 0)
        XCTAssertEqual(shot(december, budgets: food, reconciliations: decemberRecs, today: "2027-01-01").calmMonths, 1)
    }

    func testCalmMonthsLookAtEveryBudgetedCategory() {
        let food = [budget(3000, from: "2026-10-01", "飲食")]
        let both = food + [budget(1000, from: "2026-10-01", "交通")]
        let twice = [rec("2026-11-08"), rec("2026-11-22")]
        let november = daily("2026-11", days: 10, amount: 300)

        // 對帳補的差額記在「其他」，那一類沒訂預算就不影響。
        let adjusted = november + [row(5000, on: "2026-11-21", "其他")]
        XCTAssertEqual(shot(adjusted, budgets: food, reconciliations: twice).calmMonths, 1)
        // 另一類訂了預算而且超出。
        let busOver = november + [row(1500, on: "2026-11-21", "交通")]
        XCTAssertEqual(shot(busOver, budgets: both, reconciliations: twice).calmMonths, 0)
        let busFine = november + [row(900, on: "2026-11-21", "交通")]
        XCTAssertEqual(shot(busFine, budgets: both, reconciliations: twice).calmMonths, 1)
        // 訂了預算但那一類整個月沒花，也是沒滿出來。
        XCTAssertEqual(shot(november, budgets: both, reconciliations: twice).calmMonths, 1)
        // 固定支出自動記的也是花掉的錢（居住）。
        let home = [budget(9000, from: "2026-10-01", "居住")]
        let rentOver = november + [posted(9001, on: "2026-11-05")]
        XCTAssertEqual(shot(rentOver, budgets: home, reconciliations: twice).calmMonths, 0)
        let rentFine = november + [posted(9000, on: "2026-11-05")]
        XCTAssertEqual(shot(rentFine, budgets: home, reconciliations: twice).calmMonths, 1)
        // 刪掉的那筆不算花掉的錢。
        var big = row(9000, on: "2026-11-28")
        big.deletedAt = Date()
        XCTAssertEqual(shot(november + [big], budgets: food, reconciliations: twice).calmMonths, 1)
    }

    func testCalmMonthsCountEachLedgerAndMonth() {
        let food = [budget(3000, from: "2026-10-01", "飲食")]
        let twice = [rec("2026-11-08"), rec("2026-11-22")]
        let november = daily("2026-11", days: 10, amount: 300)
        let tripRows = daily("2026-11", days: 10, amount: 50, ledger: trip)
        let tripPlan = [budget(500, from: "2026-10-01", "飲食", ledger: trip)]
        let tripRecs = [rec("2026-11-09", ledger: trip), rec("2026-11-23", ledger: trip)]

        let two = shot(november + tripRows, budgets: food + tripPlan, reconciliations: twice + tripRecs)
        XCTAssertEqual(two.calmMonths, 2, "兩本帳各算一個月")
        let oneLedger = shot(november + tripRows, budgets: food + tripPlan, reconciliations: twice)
        XCTAssertEqual(oneLedger.calmMonths, 1, "旅行那本沒對帳")

        let october = daily("2026-10", days: 10, amount: 300)
        let four = twice + [rec("2026-10-05"), rec("2026-10-19")]
        XCTAssertEqual(shot(october + november, budgets: food, reconciliations: four).calmMonths, 2, "兩個月")
    }

    func testFixedShareDrops() {
        let recs = [rec("2026-10-04"), rec("2026-10-18"), rec("2026-11-08"), rec("2026-11-22")]
        func months(octFixed: Int, novFixed: Int, octIncome: Int = 40000, novIncome: Int = 40000) -> [Txn] {
            var rows = [posted(octFixed, on: "2026-10-05"), posted(novFixed, on: "2026-11-05")]
            if octIncome > 0 { rows.append(row(octIncome, on: "2026-10-05", "薪水")) }
            if novIncome > 0 { rows.append(row(novIncome, on: "2026-11-05", "薪水")) }
            return rows
        }
        XCTAssertEqual(shot(months(octFixed: 12000, novFixed: 11000), reconciliations: recs).fixedShareDrops, 1)
        XCTAssertEqual(shot(months(octFixed: 12000, novFixed: 12000), reconciliations: recs).fixedShareDrops, 0, "一樣不算")
        XCTAssertEqual(shot(months(octFixed: 11000, novFixed: 12000), reconciliations: recs).fixedShareDrops, 0, "變高不算")
        // 固定支出沒變、收入變多，比例也是變低。
        let raise = months(octFixed: 12000, novFixed: 12000, novIncome: 50000)
        XCTAssertEqual(shot(raise, reconciliations: recs).fixedShareDrops, 1)
        // 有一個月沒記收入，沒辦法比。
        let noIncome = months(octFixed: 12000, novFixed: 11000, novIncome: 0)
        XCTAssertEqual(shot(noIncome, reconciliations: recs).fixedShareDrops, 0)
        // 11 月只對一次帳。
        let lower = months(octFixed: 12000, novFixed: 11000)
        XCTAssertEqual(shot(lower, reconciliations: Array(recs.prefix(3))).fixedShareDrops, 0)
        XCTAssertEqual(shot(lower).fixedShareDrops, 0)
        // 每年一次的不算，不然繳完的下個月一定變低。
        let yearly = months(octFixed: 1000, novFixed: 1000) + [posted(12000, on: "2026-10-20", yearly: true)]
        XCTAssertEqual(shot(yearly, reconciliations: recs).fixedShareDrops, 0)
    }

    func testFixedShareDropsNeedFinishedMonthsAndCrossTheYear() {
        // 這個月還沒過完不比；過完了才算。
        let current = [
            posted(12000, on: "2026-11-05"), posted(11000, on: "2026-12-05"),
            row(40000, on: "2026-11-05", "薪水"), row(40000, on: "2026-12-05", "薪水"),
        ]
        let currentRecs = [rec("2026-11-08"), rec("2026-11-22"), rec("2026-12-01"), rec("2026-12-08")]
        XCTAssertEqual(shot(current, reconciliations: currentRecs).fixedShareDrops, 0)
        XCTAssertEqual(shot(current, reconciliations: currentRecs, today: "2027-01-02").fixedShareDrops, 1)

        // 12 月跟隔年 1 月。
        let newYear = [
            posted(12000, on: "2026-12-05"), posted(11000, on: "2027-01-05"),
            row(40000, on: "2026-12-05", "薪水"), row(40000, on: "2027-01-05", "薪水"),
        ]
        let newYearRecs = [rec("2026-12-06"), rec("2026-12-20"), rec("2027-01-03"), rec("2027-01-17")]
        XCTAssertEqual(shot(newYear, reconciliations: newYearRecs, today: "2027-02-10").fixedShareDrops, 1)

        XCTAssertEqual(AquariumMonths.previous("2026-01"), "2025-12")
        XCTAssertEqual(AquariumMonths.previous("2026-03"), "2026-02")
        XCTAssertEqual(AquariumMonths.previous("2026-12"), "2026-11")
        XCTAssertEqual(AquariumMonths.key("2026-12-20"), "2026-12")
    }
}

// MARK: - 魚缸與調缸

final class AquariumTanksTests: XCTestCase {
    private let today = "2026-12-15"

    private func report(_ rows: [Txn], budgets: [Budget]) -> MonthReport {
        Analysis.report(
            month: today, today: today, transactions: rows, budgets: budgets, book: CategoryBook(), days: days
        )
    }

    func testDailyTanksAreTheFourBiggestBudgets() {
        let rows = daily("2026-12", days: 3, amount: 100) + [
            row(9000, on: "2026-12-01", "居住", minute: 1),
            row(1800, on: "2026-12-05", "購物"),
            row(3100, on: "2026-12-06", "交通"),
        ]
        let budgets = [
            budget(6000, from: "2026-12-01", "飲食"), budget(3000, from: "2026-12-01", "交通"),
            budget(9000, from: "2026-12-01", "居住"), budget(2000, from: "2026-12-01", "購物"),
            budget(1000, from: "2026-12-01", "娛樂"),
        ]
        let tanks = Tanks.daily(report: report(rows, budgets: budgets))
        XCTAssertEqual(tanks.map { $0.category?.name ?? "" }, ["居住", "飲食", "交通", "購物"], "預算大的優先，最多 4 缸")
        XCTAssertEqual(Set(tanks.map(\.id)).count, 4)

        let home = tanks[0]
        XCTAssertEqual(home.budget, 9000)
        XCTAssertEqual(home.spent, 9000)
        XCTAssertEqual(home.fillPercent, 100)
        XCTAssertEqual(home.level, .crowded, "剛好用完是好擠，還沒滿出來")
        XCTAssertEqual(home.entries, 1)
        XCTAssertEqual(home.fishCount, 1)
        XCTAssertEqual(home.left, 0)

        let food = tanks[1]
        XCTAssertEqual(food.spent, 300)
        XCTAssertEqual(food.fillPercent, 5)
        XCTAssertEqual(food.level, .roomy)
        XCTAssertEqual(food.entries, 3)
        XCTAssertEqual(food.fishCount, 3)
        XCTAssertTrue(food.hasBudget)

        let bus = tanks[2]
        XCTAssertEqual(bus.spent, 3100)
        XCTAssertEqual(bus.fillPercent, 103)
        XCTAssertEqual(bus.level, .over)
        XCTAssertEqual(bus.left, -100)

        let shopping = tanks[3]
        XCTAssertEqual(shopping.fillPercent, 90)
        XCTAssertEqual(shopping.level, .crowded)

        var two = AquariumParams()
        two.maxDailyTanks = 2
        let fewer = Tanks.daily(report: report(rows, budgets: budgets), params: two)
        XCTAssertEqual(fewer.map { $0.category?.name ?? "" }, ["居住", "飲食"])
    }

    func testTankWithNoRecordsYetIsEmptyButThere() {
        let budgets = [budget(6000, from: "2026-12-01", "飲食")]
        let tanks = Tanks.daily(report: report([], budgets: budgets))
        XCTAssertEqual(tanks.count, 1)
        XCTAssertEqual(tanks[0].category?.name, "飲食")
        XCTAssertEqual(tanks[0].spent, 0)
        XCTAssertEqual(tanks[0].entries, 0)
        XCTAssertEqual(tanks[0].fishCount, 0)
        XCTAssertEqual(tanks[0].level, .roomy)
    }

    func testAtMostTwelveFishAreDrawn() {
        let budgets = [budget(6000, from: "2026-12-01", "飲食")]
        let tanks = Tanks.daily(report: report(daily("2026-12", days: 15, amount: 10), budgets: budgets))
        XCTAssertEqual(tanks[0].entries, 15)
        XCTAssertEqual(tanks[0].fishCount, 12)

        var five = AquariumParams()
        five.maxFishDrawn = 5
        XCTAssertEqual(TankStatus(category: nil, budget: 100, spent: 0, entries: 9, params: five).fishCount, 5)
        XCTAssertEqual(TankStatus(category: nil, budget: 100, spent: 0, entries: 12).fishCount, 12)
        XCTAssertEqual(TankStatus(category: nil, budget: 100, spent: 0, entries: 0).fishCount, 0)
    }

    func testLevelBoundaries() {
        func tank(_ spent: Int) -> TankStatus { TankStatus(category: nil, budget: 1000, spent: spent, entries: 1) }
        XCTAssertEqual(tank(849).level, .roomy)
        XCTAssertEqual(tank(849).fillPercent, 84)
        XCTAssertEqual(tank(850).level, .crowded)
        XCTAssertEqual(tank(1000).level, .crowded)
        XCTAssertEqual(tank(1001).level, .over)
        XCTAssertEqual(tank(2500).fillPercent, 250)
        XCTAssertEqual(tank(0).fillPercent, 0)
    }

    func testOneTankForTheWholeMonthWhenOnlyATotalBudget() {
        let rows = [
            row(1000, on: "2026-12-01"), row(1500, on: "2026-12-02", "交通"), row(500, on: "2026-12-03"),
            row(2000, on: "2026-12-04", "購物"),
        ]
        let tanks = Tanks.daily(report: report(rows, budgets: [budget(20000, from: "2026-12-01")]))
        XCTAssertEqual(tanks.count, 1)
        XCTAssertNil(tanks[0].category)
        XCTAssertEqual(tanks[0].id, "month")
        XCTAssertEqual(tanks[0].budget, 20000)
        XCTAssertEqual(tanks[0].spent, 5000)
        XCTAssertEqual(tanks[0].entries, 4)
        XCTAssertEqual(tanks[0].fillPercent, 25)
        XCTAssertEqual(tanks[0].level, .roomy)

        // 都沒訂：一缸沒有水位的，魚照樣在裡面。
        let bare = Tanks.daily(report: report(rows, budgets: []))
        XCTAssertEqual(bare.count, 1)
        XCTAssertNil(bare[0].category)
        XCTAssertEqual(bare[0].budget, 0)
        XCTAssertFalse(bare[0].hasBudget)
        XCTAssertEqual(bare[0].fillPercent, 0)
        XCTAssertEqual(bare[0].level, .roomy)
        XCTAssertEqual(bare[0].fishCount, 4)
    }

    func testMovingBudgetBetweenTanks() {
        let fun = TankStatus(category: Categories.named("娛樂"), budget: 2000, spent: 750, entries: 2)
        let food = TankStatus(category: Categories.named("飲食"), budget: 6000, spent: 5900, entries: 9)
        XCTAssertEqual(Tanks.moveLimit(from: fun), 1200, "剩 1,250，往下取到百位")
        XCTAssertEqual(Tanks.moveLimit(from: food), 100)

        let moved = Tanks.moved(from: fun, to: food, amount: 500)
        XCTAssertEqual(moved.from, 1500)
        XCTAssertEqual(moved.to, 6500)
        XCTAssertEqual(moved.from + moved.to, fun.budget + food.budget, "總預算不變")

        let tooMuch = Tanks.moved(from: fun, to: food, amount: 5000)
        XCTAssertEqual(tooMuch.from, 800)
        XCTAssertEqual(tooMuch.to, 7200)

        let negative = Tanks.moved(from: fun, to: food, amount: -300)
        XCTAssertEqual(negative.from, 2000)
        XCTAssertEqual(negative.to, 6000)

        // 已經滿出來的缸沒有東西可以移。
        let over = TankStatus(category: Categories.named("交通"), budget: 1000, spent: 1200, entries: 3)
        XCTAssertEqual(Tanks.moveLimit(from: over), 0)
        XCTAssertEqual(Tanks.moved(from: over, to: food, amount: 500).from, 1000)
        XCTAssertEqual(Tanks.moved(from: over, to: food, amount: 500).to, 6000)
    }

    /// 來源缸至少留 100 的預算，不能整缸移光（預算變 0 那一類的缸會消失）。
    func testMovingNeverEmptiesTheSourceTank() {
        let food = TankStatus(category: Categories.named("飲食"), budget: 6000, spent: 5900, entries: 9)
        // 還沒花過：2,000 最多移 1,900。
        let untouched = TankStatus(category: Categories.named("娛樂"), budget: 2000, spent: 0, entries: 0)
        XCTAssertEqual(Tanks.moveLimit(from: untouched), 1900)
        let all = Tanks.moved(from: untouched, to: food, amount: 5000)
        XCTAssertEqual(all.from, 100)
        XCTAssertEqual(all.to, 7900)
        // 花了一點：剩的（1,950）比「預算減 100」（1,900）多，還是 1,900。
        let barely = TankStatus(category: Categories.named("娛樂"), budget: 2000, spent: 50, entries: 1)
        XCTAssertEqual(Tanks.moveLimit(from: barely), 1900)
        // 花得多的照剩的算。
        let half = TankStatus(category: Categories.named("娛樂"), budget: 2000, spent: 1000, entries: 4)
        XCTAssertEqual(Tanks.moveLimit(from: half), 1000)
        // 預算只有 100、150 的沒有東西可以移；200 的可以移 100。
        XCTAssertEqual(Tanks.moveLimit(from: TankStatus(category: nil, budget: 100, spent: 0, entries: 0)), 0)
        XCTAssertEqual(Tanks.moveLimit(from: TankStatus(category: nil, budget: 150, spent: 0, entries: 0)), 0)
        XCTAssertEqual(Tanks.moveLimit(from: TankStatus(category: nil, budget: 200, spent: 0, entries: 0)), 100)
        XCTAssertEqual(Tanks.moveLimit(from: TankStatus(category: nil, budget: 0, spent: 0, entries: 0)), 0)
        // 移光的那種調法存不出預算是 0 的那一筆。
        let made = Tanks.moveBudgets(
            from: untouched, to: food, amount: 2000, month: today, ledgerId: nil, now: noon(today)
        )
        XCTAssertEqual(made.map(\.amount), [100, 7900])
    }

    func testMoveBudgetsAreRealBudgets() {
        let fun = TankStatus(category: Categories.named("娛樂"), budget: 2000, spent: 750, entries: 2)
        let food = TankStatus(category: Categories.named("飲食"), budget: 6000, spent: 5900, entries: 9)
        let made = Tanks.moveBudgets(from: fun, to: food, amount: 500, month: today, ledgerId: trip, now: noon(today))
        XCTAssertEqual(made.count, 2)
        XCTAssertEqual(made.map(\.amount), [1500, 6500])
        XCTAssertEqual(made.map(\.month), ["2026-12-01", "2026-12-01"])
        XCTAssertEqual(made.map(\.categoryId), [Categories.named("娛樂").id, Categories.named("飲食").id])
        XCTAssertTrue(made.allSatisfy { $0.ledgerId == trip })

        // 存進去之後，這個月和下個月都用新的數字。
        let before = [
            budget(2000, from: "2026-11-01", "娛樂", ledger: trip), budget(6000, from: "2026-11-01", "飲食", ledger: trip),
        ]
        let amounts = Budget.categoryAmounts(for: "2027-01-01", in: before + made)
        XCTAssertEqual(amounts[Categories.named("娛樂").id], 1500)
        XCTAssertEqual(amounts[Categories.named("飲食").id], 6500)

        XCTAssertTrue(Tanks.moveBudgets(from: fun, to: food, amount: 0, month: today, ledgerId: nil, now: epoch).isEmpty)
        XCTAssertTrue(Tanks.moveBudgets(from: fun, to: fun, amount: 500, month: today, ledgerId: nil, now: epoch).isEmpty)
        let whole = TankStatus(category: nil, budget: 20000, spent: 0, entries: 0)
        XCTAssertTrue(
            Tanks.moveBudgets(from: whole, to: food, amount: 500, month: today, ledgerId: nil, now: epoch).isEmpty,
            "「這個月」那一缸不是分類缸，不能調"
        )
    }

    func testSpecialTankAvailability() {
        let item = FixedExpense(
            fields: FixedFields(amount: 500, categoryId: Categories.named("訂閱").id, schedule: .monthly(day: 5)),
            startsOn: "2026-11-01", createdAt: epoch
        )
        let goal = SavingsGoal(
            ledgerId: nil, name: "日本", target: 30000, startsOn: "2026-11-10", endsOn: "2027-01-31", createdAt: epoch
        )
        var stopped = goal
        stopped.deletedAt = Date()
        XCTAssertFalse(Tanks.isAvailable(.fixed, fixed: [], goals: [goal]))
        XCTAssertTrue(Tanks.isAvailable(.fixed, fixed: [item], goals: []))
        XCTAssertFalse(Tanks.isAvailable(.fixed, fixed: [item.ended(on: "2026-12-01")], goals: []), "都停掉了就不能開")
        XCTAssertFalse(Tanks.isAvailable(.deep, fixed: [item], goals: []))
        XCTAssertTrue(Tanks.isAvailable(.deep, fixed: [], goals: [goal]))
        XCTAssertFalse(Tanks.isAvailable(.deep, fixed: [], goals: [stopped]))
    }
}

// MARK: - 深度與月結

final class AquariumMonthTests: XCTestCase {
    private func goal(_ target: Int = 30000, ledger: UUID? = nil) -> SavingsGoal {
        SavingsGoal(
            ledgerId: ledger, name: "日本", target: target, startsOn: "2026-11-10", endsOn: "2027-01-31",
            createdAt: epoch
        )
    }

    private let rows = [
        row(50000, on: "2026-11-05", "薪水"),  // 存錢開始以前，不算
        row(40000, on: "2026-11-10", "薪水"),
        row(12000, on: "2026-11-12", "居住"),
        row(10400, on: "2026-11-20"),
    ]

    func testDepthOnlyCountsWhatWasReconciled() {
        func depth(_ recs: [Reconciliation], target: Int = 100_000) -> Int {
            Depth.percent(goal: goal(target), transactions: rows, reconciliations: recs)
        }
        XCTAssertEqual(depth([]), 0, "沒對過帳就是 0")
        XCTAssertEqual(depth([rec("2026-11-05")]), 0, "存錢開始以前對的不算")
        XCTAssertEqual(depth([rec("2026-11-10")]), 40, "對帳那天為止只有那筆薪水")
        XCTAssertEqual(depth([rec("2026-11-15")]), 28)
        XCTAssertEqual(depth([rec("2026-11-25")]), 17)
        XCTAssertEqual(depth([rec("2026-11-25"), rec("2026-11-15")]), 17, "看最後一次對帳")
        XCTAssertEqual(depth([rec("2026-11-25", ledger: trip)]), 0, "別本帳對的不算")

        // 訂 30,000 的話。
        XCTAssertEqual(depth([rec("2026-11-10")], target: 30000), 100, "超過也只到 100")
        XCTAssertEqual(depth([rec("2026-11-15")], target: 30000), 93)
        XCTAssertEqual(depth([rec("2026-11-25")], target: 30000), 58)
        XCTAssertEqual(depth([rec("2026-11-25")], target: 0), 0)
    }

    func testDepthIsZeroWhenSpendingMoreThanEarning() {
        let poor = [row(1000, on: "2026-11-11", "薪水"), row(3000, on: "2026-11-12")]
        XCTAssertEqual(Depth.percent(goal: goal(), transactions: poor, reconciliations: [rec("2026-11-20")]), 0)
    }

    func testSnapshotKeepsTheDeepestEverReached() {
        let recs = [rec("2026-11-25")]
        var state = started("2026-11-01")
        state.deepest = 93
        let was = shot(rows, reconciliations: recs, goals: [goal()], state: state)
        XCTAssertEqual(was.depth, 58)
        XCTAssertEqual(was.deepest, 93, "變淺了，最深的紀錄留著")

        let fresh = shot(rows, reconciliations: recs, goals: [goal()])
        XCTAssertEqual(fresh.depth, 58)
        XCTAssertEqual(fresh.deepest, 58)

        var stopped = goal()
        stopped.deletedAt = Date()
        XCTAssertEqual(shot(rows, reconciliations: recs, goals: [stopped]).depth, 0, "不存了就沒有深度")
        XCTAssertEqual(shot(rows, reconciliations: recs, goals: [goal(ledger: trip)]).depth, 0, "別本帳的存錢看別本的紀錄")

        // refresh：記下最深的，再把新遇到的記上日期。
        var live = started("2026-11-01")
        let newly = AquariumRules.refresh(&live, snapshot: fresh, on: "2026-11-25")
        XCTAssertEqual(live.deepest, 58)
        XCTAssertEqual(newly.map(\.id), ["D01", "D05", "S01", "S02"])
        XCTAssertEqual(live.met["S02"], "2026-11-25")

        var idle = AquariumState()
        XCTAssertEqual(AquariumRules.refresh(&idle, snapshot: fresh, on: "2026-11-25").map(\.id), [])
        XCTAssertEqual(idle.deepest, 0)
    }

    func testMonthCloseOnlyForLastMonth() {
        let november = [row(on: "2026-11-20")]
        var state = started("2026-11-10")
        XCTAssertNil(
            MonthClose.pending(today: "2026-11-30", state: state, transactions: november, days: days), "這個月還沒過完"
        )
        XCTAssertEqual(MonthClose.pending(today: "2026-12-03", state: state, transactions: november, days: days), "2026-11")

        XCTAssertEqual(MonthClose.close(month: "2026-11", state: &state, on: "2026-12-03"), 10)
        XCTAssertEqual(state.pearls, 10)
        XCTAssertEqual(state.closedMonths["2026-11"], "2026-12-03")
        XCTAssertNil(MonthClose.pending(today: "2026-12-03", state: state, transactions: november, days: days))
        XCTAssertEqual(MonthClose.close(month: "2026-11", state: &state, on: "2026-12-04"), 0, "不會結第二次")
        XCTAssertEqual(state.pearls, 10)
        XCTAssertEqual(state.closedMonths["2026-11"], "2026-12-03")

        // 這個月還沒過完不能結。
        XCTAssertEqual(MonthClose.close(month: "2026-12", state: &state, on: "2026-12-31"), 0)
        XCTAssertNil(state.closedMonths["2026-12"])
    }

    func testMonthCloseNeedsAStartedAquariumAndARecord() {
        let november = [row(on: "2026-11-20")]
        let idle = AquariumState()
        XCTAssertNil(MonthClose.pending(today: "2026-12-03", state: idle, transactions: november, days: days))
        var untouched = AquariumState()
        XCTAssertEqual(MonthClose.close(month: "2026-11", state: &untouched, on: "2026-12-03"), 0)
        XCTAssertEqual(untouched, AquariumState())

        // 水族館是 12 月才打開的：11 月不結。
        let late = started("2026-12-01")
        XCTAssertNil(MonthClose.pending(today: "2026-12-03", state: late, transactions: november, days: days))
        // 11 月最後一天打開的：可以。
        let lastDay = started("2026-11-30")
        XCTAssertEqual(
            MonthClose.pending(today: "2026-12-03", state: lastDay, transactions: november, days: days), "2026-11"
        )

        // 上個月只有固定支出自動記的、或那筆刪掉了：不結。
        let state = started("2026-10-01")
        let onlyFixed = [posted(699, on: "2026-11-05")]
        XCTAssertNil(MonthClose.pending(today: "2026-12-03", state: state, transactions: onlyFixed, days: days))
        var gone = row(on: "2026-11-20")
        gone.deletedAt = Date()
        XCTAssertNil(MonthClose.pending(today: "2026-12-03", state: state, transactions: [gone], days: days))
        // 只結上個月：10 月有記、11 月沒記，12 月打開什麼都不結。
        let october = [row(on: "2026-10-20")]
        XCTAssertNil(MonthClose.pending(today: "2026-12-03", state: state, transactions: october, days: days))
        // 跨年。
        let december = [row(on: "2026-12-20")]
        XCTAssertEqual(MonthClose.pending(today: "2027-01-02", state: state, transactions: december, days: days), "2026-12")
    }
}

// MARK: - 訪客

final class AquariumVisitorsTests: XCTestCase {
    private let food = Categories.named("飲食")

    /// 11 月：飲食 5 天共 5,000、交通 2,000、房租自動記 12,000，對帳 1 次。
    private var november: [Txn] {
        daily("2026-11", days: 5, amount: 1000) + [row(2000, on: "2026-11-03", "交通"), posted(12000, on: "2026-11-05")]
    }

    private func pick(_ month: String, _ rows: [Txn], _ recs: [Reconciliation] = [], ledger: UUID? = nil) -> VisitorRecord? {
        Visitors.pick(
            month: month, ledger: ledger ?? mainLedger, transactions: rows, reconciliations: recs,
            book: CategoryBook(), days: days
        )
    }

    private func progress(
        _ record: VisitorRecord, _ month: String, _ rows: [Txn], _ recs: [Reconciliation] = []
    ) -> VisitorProgress {
        Visitors.current(
            record, month: month, transactions: rows, reconciliations: recs, book: CategoryBook(), days: days
        )
    }

    func testMonthlyNumbers() {
        let rows = november + [row(700, on: "2026-11-09", ledger: trip), row(300, on: "2026-12-01")]
        XCTAssertEqual(
            Visitors.spent(in: food.id, inMonthOf: "2026-11", transactions: rows, ledger: mainLedger, book: CategoryBook()),
            5000
        )
        let top = Visitors.topCategory(
            inMonthOf: "2026-11-20", transactions: rows, ledger: mainLedger, book: CategoryBook()
        )
        XCTAssertEqual(top?.id, food.id, "自動記的房租不算花最多的那一類")
        XCTAssertEqual(top?.total, 5000)
        XCTAssertNil(Visitors.topCategory(inMonthOf: "2026-10", transactions: rows, ledger: mainLedger, book: CategoryBook()))

        XCTAssertEqual(Visitors.recordDays(inMonthOf: "2026-11", transactions: rows, ledger: mainLedger, days: days), 5)
        XCTAssertEqual(Visitors.recordDays(inMonthOf: "2026-11", transactions: rows, ledger: trip, days: days), 1)
        XCTAssertEqual(Visitors.recordDays(inMonthOf: "2026-12-09", transactions: rows, ledger: mainLedger, days: days), 1)
        // 12 月才打開來補記 11 月的：算 12 月有記帳的日子。
        let late = [row(on: "2026-11-28", written: "2026-12-02")]
        XCTAssertEqual(Visitors.recordDays(inMonthOf: "2026-11", transactions: late, ledger: mainLedger, days: days), 0)
        XCTAssertEqual(Visitors.recordDays(inMonthOf: "2026-12", transactions: late, ledger: mainLedger, days: days), 1)
    }

    func testPickRotatesByMonth() {
        // 三種都可以出時：12 月河豚、1 月海馬、2 月翻車魚（月份序號除以 3 的餘數）。
        let puffer = pick("2026-12", november, [rec("2026-11-15")])
        XCTAssertEqual(puffer?.kind, .puffer)
        XCTAssertEqual(puffer?.categoryId, food.id)
        XCTAssertEqual(puffer?.baseline, 5000)
        XCTAssertEqual(puffer?.ledgerKey, mainLedger)
        XCTAssertNil(puffer?.stayed)
        XCTAssertEqual(pick("2026-12-09", november, [rec("2026-11-15")])?.kind, .puffer, "給那個月任一天也可以")

        let december = daily("2026-12", days: 5, amount: 1000)
        let seahorse = pick("2027-01", december, [rec("2026-12-10")])
        XCTAssertEqual(seahorse?.kind, .seahorse)
        XCTAssertEqual(seahorse?.baseline, 1)
        XCTAssertNil(seahorse?.categoryId)

        let january = daily("2027-01", days: 5, amount: 1000)
        let sunfish = pick("2027-02", january)
        XCTAssertEqual(sunfish?.kind, .sunfish)
        XCTAssertEqual(sunfish?.baseline, 5)
    }

    func testPickNeedsLastMonthData() {
        XCTAssertNil(pick("2026-12", []), "上個月沒資料就沒有訪客")
        XCTAssertNil(pick("2026-12", [posted(12000, on: "2026-11-05")]), "只有自動記的不算有資料")
        XCTAssertNil(pick("2026-12", november, ledger: trip), "別本帳沒資料")
        XCTAssertNil(pick("2027-01", november), "看的是上個月，不是更早的")
    }

    func testPickSkipsVisitorsThatCannotStay() {
        // 上個月已經對了 4 次帳：海馬不出。剩河豚、翻車魚，1 月輪到第二個。
        let december = daily("2026-12", days: 5, amount: 1000)
        let four = [rec("2026-12-01"), rec("2026-12-08"), rec("2026-12-15"), rec("2026-12-22")]
        XCTAssertEqual(pick("2027-01", december, four)?.kind, .sunfish)

        // 上個月 31 天都有記，2 月只有 28 天，不可能更多：翻車魚不出。剩河豚、海馬，2 月輪到第一個。
        let everyDay = daily("2027-01", days: 31, amount: 100)
        let fromFull = pick("2027-02", everyDay)
        XCTAssertEqual(fromFull?.kind, .puffer)
        XCTAssertEqual(fromFull?.baseline, 3100)
    }

    func testPufferStaysWhenThatCategoryGoesDownAndTheMonthWasReconciled() {
        let record = VisitorRecord(kind: .puffer, ledgerId: nil, categoryId: food.id, baseline: 5000)
        let less = daily("2026-12", days: 3, amount: 1000) + [row(9000, on: "2026-12-02", "購物")]
        let unchecked = progress(record, "2026-12", november + less)
        XCTAssertEqual(unchecked.now, 3000)
        XCTAssertEqual(unchecked.baseline, 5000)
        XCTAssertTrue(unchecked.isAhead)
        XCTAssertFalse(unchecked.counted)
        XCTAssertFalse(unchecked.willStay, "那個月沒對帳不算數")

        let checked = progress(record, "2026-12", november + less, [rec("2026-12-10")])
        XCTAssertTrue(checked.counted)
        XCTAssertTrue(checked.willStay)

        let more = daily("2026-12", days: 6, amount: 1000)
        let over = progress(record, "2026-12-20", november + more, [rec("2026-12-10")])
        XCTAssertEqual(over.now, 6000)
        XCTAssertFalse(over.isAhead)
        XCTAssertFalse(over.willStay)

        let same = daily("2026-12", days: 5, amount: 1000)
        XCTAssertFalse(progress(record, "2026-12", same, [rec("2026-12-10")]).willStay, "一樣多不算少")
    }

    func testSeahorseAndSunfishStayWhenTheNumberGoesUp() {
        let seahorse = VisitorRecord(kind: .seahorse, ledgerId: nil, baseline: 1)
        let once = progress(seahorse, "2026-12", [], [rec("2026-12-10"), rec("2026-11-10")])
        XCTAssertEqual(once.now, 1)
        XCTAssertFalse(once.willStay)
        let twice = progress(seahorse, "2026-12", [], [rec("2026-12-10"), rec("2026-12-17"), rec("2026-12-18", ledger: trip)])
        XCTAssertEqual(twice.now, 2)
        XCTAssertTrue(twice.counted)
        XCTAssertTrue(twice.willStay)

        let sunfish = VisitorRecord(kind: .sunfish, ledgerId: nil, baseline: 5)
        let five = progress(sunfish, "2026-12", daily("2026-12", days: 5, amount: 10))
        XCTAssertEqual(five.now, 5)
        XCTAssertFalse(five.willStay)
        // 同一天記兩筆還是一天；1 月才補記的不算 12 月的。
        let six = daily("2026-12", days: 6, amount: 10)
            + [row(on: "2026-12-06", minute: 5), row(on: "2026-12-07", written: "2027-01-02")]
        let stayed = progress(sunfish, "2026-12", six)
        XCTAssertEqual(stayed.now, 6)
        XCTAssertTrue(stayed.willStay)
    }

    func testArriveOnceAMonthAndSettleWhenTheMonthIsOver() {
        let recs = [rec("2026-11-15"), rec("2026-12-10")]
        var idle = AquariumState()
        XCTAssertNil(
            Visitors.arrive(
                &idle, today: "2026-12-01", ledger: mainLedger, transactions: november, reconciliations: recs,
                book: CategoryBook(), days: days
            ),
            "還沒打開水族館沒有訪客"
        )

        var state = started("2026-11-01")
        let came = Visitors.arrive(
            &state, today: "2026-12-01", ledger: mainLedger, transactions: november, reconciliations: recs,
            book: CategoryBook(), days: days
        )
        XCTAssertEqual(came?.kind, .puffer)
        XCTAssertEqual(state.visitors["2026-12"]?.baseline, 5000)
        XCTAssertNil(
            Visitors.arrive(
                &state, today: "2026-12-02", ledger: mainLedger, transactions: november, reconciliations: recs,
                book: CategoryBook(), days: days
            ),
            "一個月一隻"
        )

        // 12 月飲食只花 3,000，也對過帳。月份還沒過完不結算。
        let rows = november + daily("2026-12", days: 3, amount: 1000)
        let early = Visitors.settle(
            &state, today: "2026-12-20", transactions: rows, reconciliations: recs, book: CategoryBook(), days: days
        )
        XCTAssertTrue(early.isEmpty)
        XCTAssertNil(state.visitors["2026-12"]?.stayed)
        XCTAssertTrue(state.guestbook.isEmpty)

        let settled = Visitors.settle(
            &state, today: "2027-01-01", transactions: rows, reconciliations: recs, book: CategoryBook(), days: days
        )
        XCTAssertEqual(settled.map { $0.month }, ["2026-12"])
        XCTAssertEqual(settled.first?.record.stayed, true)
        XCTAssertEqual(state.visitors["2026-12"]?.stayed, true)
        XCTAssertEqual(state.guestbook.map { $0.month }, ["2026-12"])

        let again = Visitors.settle(
            &state, today: "2027-01-02", transactions: rows, reconciliations: recs, book: CategoryBook(), days: days
        )
        XCTAssertTrue(again.isEmpty, "結算過的不再結一次")
    }

    func testVisitorThatDidNotStayCostsNothing() {
        var state = started("2026-11-01")
        state.feedEarned = 9
        state.pearlsEarned = 15
        state.visitors["2026-12"] = VisitorRecord(kind: .puffer, ledgerId: nil, categoryId: food.id, baseline: 5000)
        let rows = daily("2026-12", days: 6, amount: 1000)
        let settled = Visitors.settle(
            &state, today: "2027-01-05", transactions: rows, reconciliations: [rec("2026-12-10")],
            book: CategoryBook(), days: days
        )
        XCTAssertEqual(settled.first?.record.stayed, false)
        XCTAssertEqual(state.visitors["2026-12"]?.stayed, false)
        XCTAssertTrue(state.guestbook.isEmpty)
        XCTAssertEqual(state.feed, 9)
        XCTAssertEqual(state.pearls, 15)
    }
}
