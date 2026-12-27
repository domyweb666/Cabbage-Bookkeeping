@testable import FinanceCore
import XCTest

// 接手水族館：欠款、亮起來的六塊、裝修、稱號、星等、開館門檻、開場的信、舊存檔怎麼接上。
// 兩個館以內的數字另外由 MuseumGoldenTests 跟試玩版逐步比對。

private let days = Days.taipei
private let firstDay = "2026-12-28"

private func fresh() -> MuseumState {
    MuseumState(openedOn: firstDay)
}

private func day(_ number: Int) -> String {
    days.adding(days: number - 1, to: firstDay)
}

/// 開了 halls 個館，每個缸位都修好、加到最大，放兩條大魚一條中魚（都喜歡這種缸）。
private func full(halls: Int, kind: MuseumKind = .food) -> MuseumState {
    let fish: [MuseumKind: [String]] = [
        .food: ["D04", "D04", "V01"], .ride: ["V03", "V03", "D12"], .fun: ["D11", "D11", "D06"],
        .shop: ["D07", "D07", "D08"],
    ]
    var state = fresh()
    state.halls = halls
    state.sites = (0..<halls * 6).map { site -> MuseumTank? in
        var tank = MuseumTank(kind: kind, hall: site / 6, fish: fish[kind] ?? [])
        tank.level = 2
        return tank
    }
    return state
}

final class MuseumDebtTests: XCTestCase {
    func testWeekCountsSevenDaysFromTakeover() {
        let state = fresh()
        XCTAssertEqual(MuseumTakeover.week(state, today: day(1), days: days), 1)
        XCTAssertEqual(MuseumTakeover.week(state, today: day(7), days: days), 1)
        XCTAssertEqual(MuseumTakeover.week(state, today: day(8), days: days), 2)
        XCTAssertEqual(MuseumTakeover.week(state, today: day(43), days: days), 7)
        XCTAssertEqual(MuseumTakeover.week(state, today: "2026-12-01", days: days), 1, "時鐘倒退算第 1 週")
        XCTAssertEqual(MuseumTakeover.week(MuseumState(), today: day(30), days: days), 1, "還沒補上接手日")
    }

    func testFirstInstalment() {
        var state = fresh()
        var debt = MuseumTakeover.debt(state, today: day(1), days: days)
        XCTAssertEqual(debt.paid, 0)
        XCTAssertEqual(debt.count, 6)
        XCTAssertEqual(debt.left, 600)
        XCTAssertEqual(debt.open, 1, "第一週就開放第一期")
        XCTAssertEqual(debt.next, 30)
        XCTAssertEqual(debt.shortTickets, 10, "手上 20 張，還差 10 張")
        XCTAssertEqual(debt.nextPiece, .sign)
        XCTAssertFalse(debt.canPay)
        XCTAssertFalse(MuseumTakeover.payDebt(&state, today: day(1), days: days), "門票不夠")
        XCTAssertEqual(state, fresh(), "還不成什麼都不動")

        state.sites[0]?.due = 50
        XCTAssertFalse(MuseumTakeover.debt(state, today: day(1), days: days).canPay, "等著收的門票不算，要先收")
        MuseumIncome.collect(&state)
        XCTAssertTrue(MuseumTakeover.payDebt(&state, today: day(1), days: days))
        XCTAssertEqual(state.tickets, 40)
        XCTAssertEqual(state.paid, 1)
        XCTAssertEqual(MuseumTakeover.litPieces(state), [.sign])
        debt = MuseumTakeover.debt(state, today: day(1), days: days)
        XCTAssertEqual(debt.open, 0, "這週的還過了")
        XCTAssertEqual(debt.next, 50)
        XCTAssertEqual(debt.left, 570)
        XCTAssertFalse(debt.canPay, "門票夠也要等下週")
        XCTAssertFalse(MuseumTakeover.payDebt(&state, today: day(7), days: days))
        XCTAssertTrue(MuseumTakeover.debt(state, today: day(8), days: days).open == 1)
    }

