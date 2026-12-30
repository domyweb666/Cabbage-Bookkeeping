@testable import FinanceCore
import XCTest

// 空地：三選一、改蓋、補貨和上限、有貨沒貨、休館不耗貨、升級、休息區、下一樣、舊存檔。
// 兩個館以內的數字另外由 MuseumGoldenTests 跟試玩版逐步比對。

private let days = Days.taipei
private let firstDay = "2026-12-30"
private let nextDay = "2026-12-31"

/// 淺海館 count 個海藻林，每缸一隻海龜一條孔雀魚（人氣 14）。3 缸賣 46 張，6 缸賣 101 張。
private func turtles(_ count: Int) -> MuseumState {
    var state = MuseumState(openedOn: firstDay)
    for site in 0..<count {
        state.sites[site] = MuseumTank(kind: .food, hall: 0, fish: ["D04", "D01"])
    }
    return state
}

/// 6 缸、開了兩個館（第二館的缸都還沒修），有兩塊空地。
private func twoHalls() -> MuseumState {
    var state = turtles(6)
    state.halls = 2
    state.sites += Array(repeating: nil, count: 6)
    return state
}

/// 那一天有開館，過到隔天。
private func closeDay(_ state: inout MuseumState) -> MuseumBill? {
    state.today = MuseumDay(day: firstDay, noSpend: true)
    return MuseumIncome.settleBill(&state, today: nextDay, days: days, guest: .date)
}

final class MuseumLotTests: XCTestCase {
    // MARK: 三選一

    func testLotsOpenWhenCostsStart() {
        var state = turtles(2)
        state.tickets = 500
        XCTAssertFalse(MuseumRules.lotsAreOpen(state))
        XCTAssertFalse(MuseumRules.canBuildLot(at: 0, state: state))
        XCTAssertFalse(MuseumRules.buildLot(.gift, at: 0, state: &state), "兩個缸還不能蓋")
        XCTAssertNil(MuseumGoal.nextLot(state))

        state = turtles(3)
        state.tickets = 500
        XCTAssertTrue(MuseumRules.lotsAreOpen(state))
        XCTAssertTrue(MuseumRules.canBuildLot(at: 0, state: state))
        XCTAssertFalse(MuseumRules.canBuildLot(at: 1, state: state), "第二館還沒開")
        XCTAssertFalse(MuseumRules.buildLot(.gift, at: 1, state: &state))
        XCTAssertFalse(MuseumRules.buildLot(.gift, at: -1, state: &state))
    }

    func testOneLotTakesOneKind() {
        var state = turtles(3)
        state.tickets = 100
        state.mats = MuseumMats(food: 1, shop: 2)
        XCTAssertEqual(MuseumRules.lotBuildPrice(at: 0, state: state), MuseumPrice(materials: 4, tickets: 60))
        XCTAssertTrue(MuseumRules.buildLot(.gift, at: 0, state: &state))
        XCTAssertEqual(state.lot(at: 0), MuseumLot(kind: .gift, level: 1, stock: 0), "蓋好是 1 級，還沒有貨")
        XCTAssertEqual(state.tickets, 40)
        XCTAssertEqual(state.mats, MuseumMats(), "材料哪一種都收，先拿手上最多的")
        XCTAssertEqual(state.free, 5, "不夠的一份用自選")

        state.tickets = 500
        XCTAssertNil(MuseumRules.lotBuildPrice(at: 0, state: state))
        XCTAssertFalse(MuseumRules.buildLot(.snack, at: 0, state: &state), "一塊地只能蓋一樣")
        XCTAssertEqual(state.lot(at: 0)?.kind, .gift)
        XCTAssertEqual(state.tickets, 500)
    }

    func testCannotBuildWithoutEnough() {
        var state = turtles(3)
        state.tickets = 59
        XCTAssertFalse(MuseumRules.buildLot(.lounge, at: 0, state: &state), "門票差 1 張")
        state.tickets = 60
        state.free = 3
        XCTAssertFalse(MuseumRules.buildLot(.lounge, at: 0, state: &state), "材料差 1 份")
        XCTAssertEqual(state.tickets, 60)
        XCTAssertEqual(state.free, 3)
        XCTAssertNil(state.lot(at: 0))
    }

    // MARK: 改蓋

