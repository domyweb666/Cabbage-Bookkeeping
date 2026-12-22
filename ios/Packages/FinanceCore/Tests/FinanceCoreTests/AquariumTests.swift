@testable import FinanceCore
import XCTest

// 水族館：目錄、狀態存檔、規則、晚上誰來、魚缸、深度、月結。一年模擬在 AquariumYearSimTests。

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
    _ transactions: [Txn] = [], reconciliations: [Reconciliation] = [], goals: [SavingsGoal] = [],
    state: AquariumState = AquariumState()
) -> AquariumSnapshot {
    AquariumSnapshot(transactions: transactions, reconciliations: reconciliations, goals: goals, state: state)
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
        XCTAssertEqual(Fish.all.count, 21)
        XCTAssertEqual(Set(Fish.all.map(\.id)).count, 21, "代號不能重複")
        XCTAssertEqual(Fish.of(.daily).count, 17)
        XCTAssertEqual(Fish.of(.fixed).map(\.id), ["F01"])
        XCTAssertEqual(Fish.of(.deep).map(\.id), ["S01", "S02", "S03"])
        XCTAssertEqual(fish("D01").imageName, "Fish-D01")
        XCTAssertEqual(fish("D01").sheetName, "FishSheet-D01")
        XCTAssertEqual(fish("V02").imageName, "Visitor-seahorse", "以前的訪客沿用原本的圖")
        XCTAssertEqual(fish("V02").sheetName, "VisitorSheet-seahorse")
        XCTAssertNil(Fish.named("Z99"))
        for item in Fish.all {
            XCTAssertFalse(item.wishes.isEmpty, item.id)
            XCTAssertEqual(Set(item.wishes.map(\.key)).count, item.wishes.count, "\(item.id)：一種線索最多一條")
        }
        // 每一組分類都真的有，造景代號也都認得；每一種造景至少有一種魚喜歡。
        let groups = Set(Categories.groups(.expense).map(\.name))
        var liked = Set<String>()
        for wish in Fish.all.flatMap(\.wishes) {
            if case .group(let name) = wish { XCTAssertTrue(groups.contains(name), name) }
            if case .decor(let ids) = wish { liked.formUnion(ids) }
        }
        XCTAssertEqual(liked, Set(Decor.all.map(\.id)))

        XCTAssertEqual(Decor.all.count, 8)
        XCTAssertEqual(Set(Decor.all.map(\.id)).count, 8)
        XCTAssertEqual(Decor.totalCost, 260)
        XCTAssertEqual(decor("G08").cost, 60)
        XCTAssertEqual(decor("G01").imageName, "Decor-G01")
        XCTAssertNil(Decor.named("G99"))
    }

    func testStandardParams() {
        let p = AquariumParams.standard
        XCTAssertEqual(p.pearlsPerReconcile, 5)
        XCTAssertEqual(p.pearlsPerMonthClose, 10)
        XCTAssertEqual(p.tankCost, 30)
        XCTAssertEqual(p.maxDailyTanks, 4)
        XCTAssertEqual(p.crowdedPercent, 85)
        XCTAssertEqual(p.homeAt, 5)
        XCTAssertEqual(p.maxFishDrawn, 12)
        // 兩個缸加全部造景要 320 顆珍珠。
        XCTAssertEqual(Decor.totalCost + p.tankCost * SpecialTank.allCases.count, 320)
    }

    func testStateStartsEmpty() {
        let state = AquariumState()
        XCTAssertFalse(state.hasStarted)
        XCTAssertEqual(state.pearls, 0)
        XCTAssertEqual(state.deepest, 0)
        XCTAssertTrue(state.visits.isEmpty)
        XCTAssertTrue(state.guests.isEmpty)
        XCTAssertEqual(state.schemaVersion, AquariumState.currentSchema)
    }

    func testBalancesNeverGoBelowZero() {
        var state = AquariumState()
        state.pearlsEarned = 10
        state.pearlsSpent = 30
        XCTAssertEqual(state.pearls, 0)
    }

    func testStateRoundTrip() throws {
        var state = started()
        state.pearlsEarned = 15
        state.lastFedDay = "2026-12-10"
        state.lastPearlWeek = "2026-12-07"
        state.lastNight = "2026-12-09"
        state.bait = "food"
        state.closedMonths["2026-11"] = "2026-12-01"
        state.visits["D01"] = FishVisit(times: 5, first: "2026-12-01", last: "2026-12-08")
        state.settled["D01"] = "2026-12-08"
        state.clues["D04"] = [.water, .decor]
        state.guests = [NightGuest(night: "2026-12-09", spot: "food", fish: "D05", clueFish: "D04", clue: .tank)]
        state.opened[SpecialTank.fixed.rawValue] = "2026-12-05"
        state.decor["G01"] = "2026-12-06"
        state.decorTank["G01"] = "food"
        state.moves = ["2026-12-03"]
        state.deepest = 40
        let back = try JSONDecoder().decode(AquariumState.self, from: JSONEncoder().encode(state))
        XCTAssertEqual(back, state)
        XCTAssertTrue(back.isOpen(.fixed))
        XCTAssertFalse(back.isOpen(.deep))
        XCTAssertTrue(back.owns(decor("G01")))
        XCTAssertTrue(back.livesHere(fish("D01")))
    }

    /// 舊玩法的存檔：遇到的、孵出來的、留下來的訪客都算來過一次，孵出來的照樣住著，珍珠造景一樣不少。
    func testOldPlayIsKept() throws {
        let old = Data(#"""
        {"startedOn":"2026-11-01","feedEarned":90,"feedSpent":15,"pearlsEarned":40,"pearlsSpent":15,
         "lastFedDay":"2026-12-14","met":{"D01":"2026-11-01","D05":"2026-11-10"},"hatched":{"D01":"2026-11-05"},
         "decor":{"G01":"2026-11-20"},"schemaVersion":1,
         "visitors":{"2026-10":{"kind":"puffer","baseline":1,"stayed":true},
                     "2026-11":{"kind":"seahorse","baseline":1,"stayed":false},
                     "2026-12":{"kind":"puffer","baseline":1}}}
        """#.utf8)
        let state = try JSONDecoder().decode(AquariumState.self, from: old)
        XCTAssertEqual(state.schemaVersion, 2)
        XCTAssertEqual(state.pearls, 25)
        XCTAssertTrue(state.owns(decor("G01")))
        XCTAssertEqual(state.visits["D01"], FishVisit(times: 1, first: "2026-11-01", last: "2026-11-01"))
        XCTAssertEqual(state.visits["D05"]?.times, 1)
        XCTAssertEqual(state.swimming(in: .daily).map(\.id), ["D01"])
        XCTAssertEqual(state.visits["V01"]?.times, 2, "留下來的、還沒結算的都算")
        XCTAssertNil(state.visits["V02"], "沒留下來的不算")
        // 更新前那天有記帳：更新後第一次打開就有一晚可以看。
        XCTAssertEqual(AquariumNight.due(state, today: "2026-12-15"), "2026-12-14")

        // 換過一次就不會再換第二次。
        let again = try JSONDecoder().decode(AquariumState.self, from: JSONEncoder().encode(state))
        XCTAssertEqual(again, state)
    }

    /// 之後加欄位，舊資料少幾欄也要讀得出來。
    func testOldStateWithMissingFieldsStillLoads() throws {
        let old = Data(#"{"startedOn":"2026-12-01","met":{"D01":"2026-12-01"}}"#.utf8)
        let state = try JSONDecoder().decode(AquariumState.self, from: old)
        XCTAssertEqual(state.startedOn, "2026-12-01")
        XCTAssertEqual(state.visits.keys.sorted(), ["D01"])
        XCTAssertEqual(state.pearls, 0)
        XCTAssertNil(state.lastFedDay)

        let empty = try JSONDecoder().decode(AquariumState.self, from: Data("{}".utf8))
        XCTAssertEqual(empty, AquariumState())

        // 線索、客人是比這一版新的種類：只丟掉那一欄，其他照留。
        let newer = Data(#"""
        {"pearlsEarned":3,"schemaVersion":2,"clues":{"D01":["moon"]},"guests":[{"night":"2026-12-01","spot":"a","clue":"moon"}]}
        """#.utf8)
        let kept = try JSONDecoder().decode(AquariumState.self, from: newer)
        XCTAssertEqual(kept.pearlsEarned, 3)
        XCTAssertTrue(kept.clues.isEmpty)
        XCTAssertTrue(kept.guests.isEmpty)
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
        XCTAssertFalse(AquariumRules.feed(&state, today: today, transactions: [], days: days), "今天沒記")

        // 固定支出自動記的、刪掉的、昨天記的、日期填今天但其實是昨天記的，都不算。
        var gone = row(on: today)
        gone.deletedAt = Date()
        let notMine = [posted(699, on: today), gone, row(on: "2026-12-14"), row(on: today, written: "2026-12-14")]
        XCTAssertFalse(AquariumRules.feed(&state, today: today, transactions: notMine, days: days))
        XCTAssertNil(state.lastFedDay)

        // 今天打開來補記昨天的：算今天有記。
        let backfill = [row(on: "2026-12-14", written: today)]
        XCTAssertTrue(AquariumRules.feed(&state, today: today, transactions: backfill, days: days))
        XCTAssertEqual(state.lastFedDay, today)
        // 同一天再記十筆大的也是同一晚。
        let many = backfill + (0..<10).map { row(9999, on: today, minute: $0) }
        XCTAssertFalse(AquariumRules.feed(&state, today: today, transactions: many, days: days))

        // 隔天有記再給一次；日期倒退不會多拿。
        let next = many + [row(1, on: "2026-12-16")]
        XCTAssertTrue(AquariumRules.feed(&state, today: "2026-12-16", transactions: next, days: days))
        XCTAssertFalse(AquariumRules.feed(&state, today: today, transactions: next, days: days))

        var idle = AquariumState()
        XCTAssertFalse(AquariumRules.feed(&idle, today: today, transactions: many, days: days), "還沒打開水族館不給")
    }

    func testIncomeAndNoSpendingDayAlsoFeed() {
        var state = started()
        let salary = [row(42000, on: "2026-12-15", "薪水")]
        XCTAssertTrue(AquariumRules.feed(&state, today: "2026-12-15", transactions: salary, days: days))
        XCTAssertFalse(AquariumRules.feedWithoutSpending(&state, today: "2026-12-15"), "今天已經有了")
        XCTAssertTrue(AquariumRules.feedWithoutSpending(&state, today: "2026-12-16"))
        XCTAssertEqual(state.lastFedDay, "2026-12-16")
        var idle = AquariumState()
        XCTAssertFalse(AquariumRules.feedWithoutSpending(&idle, today: "2026-12-16"))
    }

    // MARK: 開缸

    func testOpeningSpecialTanks() {
        var state = started()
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
    }

    func testBuyingDecor() {
        var state = started()
        let weed = decor("G01")
        XCTAssertEqual(AquariumRules.buyProblem(weed, state: state), DecorBuyProblem.notEnoughPearls(short: 15))
        state.pearlsEarned = 10
        XCTAssertEqual(AquariumRules.buyProblem(weed, state: state), DecorBuyProblem.notEnoughPearls(short: 5))
        XCTAssertFalse(AquariumRules.buy(weed, state: &state, on: "2026-12-06"))
        state.pearlsEarned = 20
        XCTAssertTrue(AquariumRules.buy(weed, state: &state, on: "2026-12-06", tank: "b"))
        XCTAssertEqual(state.pearls, 5)
        XCTAssertEqual(state.decorTank["G01"], "b")
        XCTAssertEqual(state.decor["G01"], "2026-12-06")
        XCTAssertTrue(state.owns(weed))
        XCTAssertEqual(AquariumRules.buyProblem(weed, state: state), DecorBuyProblem.alreadyBought)
        XCTAssertFalse(AquariumRules.buy(weed, state: &state, on: "2026-12-07"))
        XCTAssertEqual(state.pearls, 5)
    }

    /// 選過的缸聽選的；沒選過、那一缸不在了照順序平均分。換缸不用珍珠。
    func testDecorPlacements() {
        var state = started()
        state.decor = ["G01": "2026-12-01", "G02": "2026-12-01", "G04": "2026-12-01"]
        XCTAssertEqual(AquariumRules.placements(state, tanks: ["a", "b"]), ["G01": "a", "G02": "b", "G04": "a"])
        AquariumRules.place(decor("G04"), in: "b", state: &state)
        AquariumRules.place(decor("G08"), in: "b", state: &state)
        XCTAssertNil(state.decorTank["G08"], "沒買的不能擺")
        XCTAssertEqual(AquariumRules.placements(state, tanks: ["a", "b"])["G04"], "b")
        XCTAssertEqual(AquariumRules.placements(state, tanks: ["a"])["G04"], "a", "那一缸不在了")
        XCTAssertEqual(AquariumRules.placements(state, tanks: []), [:])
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

// MARK: - 晚上誰來

final class AquariumNightTests: XCTestCase {
    private let food = Categories.named("飲食")
    private let bus = Categories.named("交通")

    /// 一缸，水剩百分之幾。
    private func tank(_ category: TxCategory?, water: Int) -> TankStatus {
        TankStatus(category: category, budget: 100, spent: 100 - water, entries: 1)
    }

    private func night(_ day: String = "2026-12-05", _ tanks: [TankStatus], _ state: AquariumState) -> Night {
        Night(day: day, tanks: tanks, state: state)
    }

    /// 過一晚再揭曉。
    @discardableResult
    private func sleep(_ state: inout AquariumState, _ day: String, _ tanks: [TankStatus]) -> NightReveal? {
        state.lastFedDay = day
        AquariumNight.settle(&state, night: Night(day: day, tanks: tanks, state: state))
        return AquariumNight.reveal(&state)
    }

    func testDueOnlyAfterAFedNight() {
        var state = started()
        XCTAssertNil(AquariumNight.due(state, today: "2026-12-02"), "沒有飼料")
        state.lastFedDay = "2026-12-02"
        XCTAssertNil(AquariumNight.due(state, today: "2026-12-02"), "還沒過一晚")
        XCTAssertEqual(AquariumNight.due(state, today: "2026-12-05"), "2026-12-02")
        AquariumNight.settle(&state, night: night("2026-12-02", [tank(food, water: 100)], state))
        XCTAssertNil(AquariumNight.due(state, today: "2026-12-05"), "算過就不再算")
        let once = state
        AquariumNight.settle(&state, night: night("2026-12-02", [tank(food, water: 100)], state))
        XCTAssertEqual(state, once)
        state.startedOn = nil
        state.lastFedDay = "2026-12-04"
        XCTAssertNil(AquariumNight.due(state, today: "2026-12-05"))
    }

    func testBaitGoesToTheFullestTankUnlessPicked() {
        var state = started()
        let tanks = [tank(food, water: 40), tank(bus, water: 90), tank(Categories.named("購物"), water: 90)]
        let one = night("2026-12-05", tanks, state)
        XCTAssertEqual(one.spot(bait: nil)?.id, tanks[1].id, "水最多的，一樣多取前面的")
        XCTAssertEqual(one.spot(bait: tanks[0].id)?.id, tanks[0].id)
        XCTAssertEqual(one.spot(bait: "gone")?.id, tanks[1].id, "選的那一缸不在了就自動")
        state.bait = tanks[0].id
        AquariumNight.settle(&state, night: one)
        XCTAssertEqual(state.guests.first?.spot, tanks[0].id)
        XCTAssertNil(state.bait, "過了一晚回到自動")
    }

    /// 條件最多的先來；來過的排後面；同一份資料每次一樣。
    func testWhoComesTakesTurns() {
        var state = started()
        let tanks = [tank(food, water: 60)]
        XCTAssertEqual(sleep(&state, "2026-12-01", tanks)?.fish?.id, "D02", "小丑魚的條件比孔雀魚多")
        // 這本帳沒有交通、玩樂、購物的缸，那幾種不挑缸，也會來。
        let second = sleep(&state, "2026-12-02", tanks)
        XCTAssertNotNil(second?.fish)
        XCTAssertNotEqual(second?.fish?.id, "D02")
        XCTAssertEqual(second?.isNew, true)
        // 還沒揭曉的也算來過，連著幾晚沒看不會是同一種。
        for day in ["2026-12-03", "2026-12-04"] {
            AquariumNight.settle(&state, night: night(day, tanks, state))
        }
        XCTAssertEqual(state.guests.count, 2)
        XCTAssertNotEqual(state.guests[0].fish, state.guests[1].fish)
        XCTAssertNotEqual(state.guests[0].fish, "D02")
    }

    func testGroupOnlyMattersWhenYouHaveThatTank() {
        let state = started()
        let both = night("2026-12-05", [tank(food, water: 80), tank(bus, water: 80)], state)
        XCTAssertFalse(both.comes(fish("D12"), to: both.spots[0]), "有交通缸，飛魚只去交通缸")
        XCTAssertTrue(both.comes(fish("D12"), to: both.spots[1]))
        let only = night("2026-12-05", [tank(food, water: 80)], state)
        XCTAssertTrue(only.comes(fish("D12"), to: only.spots[0]), "沒有交通缸，哪一缸都去")
        // 咖啡（吃喝）的缸也算吃喝。
        let coffee = night("2026-12-05", [tank(Categories.named("咖啡"), water: 80), tank(bus, water: 80)], state)
        XCTAssertTrue(coffee.comes(fish("D02"), to: coffee.spots[0]))
        // 沒訂預算：沒有水位，不挑水的照樣來。
        let bare = night("2026-12-05", [TankStatus(category: nil, budget: 0, spent: 500, entries: 3)], state)
        XCTAssertTrue(bare.comes(fish("D01"), to: bare.spots[0]))
        XCTAssertFalse(bare.comes(fish("D02"), to: bare.spots[0]))
    }

    func testWaterDecorAndDay() {
        var state = started()
        let ebb = night("2026-12-05", [TankStatus(category: food, budget: 100, spent: 130, entries: 1)], state)
        XCTAssertEqual(ebb.spots[0].water, 0)
        XCTAssertTrue(ebb.comes(fish("F03"), to: ebb.spots[0]), "退潮有海星")
        XCTAssertTrue(ebb.comes(fish("D05"), to: ebb.spots[0]))
        XCTAssertFalse(ebb.comes(fish("D01"), to: ebb.spots[0]))

        let tanks = [tank(food, water: 60), tank(bus, water: 60)]
        XCTAssertFalse(night("2026-12-05", tanks, state).comes(fish("D04"), to: night("2026-12-05", tanks, state).spots[0]))
        state.decor["G06"] = "2026-12-01"
        state.decorTank["G06"] = tanks[0].id
        let placed = night("2026-12-05", tanks, state)
        XCTAssertTrue(placed.comes(fish("D04"), to: placed.spots[0]), "海帶林可以代替珊瑚")
        state.decorTank["G06"] = tanks[1].id
        let moved = night("2026-12-05", tanks, state)
        XCTAssertFalse(moved.comes(fish("D04"), to: moved.spots[0]), "擺在別缸不算")

        XCTAssertFalse(moved.comes(fish("V03"), to: moved.spots[0]))
        let late = night("2026-12-25", tanks, state)
        XCTAssertTrue(late.comes(fish("V03"), to: late.spots[0]), "25 號以後翻車魚才來")
    }

    func testSpecialSpots() {
        var state = started()
        state.opened = ["fixed": "2026-12-01", "deep": "2026-12-01"]
        state.deepest = 20
        let tanks = [tank(food, water: 60)]
        XCTAssertEqual(night("2026-12-05", tanks, state).spots.map(\.id), [tanks[0].id, "fixed"], "深海太淺還放不了")
        state.deepest = 60
        let deep = night("2026-12-05", tanks, state)
        XCTAssertEqual(deep.spots.map(\.id), [tanks[0].id, "fixed", "deep"])
        XCTAssertEqual(AquariumNight.whoComes(state, to: deep.spots[1], night: deep)?.id, "F01")
        XCTAssertEqual(AquariumNight.whoComes(state, to: deep.spots[2], night: deep)?.id, "S01")
        XCTAssertFalse(deep.comes(fish("S03"), to: deep.spots[2]))
        XCTAssertFalse(deep.comes(fish("F03"), to: deep.spots[1]), "日常缸的魚不去固定缸")
        XCTAssertNil(AquariumNight.clue(state, at: deep.spots[2], night: deep, coming: nil))
    }

    /// 一晚補一條，先補沒做到的；同一條不會補兩次；來過的不用補。
    func testCluesFillInOneByOne() {
        var state = started()
        let tanks = [tank(food, water: 60), tank(bus, water: 30)]
        var given: Set<String> = []
        for number in 1...28 {
            let day = String(format: "2026-12-%02d", number)
            let before = state.clues.values.reduce(0) { $0 + $1.count }
            let shown = sleep(&state, day, tanks)
            let after = state.clues.values.reduce(0) { $0 + $1.count }
            XCTAssertLessThanOrEqual(after - before, 1, day)
            if let id = shown?.guest.clueFish, let key = shown?.guest.clue {
                XCTAssertTrue(given.insert(id + key.rawValue).inserted, "\(day) 補過了：\(id) \(key)")
            }
        }
        XCTAssertGreaterThan(given.count, 5)
        for (id, keys) in state.clues {
            XCTAssertEqual(Set(keys).count, keys.count, id)
        }
    }

    func testFifthVisitMovesIn() {
        var state = started()
        state.visits["D05"] = FishVisit(times: 4, first: "2026-11-01", last: "2026-11-20")
        for id in ["F02", "F03"] { state.visits[id] = FishVisit(times: 1, first: "2026-12-03", last: "2026-12-03") }
        let low = [tank(food, water: 10)]
        let shown = sleep(&state, "2026-12-05", low)
        XCTAssertEqual(shown?.fish?.id, "D05", "最久沒來的")
        XCTAssertEqual(shown?.times, 5)
        XCTAssertEqual(shown?.movedIn, true)
        XCTAssertEqual(shown?.isNew, false)
        XCTAssertEqual(state.settled["D05"], "2026-12-05")
        XCTAssertEqual(state.swimming(in: .daily).map(\.id), ["D05"])
        // 住下來的讓給還沒住下來的；真的沒有別人才又是牠。
        XCTAssertEqual(sleep(&state, "2026-12-06", low)?.fish?.id, "F03")
        XCTAssertEqual(sleep(&state, "2026-12-07", [tank(food, water: 18)])?.fish?.id, "D05")
        XCTAssertEqual(state.settled["D05"], "2026-12-05", "住下來的日子不變")
    }

    func testRevealingNothing() {
        var state = started()
        XCTAssertNil(AquariumNight.reveal(&state))
        // 比這一版新的魚：不當機，也不記。
        state.guests = [NightGuest(night: "2026-12-01", spot: "a", fish: "Z99", clueFish: nil, clue: nil)]
        XCTAssertNil(AquariumNight.reveal(&state)?.fish)
        XCTAssertTrue(state.guests.isEmpty)
        XCTAssertTrue(state.visits.isEmpty)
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
        XCTAssertEqual(tank(0).waterPercent, 100)
        XCTAssertEqual(tank(300).waterPercent, 70)
        XCTAssertEqual(tank(1000).waterPercent, 0)
        XCTAssertEqual(tank(2500).waterPercent, 0)
        XCTAssertEqual(tank(-50).waterPercent, 100, "退款比花的多也只到滿")
        XCTAssertEqual(TankStatus(category: nil, budget: 0, spent: 5, entries: 1).waterPercent, 0)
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