    func testLatePaymentHasNoPenaltyAndCanCatchUp() {
        var state = fresh()
        state.tickets = 1000
        let late = MuseumTakeover.debt(state, today: day(40), days: days)
        XCTAssertEqual(late.week, 6)
        XCTAssertEqual(late.open, 6, "拖到第六週，六期都可以補")
        XCTAssertEqual(late.left, 600, "晚還不會變多")
        for count in 1...6 {
            XCTAssertTrue(MuseumTakeover.payDebt(&state, today: day(40), days: days), "第 \(count) 期")
        }
        XCTAssertEqual(state.tickets, 400)
        XCTAssertEqual(MuseumTakeover.litPieces(state), [.sign, .lamps, .booth, .windows, .wall, .roof])
        let done = MuseumTakeover.debt(state, today: day(400), days: days)
        XCTAssertTrue(done.isCleared)
        XCTAssertNil(done.next)
        XCTAssertNil(done.nextPiece)
        XCTAssertEqual(done.left, 0)
        XCTAssertEqual(done.open, 0)
        XCTAssertFalse(MuseumTakeover.payDebt(&state, today: day(400), days: days), "還完就沒得還")
        XCTAssertEqual(state.tickets, 400)
    }

    func testRefitsNeedClearedDebt() {
        var state = fresh()
        state.tickets = 5000
        state.paid = 5
        XCTAssertFalse(MuseumTakeover.refitsOpen(state))
        XCTAssertFalse(MuseumTakeover.refit(.carpet, state: &state), "欠款還完才有裝修")
        state.paid = 6
        XCTAssertTrue(MuseumTakeover.canRefit(.screen, state: state))
        XCTAssertTrue(MuseumTakeover.refit(.screen, state: &state))
        XCTAssertEqual(state.tickets, 4200)
        XCTAssertFalse(MuseumTakeover.refit(.screen, state: &state), "同一項只做一次")
        XCTAssertTrue(MuseumTakeover.refit(.carpet, state: &state))
        state.tickets = 399
        XCTAssertFalse(MuseumTakeover.refit(.lamp, state: &state), "差 1 張")
        XCTAssertEqual(state.refits, [.screen, .carpet], "照做的先後")
    }
}

final class MuseumSpecTests: XCTestCase {
    private func museum(_ kinds: [MuseumKind]) -> MuseumState {
        var state = fresh()
        state.halls = (kinds.count + 5) / 6
        state.sites = Array(repeating: nil, count: state.halls * 6)
        for (site, kind) in kinds.enumerated() {
            state.sites[site] = MuseumTank(kind: kind, hall: site / 6, fish: ["D04", "D01"])
        }
        return state
    }

    func testTitleSteps() {
        let none = MuseumIncome.spec(museum([.food, .food, .ride, .ride]))
        XCTAssertEqual(none.kind, .food, "一樣多拿排前面的")
        XCTAssertEqual(none.count, 2)
        XCTAssertFalse(none.hasTitle)
        XCTAssertEqual(none.moreForNext, 1)
        XCTAssertEqual(none.nextPercent, 10)

        XCTAssertEqual(MuseumIncome.spec(museum([.ride, .food, .ride, .ride])).percent, 10)
        XCTAssertEqual(MuseumIncome.spec(museum([.ride, .food, .ride, .ride])).kind, .ride)
        XCTAssertEqual(MuseumIncome.spec(museum(Array(repeating: .shop, count: 4))).percent, 15)
        let top = MuseumIncome.spec(museum(Array(repeating: .fun, count: 5)))
        XCTAssertEqual(top.percent, 20)
        XCTAssertNil(top.moreForNext, "5 個就是最高")
        XCTAssertNil(top.nextPercent)
        XCTAssertEqual(MuseumIncome.spec(museum(Array(repeating: .fun, count: 11))).percent, 20, "再多也是 20%")
        XCTAssertEqual(MuseumIncome.spec(MuseumState()).count, 1, "開局只有一缸海藻林")
    }

    func testSameKindCountsAcrossHalls() {
        // 淺海館 2 個岩礁，珊瑚館 1 個：全館一起算。
        let state = museum([.ride, .ride, .food, .food, .fun, .shop, .ride])
        XCTAssertEqual(MuseumIncome.tankCount(of: .ride, state: state), 3)
        XCTAssertEqual(MuseumIncome.spec(state).percent, 10)
    }