    func testChangeKeepsLevelAndReturnsStock() {
        var state = turtles(3)
        state.tickets = 100
        state.free = 0
        state.lots[0] = MuseumLot(kind: .gift, level: 2, stock: 3)
        XCTAssertEqual(MuseumRules.lotChangeTickets(at: 0, state: state), 30, "蓋的時候 60 張，改蓋付一半")
        XCTAssertFalse(MuseumRules.changeLot(to: .gift, at: 0, state: &state), "同一種不用改")
        XCTAssertEqual(MuseumRules.lotRefund(at: 0, state: state), 3)

        XCTAssertTrue(MuseumRules.changeLot(to: .snack, at: 0, state: &state))
        XCTAssertEqual(state.lot(at: 0), MuseumLot(kind: .snack, level: 2, stock: 0), "等級留著，新的店從沒貨開始")
        XCTAssertEqual(state.tickets, 70)
        XCTAssertEqual(state.mats, MuseumMats(shop: 3), "剩的 3 天份貝殼退回來")
        XCTAssertEqual(state.free, 0, "改蓋不收材料")

        // 小吃部 2 級一份海藻開 3 天：剩 4 天份算 2 份，不滿一份的也退。
        state.lots[0]?.stock = 4
        XCTAssertEqual(MuseumRules.lotRefund(at: 0, state: state), 2)
        XCTAssertTrue(MuseumRules.changeLot(to: .lounge, at: 0, state: &state))
        XCTAssertEqual(state.lot(at: 0), MuseumLot(kind: .lounge, level: 2, stock: 0))
        XCTAssertEqual(state.mats, MuseumMats(food: 2, shop: 3))
        XCTAssertEqual(state.tickets, 40)

        state.tickets = 29
        XCTAssertFalse(MuseumRules.canChangeLot(to: .gift, at: 0, state: state))
        XCTAssertFalse(MuseumRules.changeLot(to: .gift, at: 0, state: &state), "門票不夠就不動")
        XCTAssertEqual(state.lot(at: 0)?.kind, .lounge)
        XCTAssertEqual(state.tickets, 29)
        XCTAssertNil(MuseumRules.lotChangeTickets(at: 1, state: state), "沒蓋的地沒有改蓋")
    }

    // MARK: 補貨

    func testRestockUsesOwnMaterialThenFreeUpToTheCap() {
        var state = turtles(3)
        state.lots[0] = MuseumLot(kind: .gift)
        state.mats = MuseumMats(food: 9, shop: 2)
        XCTAssertEqual(MuseumRules.restockRoom(at: 0, state: state), 6)
        XCTAssertEqual(MuseumRules.restockable(at: 0, state: state), 6, "貝殼 2 份加自選 6 份，放得下 6 份")
        XCTAssertEqual(MuseumRules.restock(at: 0, items: 10, state: &state), 6, "最多放到滿")
        XCTAssertEqual(state.lot(at: 0)?.stock, 6)
        XCTAssertEqual(state.mats, MuseumMats(food: 9), "先用貝殼，海藻不能當紀念品")
        XCTAssertEqual(state.free, 2, "貝殼不夠的用自選")
        XCTAssertEqual(MuseumRules.restock(at: 0, state: &state), 0, "滿了")
        XCTAssertEqual(state.free, 2)
    }

    func testSnackBarStocksInDays() {
        var state = turtles(3)
        state.lots[0] = MuseumLot(kind: .snack)
        state.mats = MuseumMats(food: 1, shop: 7)
        state.free = 2
        XCTAssertEqual(MuseumRules.restockRoom(at: 0, state: state), 4, "1 級放 8 天份，一份開 2 天")
        XCTAssertEqual(MuseumRules.restock(at: 0, state: &state), 1)
        XCTAssertEqual(state.lot(at: 0)?.stock, 2)
        XCTAssertEqual(state.mats.food, 0)
        XCTAssertEqual(MuseumRules.restock(at: 0, items: 5, state: &state), 2, "只剩 2 份自選")
        XCTAssertEqual(state.lot(at: 0)?.stock, 6)
        XCTAssertEqual(state.free, 0)
        XCTAssertEqual(state.mats.shop, 7, "貝殼不能當點心")
        XCTAssertEqual(MuseumRules.restockRoom(at: 0, state: state), 1)
        XCTAssertEqual(MuseumRules.restockable(at: 0, state: state), 0, "沒材料了")
        XCTAssertEqual(MuseumRules.restock(at: 0, state: &state), 0)
    }