    func testExtrasGoToTheWholeMuseum() {
        var state = museum([.food, .food, .food])
        // 每缸海龜 9 + 孔雀魚 2 = 11，只有一種以上喜歡這裡的才加 25%：兩種都喜歡，14。
        XCTAssertEqual(MuseumIncome.popularities(state), [14, 14, 14, 0, 0, 0])
        var all = MuseumIncome.popularity(state)
        XCTAssertEqual(all.tanks, 42)
        XCTAssertEqual(all.specExtra, 4, "42 的一成四捨五入")
        XCTAssertEqual(all.refitExtra, 0)
        XCTAssertEqual(all.total, 46)

        state.paid = 6
        state.refits = [.carpet, .lamp]
        all = MuseumIncome.popularity(state)
        XCTAssertEqual(all.refitExtra, 4, "兩項裝修一成")
        XCTAssertEqual(all.total, 50)
        XCTAssertEqual(MuseumIncome.takings(state, guest: .date), MuseumTakings(base: 42, bonus: 0, extra: 8))

        // 招牌缸對上客人只多那一缸，稱號和裝修照沒加倍的算。
        state.star = 1
        XCTAssertEqual(MuseumIncome.takings(state, guest: .photo), MuseumTakings(base: 42, bonus: 14, extra: 8))
        MuseumRules.creditNoSpend(&state, today: day(1), days: days)
        XCTAssertEqual(MuseumIncome.settle(&state, today: day(2), days: days, guest: .photo), 64)
        XCTAssertEqual(state.extraDue, 8)
        XCTAssertEqual(state.due, 64)
        XCTAssertEqual(state.log.last?.tickets, 64)
        let before = state.tickets
        XCTAssertEqual(MuseumIncome.collect(&state), [14, 28, 14, 0, 0, 0], "稱號和裝修多的不在哪一缸裡")
        XCTAssertEqual(state.tickets, before + 64)
        XCTAssertEqual(state.extraDue, 0)
        XCTAssertEqual(state.due, 0)
    }

    func testClosedDayTakesNothing() {
        var state = museum([.food, .food, .food])
        state.tickets = 77
        let saved = state
        XCTAssertEqual(MuseumIncome.settle(&state, today: day(9), days: days), 0)
        XCTAssertEqual(state, saved, "沒記帳就休館，門票、材料、魚都不動")
    }
}

final class MuseumStarsTests: XCTestCase {
    func testStartsAtOneStar() throws {
        let state = fresh()
        XCTAssertEqual(MuseumTakeover.stars(state), 1)
        XCTAssertEqual(MuseumTakeover.topStars(), 5)
        let needs = try XCTUnwrap(MuseumTakeover.starNeeds(state))
        XCTAssertEqual(needs.next, 2)
        XCTAssertEqual(needs.items.map(\.key), [.tanks, .popularity, .paid])
        XCTAssertEqual(needs.items.map(\.have), [1, 5, 0])
        XCTAssertEqual(needs.items.map(\.need), [3, 20, 2])
        XCTAssertEqual(needs.items.map(\.short), [2, 15, 2])
        XCTAssertEqual(needs.items.map(\.isMet), [false, false, false])
    }

    func testEachStar() throws {
        var state = full(halls: 1)
        // 6 缸每缸 29，稱號 +20%：174 + 35 = 209。
        XCTAssertEqual(MuseumIncome.popularity(state).total, 209)
        XCTAssertEqual(MuseumTakeover.stars(state), 1, "欠款沒還就是 1 星")
        state.paid = 2
        XCTAssertEqual(MuseumTakeover.stars(state), 2)
        state.paid = 3
        XCTAssertEqual(MuseumTakeover.stars(state), 2)
        state.paid = 4
        XCTAssertEqual(MuseumTakeover.stars(state), 3)
        state.paid = 6
        XCTAssertEqual(MuseumTakeover.stars(state), 3, "4 星要 9 缸")
        var needs = try XCTUnwrap(MuseumTakeover.starNeeds(state))
        XCTAssertEqual(needs.next, 4)
        XCTAssertEqual(needs.items.map(\.isMet), [false, true, true])
        XCTAssertEqual(needs.items.first?.short, 3)

        state = full(halls: 2)
        state.paid = 6
        XCTAssertEqual(MuseumTakeover.stars(state), 4, "5 星要三項裝修")
        needs = try XCTUnwrap(MuseumTakeover.starNeeds(state))
        XCTAssertEqual(needs.next, 5)
        XCTAssertEqual(needs.items.map(\.key), [.tanks, .popularity, .paid, .refits])
        XCTAssertEqual(needs.items.last?.short, 3)
        state.refits = [.carpet, .lamp, .screen]
        XCTAssertEqual(MuseumTakeover.stars(state), 5)
        XCTAssertNil(MuseumTakeover.starNeeds(state), "最高了")
    }

    func testStarsGoOneAtATime() {
        // 12 缸、人氣很高、三項裝修，但欠款只還 3 期：卡在 2 星。
        var state = full(halls: 2)
        state.paid = 3
        state.refits = [.carpet, .lamp, .screen]
        XCTAssertEqual(MuseumTakeover.stars(state), 2)
    }

    func testCelebratesEachStarOnce() {
        var state = full(halls: 1)
        XCTAssertNil(MuseumTakeover.noteStars(&state))
        state.paid = 4
        XCTAssertEqual(MuseumTakeover.noteStars(&state), 3, "一次跳兩顆，說最新的那一顆")
        XCTAssertNil(MuseumTakeover.noteStars(&state))
        // 把魚收起來星等掉下去，再放回來不會再慶祝。
        state.sites[0]?.fish = []
        state.sites[1]?.fish = []
        state.sites[2]?.fish = []
        state.sites[3]?.fish = []
        XCTAssertEqual(MuseumTakeover.stars(state), 2)
        XCTAssertNil(MuseumTakeover.noteStars(&state))
        state = full(halls: 1)
        state.paid = 4
        state.starsSeen = 3
        XCTAssertNil(MuseumTakeover.noteStars(&state))
    }

    func testHallsOpenByStarsAndTickets() {
        // 珊瑚館：3 星加 300 張，不收材料。
        var state = full(halls: 1)
        state.paid = 4
        state.mats = MuseumMats()
        state.free = 0
        state.tickets = 299
        XCTAssertEqual(MuseumRules.nextHallPrice(state), MuseumPrice(materials: 0, tickets: 300))
        XCTAssertEqual(MuseumRules.nextHallStars(state), 3)
        XCTAssertFalse(MuseumRules.openHall(&state), "差 1 張")
        state.tickets = 300
        state.paid = 3
        XCTAssertFalse(MuseumRules.canOpenHall(state), "門票夠、星等不夠")
        XCTAssertFalse(MuseumRules.openHall(&state))
        XCTAssertEqual(state.tickets, 300)
        state.paid = 4
        XCTAssertTrue(MuseumRules.openHall(&state))
        XCTAssertEqual(state.tickets, 0)
        XCTAssertEqual(state.halls, 2)
        XCTAssertEqual(state.sites.count, 12)
        XCTAssertEqual(state.sites.suffix(6), [nil, nil, nil, nil, nil, nil], "新館的六個缸都是壞的")

        // 洄游館：4 星加 1000 張。3 星的時候門票再多也不行。
        state.tickets = 99_999
        XCTAssertEqual(MuseumRules.nextHallStars(state), 4)
        XCTAssertFalse(MuseumRules.openHall(&state))
        state = full(halls: 2)
        state.paid = 6
        state.tickets = 1000
        XCTAssertEqual(MuseumTakeover.stars(state), 4)
        XCTAssertTrue(MuseumRules.openHall(&state))
        XCTAssertEqual(state.halls, 3)
        XCTAssertEqual(state.tickets, 0)

        // 夜行館、深海館：5 星，4000 和 9000 張。
        state.tickets = 99_999
        XCTAssertEqual(MuseumRules.nextHallStars(state), 5)
        XCTAssertFalse(MuseumRules.openHall(&state), "4 星開不了夜行館")
        state.refits = [.carpet, .lamp, .screen]
        XCTAssertTrue(MuseumRules.openHall(&state))
        XCTAssertEqual(state.tickets, 95_999)
        XCTAssertEqual(MuseumRules.nextHallPrice(state)?.tickets, 9000)
        XCTAssertTrue(MuseumRules.openHall(&state))
        XCTAssertEqual(state.halls, 5)
        XCTAssertNil(MuseumRules.nextHallPrice(state))
        XCTAssertNil(MuseumRules.nextHallStars(state))
        XCTAssertFalse(MuseumRules.openHall(&state), "五個館都開了")
    }
}