    func testLoungeAndEmptyLotTakeNoStock() {
        var state = turtles(3)
        state.mats = MuseumMats(food: 5, shop: 5)
        XCTAssertEqual(MuseumRules.restock(at: 0, state: &state), 0, "還沒蓋")
        state.lots[0] = MuseumLot(kind: .lounge)
        XCTAssertEqual(MuseumRules.restockRoom(at: 0, state: state), 0)
        XCTAssertEqual(MuseumRules.restock(at: 0, state: &state), 0)
        XCTAssertEqual(MuseumRules.restock(at: 7, state: &state), 0)
        XCTAssertEqual(state.mats, MuseumMats(food: 5, shop: 5))
    }

    // MARK: 有貨沒貨、休館

    func testStockedShopSellsAndUsesOneDay() throws {
        var state = turtles(3)
        state.tickets = 77
        state.lots[0] = MuseumLot(kind: .gift, level: 1, stock: 2)
        XCTAssertEqual(MuseumIncome.bill(state, guest: .date).lots, [3], "46 張門票的 6%")
        let bill = try XCTUnwrap(closeDay(&state))
        XCTAssertEqual(bill.tickets, 46)
        XCTAssertEqual(bill.lots, [3])
        XCTAssertEqual(bill.shop, 3)
        XCTAssertEqual(bill.gross, 49)
        XCTAssertEqual(bill.feed, 6)
        XCTAssertEqual(bill.power, 1)
        XCTAssertEqual(bill.net, 42)
        XCTAssertEqual(state.lot(at: 0)?.stock, 1, "用掉一天份")
        XCTAssertEqual(state.due, 42, "店賣的跟門票一起等著收")
        XCTAssertEqual(state.tickets, 77)
        XCTAssertEqual(state.log.last?.gross, 49)
        XCTAssertEqual(state.log.last?.shop, 3)
        XCTAssertEqual(state.log.last?.tickets, 42)
    }

    func testEmptyShopSellsNothingAndCostsNothing() throws {
        var plain = turtles(3)
        let before = try XCTUnwrap(closeDay(&plain))
        XCTAssertEqual(before.lots, [0])
        XCTAssertEqual(before.gross, 46)
        XCTAssertEqual(before.net, 39, "沒蓋的人跟第一段一樣")

        var state = turtles(3)
        state.tickets = 77
        state.lots[0] = MuseumLot(kind: .snack, level: 3, stock: 0)
        let bill = try XCTUnwrap(closeDay(&state))
        XCTAssertEqual(bill.lots, [0])
        XCTAssertEqual(bill.net, before.net, "沒貨只是沒有這一筆，不罰")
        XCTAssertEqual(state.lot(at: 0)?.stock, 0)
        XCTAssertEqual(state.tickets, 77)
        XCTAssertEqual(state.log.last?.shop, 0)
    }

    func testClosedDaysKeepTheStock() {
        var state = turtles(3)
        state.lots[0] = MuseumLot(kind: .gift, level: 1, stock: 2)
        // 那天沒記帳：休館。
        state.today = MuseumDay(day: firstDay)
        XCTAssertNil(MuseumIncome.settleBill(&state, today: nextDay, days: days, guest: .date))
        XCTAssertEqual(state.lot(at: 0)?.stock, 2, "休館不耗貨")
        XCTAssertEqual(state.due, 0)
        // 隔了很多天才回來，貨還在。
        XCTAssertNil(MuseumIncome.settleBill(&state, today: "2027-03-01", days: days, guest: .date))
        XCTAssertEqual(state.lot(at: 0)?.stock, 2, "貨不會壞")
    }

    func testCostsStillStopAtZeroWithAShop() throws {
        // 一缸兩條小魚（人氣 5），深海館兩個加到最大的空缸：水電比賣的多。
        var state = MuseumState(openedOn: firstDay)
        state.halls = 5
        state.sites = Array(repeating: nil, count: 30)
        state.sites[0] = MuseumTank(kind: .food, hall: 0, fish: ["D01", "D02"])
        for site in [24, 25] {
            var tank = MuseumTank(kind: .ride, hall: 4)
            tank.level = 2
            state.sites[site] = tank
        }
        state.tickets = 50
        state.lots[0] = MuseumLot(kind: .gift, level: 3, stock: 1)
        let bill = try XCTUnwrap(closeDay(&state))
        XCTAssertEqual(bill.net, 0)
        XCTAssertEqual(bill.costs, bill.gross, "只扣到那天賣的為止")
        XCTAssertGreaterThan(bill.waived, 0)
        XCTAssertEqual(state.tickets, 50, "存起來的不動")
        XCTAssertEqual(state.due, 0)
    }

    // MARK: 升級

    func testGiftShopSellsMoreEachLevel() {
        var state = turtles(3)
        state.tickets = 1000
        state.free = 20
        state.lots[0] = MuseumLot(kind: .gift)
        let sales = (1...3).map { MuseumIncome.lotSale(of: .gift, level: $0, tickets: 200, state: state) }
        XCTAssertEqual(sales, [12, 16, 20])
        XCTAssertEqual(MuseumRules.lotUpgradePrice(at: 0, state: state), MuseumPrice(materials: 4, tickets: 100))
        XCTAssertTrue(MuseumRules.upgradeLot(at: 0, state: &state))
        XCTAssertEqual(state.tickets, 900)
        XCTAssertEqual(state.free, 16)
        XCTAssertEqual(MuseumRules.lotUpgradePrice(at: 0, state: state), MuseumPrice(materials: 6, tickets: 250))
        XCTAssertTrue(MuseumRules.upgradeLot(at: 0, state: &state))
        XCTAssertEqual(state.lot(at: 0)?.level, 3)
        XCTAssertEqual(state.tickets, 650)
        XCTAssertEqual(state.free, 10)
        XCTAssertNil(MuseumRules.lotUpgradePrice(at: 0, state: state), "3 級最高")
        XCTAssertFalse(MuseumRules.upgradeLot(at: 0, state: &state))
        XCTAssertEqual(MuseumRules.restockRoom(at: 0, state: state), 6, "紀念品店升級不會放得更多")
    }

    func testSnackBarLastsLongerEachLevel() {
        let params = MuseumParams.standard
        XCTAssertEqual((1...3).map { params.shopDays(of: .snack, level: $0) }, [2, 3, 4])
        XCTAssertEqual((1...3).map { params.shopRoom(of: .snack, level: $0) }, [8, 12, 16])
        XCTAssertEqual((1...3).map { params.shopPercent(of: .snack, level: $0) }, [4, 4, 4], "每天賣的不變")
        XCTAssertEqual((1...3).map { params.shopDays(of: .gift, level: $0) }, [1, 1, 1])

        var state = turtles(3)
        state.mats = MuseumMats(food: 9)
        state.lots[0] = MuseumLot(kind: .snack, level: 3, stock: 0)
        XCTAssertEqual(MuseumRules.restock(at: 0, items: 9, state: &state), 4, "還是放 4 份")
        XCTAssertEqual(state.lot(at: 0)?.stock, 16, "3 級一份開 4 天")
        XCTAssertFalse(MuseumRules.upgradeLot(at: 0, state: &state))
    }

    func testUpgradeNeedsEnough() {
        var state = turtles(3)
        state.lots[0] = MuseumLot(kind: .lounge)
        state.tickets = 99
        XCTAssertFalse(MuseumRules.canUpgradeLot(at: 0, state: state))
        XCTAssertFalse(MuseumRules.upgradeLot(at: 0, state: &state))
        state.tickets = 100
        state.free = 3
        XCTAssertFalse(MuseumRules.upgradeLot(at: 0, state: &state), "材料差 1 份")
        state.mats = MuseumMats(ride: 1)
        XCTAssertTrue(MuseumRules.upgradeLot(at: 0, state: &state))
        XCTAssertEqual(state.lot(at: 0)?.level, 2)
        XCTAssertFalse(MuseumRules.upgradeLot(at: 1, state: &state), "沒蓋的地不能升")
    }

    func testLaterHallsCostMore() {
        var state = turtles(3)
        state.halls = 5
        XCTAssertEqual(state.lots.count, 5, "每間館一塊空地")
        let build = (0..<5).map { MuseumRules.lotBuildPrice(at: $0, state: state)?.tickets }
        XCTAssertEqual(build, [60, 200, 400, 800, 1500])
        XCTAssertNil(MuseumRules.lotBuildPrice(at: 5, state: state))
        state.lots[4] = MuseumLot(kind: .gift, level: 2)
        XCTAssertEqual(MuseumRules.lotUpgradePrice(at: 4, state: state), MuseumPrice(materials: 10, tickets: 4500))
        XCTAssertEqual(MuseumRules.lotChangeTickets(at: 4, state: state), 750)
    }

    // MARK: 休息區