final class MuseumAdoptTests: XCTestCase {
    /// 接手水族館之前那一版存的館：玩到第二館，有缸、有魚、有材料、有門票、有還沒收的。
    private let oldSave = """
    {"openedOn":"2026-11-20","mats":{"food":7,"ride":3,"fun":0,"shop":2},"free":4,"tickets":812,"halls":2,
    "sites":[{"kind":"food","hall":0,"level":2,"fish":["D04","D04","V01"],"hasShip":false,"decor":["G01"],"due":12},
    {"kind":"ride","hall":0,"level":1,"fish":["V03","D12"],"hasShip":true,"decor":[],"due":0},
    {"kind":"fun","hall":0,"level":0,"fish":["D11"],"hasShip":false,"decor":[],"due":3},
    {"kind":"food","hall":0,"level":0,"fish":["D01","D02"],"hasShip":false,"decor":[],"due":0},
    {"kind":"shop","hall":0,"level":0,"fish":[],"hasShip":false,"decor":[],"due":0},
    {"kind":"food","hall":0,"level":0,"fish":["D01"],"hasShip":false,"decor":[],"due":0},
    {"kind":"fun","hall":1,"level":0,"fish":["V02","D03"],"hasShip":false,"decor":[],"due":0},
    null,null,null,null,null],
    "store":["S02","D05"],"star":1,"today":{"day":"2026-12-26","credited":2,"noSpend":false},"lastDay":"2026-12-25",
    "lastReconcileWeek":"2026-12-21","closedMonths":["2026-11"],"decor":["G01"],"decorStock":{"G02":1},"freeShips":0,
    "gifted":["A"],"log":[{"day":"2026-12-25","mats":{"food":2,"ride":0,"fun":0,"shop":0},"free":0,"noSpend":false,
    "tickets":40}],"schemaVersion":1}
    """

    private func read() throws -> MuseumState {
        try JSONDecoder().decode(MuseumState.self, from: Data(oldSave.utf8))
    }

    func testOldSaveKeepsEverything() throws {
        let before = try read()
        XCTAssertNil(before.takeoverOn, "舊存檔還沒有接手日")
        XCTAssertEqual(before.schemaVersion, 1)

        var state = before
        MuseumTakeover.adopt(&state, on: "2026-12-27")
        XCTAssertEqual(state.mats, MuseumMats(food: 7, ride: 3, fun: 0, shop: 2), "材料都在")
        XCTAssertEqual(state.free, 4)
        XCTAssertEqual(state.tickets, 812, "門票都在")
        XCTAssertEqual(state.due, 15, "還沒收的也在")
        XCTAssertEqual(state.halls, 2, "開過的館照樣開著")
        XCTAssertEqual(state.sites, before.sites, "缸和魚一條都不少")
        XCTAssertEqual(state.tankCount, 7, "蓋過的缸就是修好的缸")
        XCTAssertEqual(state.store, ["S02", "D05"])
        XCTAssertEqual(state.star, 1)
        XCTAssertEqual(state.today, before.today)
        XCTAssertEqual(state.lastDay, "2026-12-25")
        XCTAssertEqual(state.decorStock, ["G02": 1])
        XCTAssertEqual(state.gifted, ["A"])
        XCTAssertEqual(state.log, before.log)
        XCTAssertEqual(state.openedOn, "2026-11-20")

        XCTAssertEqual(state.takeoverOn, "2026-12-27", "欠款從更新後這一天起算")
        XCTAssertEqual(state.paid, 0)
        XCTAssertEqual(state.refits, [])
        XCTAssertTrue(state.isVeteran)
        XCTAssertEqual(state.schemaVersion, 2)
        XCTAssertEqual(MuseumTakeover.intro(state), .veteranNote, "舊玩家看說明，不看信")
    }

    func testOldPlayerStartsDebtAtWeekOne() throws {
        var state = try read()
        MuseumTakeover.adopt(&state, on: "2026-12-27")
        let debt = MuseumTakeover.debt(state, today: "2026-12-27", days: days)
        XCTAssertEqual(debt.week, 1, "不管以前玩了多久，從第一期開始")
        XCTAssertEqual(debt.open, 1)
        XCTAssertEqual(debt.left, 600)
        XCTAssertTrue(debt.canPay, "手上的門票夠就能馬上還")
        XCTAssertEqual(MuseumTakeover.debt(state, today: "2027-01-03", days: days).open, 2)
    }