    func testLoungeEarnsALittleOnItsOwn() throws {
        var state = twoHalls()
        XCTAssertEqual(state.lots.count, 2)
        state.lots[0] = MuseumLot(kind: .lounge)
        XCTAssertEqual(MuseumIncome.bill(state, guest: .date).tickets, 101)
        XCTAssertEqual(MuseumIncome.bill(state, guest: .date).lots, [1, 0], "沒有店也多 1%")
        state.lots[0]?.level = 3
        XCTAssertEqual(MuseumIncome.bill(state, guest: .date).lots, [3, 0])
        let bill = try XCTUnwrap(closeDay(&state))
        XCTAssertEqual(bill.shop, 3)
        XCTAssertEqual(state.lot(at: 0)?.stock, 0, "休息區不用貨")
    }

    func testLoungeMakesEveryShopSellMore() {
        var state = twoHalls()
        state.lots[1] = MuseumLot(kind: .gift, level: 1, stock: 1)
        XCTAssertEqual(MuseumIncome.loungeBoost(state), 0)
        XCTAssertEqual(MuseumIncome.bill(state, guest: .date).lots, [0, 6])
        state.lots[0] = MuseumLot(kind: .lounge, level: 3)
        XCTAssertEqual(MuseumIncome.loungeBoost(state), 15)
        XCTAssertEqual(MuseumIncome.bill(state, guest: .date).lots, [3, 7], "店多賣 15%")
        state.lots[1]?.stock = 0
        XCTAssertEqual(MuseumIncome.bill(state, guest: .date).lots, [3, 0], "店沒貨，休息區自己的還在")

        state.halls = 3
        state.lots[2] = MuseumLot(kind: .lounge, level: 1)
        XCTAssertEqual(MuseumIncome.loungeBoost(state), 20, "兩間休息區加起來")
    }

    // MARK: 一份貨換幾張門票

    func testTicketsPerItem() {
        var state = twoHalls()
        XCTAssertEqual(MuseumIncome.ticketsPerItem(at: 0, state: state, guest: .date), 0, "還沒蓋")
        state.lots[0] = MuseumLot(kind: .gift)
        XCTAssertEqual(MuseumIncome.ticketsPerItem(at: 0, state: state, guest: .date), 6, "一份貝殼開 1 天，多賣 6 張")
        state.lots[0] = MuseumLot(kind: .snack)
        XCTAssertEqual(MuseumIncome.ticketsPerItem(at: 0, state: state, guest: .date), 8, "一份海藻開 2 天，一天 4 張")
        state.lots[0] = MuseumLot(kind: .snack, level: 3)
        XCTAssertEqual(MuseumIncome.ticketsPerItem(at: 0, state: state, guest: .date), 16)
        state.lots[0] = MuseumLot(kind: .lounge)
        XCTAssertEqual(MuseumIncome.ticketsPerItem(at: 0, state: state, guest: .date), 0)
    }

    // MARK: 下一樣

    func testEmptyLotComesFirst() throws {
        var state = turtles(2)
        guard case let .facility(early)? = MuseumGoal.nextSide(state) else { return XCTFail("還不能蓋空地，先提設施") }
        XCTAssertEqual(early.facility, .booth)

        state = turtles(3)
        guard case let .lot(goal)? = MuseumGoal.nextSide(state) else { return XCTFail("有空地沒蓋要先提") }
        XCTAssertEqual(goal.hall, 0)
        XCTAssertNil(goal.kind, "還沒蓋，哪一種由玩家選")
        XCTAssertEqual(goal.level, 1)
        XCTAssertEqual(goal.price, MuseumPrice(materials: 4, tickets: 60))
        XCTAssertEqual(goal.tickets, 20)
        XCTAssertEqual(goal.shortTickets, 40)
        XCTAssertEqual(goal.shortMaterials, 0)
        XCTAssertFalse(goal.isReady)
        XCTAssertEqual(MuseumGoal.nextSide(state)?.shortTickets, 40)
        XCTAssertEqual(MuseumGoal.nextFacility(state)?.facility, .filter, "只問設施的那一個沒變")
    }