    func testOldPlayerStarsFollowCurrentStateAndHallsStayOpen() throws {
        var state = try read()
        MuseumTakeover.adopt(&state, on: "2026-12-27")
        XCTAssertEqual(MuseumTakeover.stars(state), 1, "欠款還沒還，照規則就是 1 星")
        XCTAssertEqual(state.starsSeen, 1)
        XCTAssertEqual(state.halls, 2, "星等不到 3 也不會把珊瑚館關掉")
        XCTAssertNotNil(MuseumRules.buildPrice(at: 7, state: state), "珊瑚館壞掉的缸照樣可以修")
        XCTAssertTrue(MuseumRules.build(.food, at: 7, state: &state))
        XCTAssertNil(MuseumTakeover.noteStars(&state))
        // 還了兩期就升 2 星，這時才慶祝。
        XCTAssertTrue(MuseumTakeover.payDebt(&state, today: "2026-12-27", days: days))
        XCTAssertTrue(MuseumTakeover.payDebt(&state, today: "2027-01-03", days: days))
        XCTAssertEqual(MuseumTakeover.noteStars(&state), 2)
        XCTAssertEqual(MuseumRules.nextHallStars(state), 4, "下一個要開的是洄游館")
    }

    func testAdoptRunsOnce() throws {
        var state = try read()
        MuseumTakeover.adopt(&state, on: "2026-12-27")
        let saved = state
        MuseumTakeover.adopt(&state, on: "2027-02-01")
        XCTAssertEqual(state, saved, "補過就不再動，接手日不會一直往後")
        let again = try JSONDecoder().decode(MuseumState.self, from: JSONEncoder().encode(state))
        XCTAssertEqual(again, saved, "存了再讀一樣")
        XCTAssertEqual(
            MuseumUpgrade.museum(again, from: AquariumState(), on: "2027-02-01"), saved, "每次打開 app 走的那條路也一樣"
        )
    }

    func testUpgradePathAdoptsOldMuseum() throws {
        var aquarium = AquariumState()
        aquarium.museum = try read()
        let state = MuseumUpgrade.museum(aquarium.museum, from: aquarium, on: "2026-12-27")
        XCTAssertEqual(state.takeoverOn, "2026-12-27")
        XCTAssertTrue(state.isVeteran)
        XCTAssertEqual(state.tickets, 812)
    }

    func testNewPlayerSeesTheLetterOnce() {
        var state = fresh()
        XCTAssertEqual(state.takeoverOn, firstDay, "新玩家接手那天就是開館那天")
        XCTAssertFalse(state.isVeteran)
        XCTAssertEqual(MuseumTakeover.intro(state), .letter)
        XCTAssertTrue(MuseumTakeover.markIntroSeen(&state))
        XCTAssertNil(MuseumTakeover.intro(state))
        XCTAssertFalse(MuseumTakeover.markIntroSeen(&state))
        let saved = state
        MuseumTakeover.adopt(&state, on: "2027-01-05")
        XCTAssertEqual(state, saved)
    }

    func testFreshStateWithoutADayGetsOneOnFirstOpen() {
        var state = MuseumState()
        XCTAssertNil(state.takeoverOn)
        MuseumTakeover.adopt(&state, on: firstDay)
        XCTAssertEqual(state.takeoverOn, firstDay)
        XCTAssertFalse(state.isVeteran, "不是舊存檔就不是舊玩家")
    }

    func testPlayerFromTheOldAquariumGetsTheLetter() {
        var old = AquariumState()
        old.startedOn = "2026-10-01"
        old.pearlsEarned = 12
        let state = MuseumUpgrade.museum(nil, from: old, on: firstDay)
        XCTAssertEqual(state.takeoverOn, firstDay)
        XCTAssertEqual(MuseumTakeover.intro(state), .letter, "從更早的水族館換過來的人，館是新的，照樣看信")
        XCTAssertEqual(state.tickets, 32)
    }

    func testBrokenTakeoverFieldsOnlyLoseThemselves() throws {
        let state = try JSONDecoder().decode(MuseumState.self, from: Data("""
        {"tickets":50,"takeoverOn":"壞了","paid":99,"refits":["lamp","未來的裝修","lamp",3,"carpet"],"extraDue":-4,
        "isVeteran":"x","introSeen":true,"starsSeen":40,"schemaVersion":2}
        """.utf8))
        XCTAssertEqual(state.tickets, 50)
        XCTAssertNil(state.takeoverOn)
        XCTAssertEqual(state.paid, 6, "最多六期")
        XCTAssertEqual(state.refits, [.lamp, .carpet], "不認得的、重複的丟掉")
        XCTAssertEqual(state.extraDue, 0)
        XCTAssertFalse(state.isVeteran)
        XCTAssertTrue(state.introSeen)
        XCTAssertEqual(state.starsSeen, 5)
    }
}