    func testThenTheCheapestUpgrade() throws {
        var state = turtles(3)
        state.lots[0] = MuseumLot(kind: .gift)
        guard case let .facility(first)? = MuseumGoal.nextSide(state) else { return XCTFail("過濾機房 60 張最便宜") }
        XCTAssertEqual(first.facility, .filter)

        state.filterLevel = 1
        guard case let .lot(goal)? = MuseumGoal.nextSide(state) else { return XCTFail("店升級 100 張比售票亭 120 張便宜") }
        XCTAssertEqual(goal.hall, 0)
        XCTAssertEqual(goal.kind, .gift)
        XCTAssertEqual(goal.level, 2)
        XCTAssertEqual(goal.price, MuseumPrice(materials: 4, tickets: 100))

        state.lots[0]?.level = 2
        guard case let .facility(next)? = MuseumGoal.nextSide(state) else { return XCTFail("售票亭 120 張比 250 張便宜") }
        XCTAssertEqual(next.facility, .booth)

        state.boothLevel = 3
        state.filterLevel = 3
        guard case .lot? = MuseumGoal.nextSide(state) else { return XCTFail("設施滿了還有店可以升") }
        state.lots[0]?.level = 3
        XCTAssertNil(MuseumGoal.nextSide(state), "都做完了")
        XCTAssertNil(MuseumGoal.nextLot(state))
    }

    func testNewHallBringsANewEmptyLot() {
        var state = turtles(3)
        state.lots[0] = MuseumLot(kind: .snack, level: 3)
        state.boothLevel = 3
        state.filterLevel = 3
        XCTAssertNil(MuseumGoal.nextSide(state))
        state.halls = 2
        guard case let .lot(goal)? = MuseumGoal.nextSide(state) else { return XCTFail("新館的空地") }
        XCTAssertEqual(goal.hall, 1)
        XCTAssertNil(goal.kind)
        XCTAssertEqual(goal.price.tickets, 200)
    }

    // MARK: 存檔

    func testSaveKeepsLots() throws {
        var state = twoHalls()
        state.lots[0] = MuseumLot(kind: .snack, level: 2, stock: 7)
        state.lots[1] = MuseumLot(kind: .lounge, level: 3)
        _ = closeDay(&state)
        let read = try JSONDecoder().decode(MuseumState.self, from: JSONEncoder().encode(state))
        XCTAssertEqual(read, state)
        XCTAssertEqual(read.lot(at: 0), MuseumLot(kind: .snack, level: 2, stock: 6))
        XCTAssertEqual(read.log.last?.shop, state.log.last?.shop)
    }

    func testOldSaveHasEmptyLots() throws {
        var state = twoHalls()
        state.tickets = 345
        state.boothLevel = 2
        _ = closeDay(&state)
        let data = try JSONEncoder().encode(state)
        var json = try XCTUnwrap(JSONSerialization.jsonObject(with: data) as? [String: Any])
        XCTAssertNotNil(json.removeValue(forKey: "lots"))
        let read = try JSONDecoder().decode(MuseumState.self, from: JSONSerialization.data(withJSONObject: json))
        XCTAssertEqual(read, state, "少了這一欄就是都還沒蓋，其他都在")
        XCTAssertEqual(read.lots, [nil, nil])
        XCTAssertEqual(read.schemaVersion, MuseumState.currentSchema, "不用換版本號")
        XCTAssertEqual(read.tickets, 345)
        XCTAssertEqual(read.boothLevel, 2)
    }

    func testBrokenLotsAreRepaired() throws {
        let json = """
        {"tickets":77,"halls":3,
        "lots":[{"kind":"gift","level":9,"stock":99},{"kind":"tea","level":1,"stock":2},{"kind":"lounge","level":0,"stock":5},
        {"kind":"snack"}],
        "log":[{"day":"2026-12-24","tickets":9,"gross":12,"power":3},{"day":"2026-12-25","tickets":9,"gross":12,"shop":4,"power":3}]}
        """
        let read = try JSONDecoder().decode(MuseumState.self, from: Data(json.utf8))
        XCTAssertEqual(read.tickets, 77)
        XCTAssertEqual(read.lots, [
            MuseumLot(kind: .gift, level: 3, stock: 6), nil, MuseumLot(kind: .lounge, level: 1, stock: 0),
        ], "等級和貨夾在範圍裡，不認得的當還沒蓋，多出來的丟掉")
        XCTAssertEqual(read.log.map(\.shop), [0, 4], "舊紀錄沒有店賣的")

        let short = try JSONDecoder().decode(MuseumState.self, from: Data(#"{"halls":2,"lots":"壞了"}"#.utf8))
        XCTAssertEqual(short.lots, [nil, nil])
    }
}
