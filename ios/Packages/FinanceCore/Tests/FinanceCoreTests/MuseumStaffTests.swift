@testable import FinanceCore
import XCTest

// 員工：請人、培訓、請走、薪水、四種員工各自的效果、下一樣、舊存檔。
// 兩個館以內的數字另外由 MuseumGoldenTests 跟試玩版逐步比對；這裡測試玩版走不到的
// （門票不夠付薪水、售票員代收、沉船對上約會的人、存檔）。

private let days = Days.taipei
private let firstDay = "2026-12-30"
private let nextDay = "2026-12-31"

/// 6 缸海藻林（每缸一隻海龜一條孔雀魚，人氣 14）、開了兩個館，第二館的缸都還沒修。
/// 門票 101 張（84 加兩成稱號），飼料 12 張、水電 2 張。
private func twoHalls() -> MuseumState {
    var state = MuseumState(openedOn: firstDay)
    for site in 0..<6 {
        state.sites[site] = MuseumTank(kind: .food, hall: 0, fish: ["D04", "D01"])
    }
    state.halls = 2
    state.sites += Array(repeating: nil, count: 6)
    return state
}

/// 一缸兩條小魚（人氣 5），珊瑚館和深海館各一個加到最大的空缸：水電 23 張，比賣的多。
private func poor() -> MuseumState {
    var state = MuseumState(openedOn: firstDay)
    state.halls = 5
    state.sites = Array(repeating: nil, count: 30)
    state.sites[0] = MuseumTank(kind: .food, hall: 0, fish: ["D01", "D02"])
    for (site, hall) in [(6, 1), (24, 4)] {
        var tank = MuseumTank(kind: .ride, hall: hall)
        tank.level = 2
        state.sites[site] = tank
    }
    return state
}

private func working(_ level: Int) -> MuseumStaff { MuseumStaff(level: level, isHired: true) }

/// 四位都在職，都是這一級。
private func fullCrew(_ level: Int) -> MuseumCrew {
    var crew = MuseumCrew()
    for kind in MuseumStaffKind.allCases {
        crew[kind] = working(level)
    }
    return crew
}

/// 那一天有開館，過到隔天。
private func closeDay(_ state: inout MuseumState, guest: MuseumGuest = .date) -> MuseumBill? {
    state.today = MuseumDay(day: firstDay, noSpend: true)
    return MuseumIncome.settleBill(&state, today: nextDay, days: days, guest: guest)
}

final class MuseumStaffTests: XCTestCase {
    // MARK: 請人、培訓、請走

    func testStaffOpensAtTheSecondHall() {
        var state = twoHalls()
        state.halls = 1
        state.sites = Array(state.sites.prefix(6))
        state.tickets = 5000
        XCTAssertFalse(MuseumRules.staffIsOpen(state))
        for kind in MuseumStaffKind.allCases {
            XCTAssertNil(MuseumRules.hirePrice(kind, state: state))
            XCTAssertFalse(MuseumRules.hire(kind, state: &state))
        }
        XCTAssertNil(MuseumGoal.nextStaff(state))
        XCTAssertEqual(state.tickets, 5000)
        XCTAssertEqual(state.staff, MuseumCrew())

        let open = twoHalls()
        XCTAssertTrue(MuseumRules.staffIsOpen(open))
        XCTAssertEqual(
            MuseumStaffKind.allCases.map { MuseumRules.hirePrice($0, state: open)?.tickets },
            [150, 120, 200, 100]
        )
        XCTAssertEqual(MuseumRules.hirePrice(.clerk, state: open)?.materials, 0, "請人不收材料")
    }

    func testHireThenTrainToTheTop() {
        var state = twoHalls()
        state.tickets = 149
        state.sites[0]?.due = 500
        XCTAssertFalse(MuseumRules.canHire(.clerk, state: state), "等著收的門票不算")
        XCTAssertFalse(MuseumRules.hire(.clerk, state: &state))
        XCTAssertNil(MuseumRules.trainPrice(.clerk, state: state), "還沒請不能培訓")
        XCTAssertFalse(MuseumRules.train(.clerk, state: &state))

        state.tickets = 150 + 400 + 1200
        XCTAssertTrue(MuseumRules.hire(.clerk, state: &state))
        XCTAssertEqual(state.staff.clerk, working(1))
        XCTAssertEqual(state.duty(of: .clerk), 1)
        XCTAssertNil(MuseumRules.hirePrice(.clerk, state: state), "已經在職")
        XCTAssertFalse(MuseumRules.hire(.clerk, state: &state))
        XCTAssertEqual(MuseumRules.trainPrice(.clerk, state: state)?.tickets, 400)
        XCTAssertTrue(MuseumRules.train(.clerk, state: &state))
        XCTAssertEqual(MuseumRules.trainPrice(.clerk, state: state)?.tickets, 1200)
        XCTAssertTrue(MuseumRules.train(.clerk, state: &state))
        XCTAssertEqual(state.staff.clerk, working(3))
        XCTAssertEqual(state.tickets, 0)
        XCTAssertNil(MuseumRules.trainPrice(.clerk, state: state), "最高 3 級")
        XCTAssertFalse(MuseumRules.train(.clerk, state: &state))
        XCTAssertEqual(MuseumParams.standard.staffTopLevel, 3)
    }

    func testCannotTrainWithoutTickets() {
        var state = twoHalls()
        state.staff.keeper = working(1)
        state.tickets = 299
        XCTAssertFalse(MuseumRules.canTrain(.keeper, state: state))
        XCTAssertFalse(MuseumRules.train(.keeper, state: &state))
        XCTAssertEqual(state.tickets, 299)
        XCTAssertEqual(state.staff.keeper.level, 1)
    }

    func testDismissGivesNothingBackAndKeepsTheLevel() {
        var state = twoHalls()
        state.tickets = 1000
        state.staff.guide = working(2)
        XCTAssertEqual(MuseumCosts.salary(state), 6)
        XCTAssertTrue(MuseumRules.dismiss(.guide, state: &state))
        XCTAssertEqual(state.tickets, 1000, "不退門票")
        XCTAssertEqual(state.staff.guide, MuseumStaff(level: 2, isHired: false))
        XCTAssertEqual(state.duty(of: .guide), 0, "請走了就沒有效果")
        XCTAssertEqual(MuseumCosts.salary(state), 0, "也不用付薪水")
        XCTAssertFalse(MuseumRules.dismiss(.guide, state: &state))
        XCTAssertNil(MuseumRules.trainPrice(.guide, state: state), "不在職不能培訓")

        XCTAssertEqual(MuseumRules.hirePrice(.guide, state: state)?.tickets, 200, "請回來付請人的價錢")
        XCTAssertTrue(MuseumRules.hire(.guide, state: &state))
        XCTAssertEqual(state.tickets, 800)
        XCTAssertEqual(state.staff.guide, working(2), "等級留著")
    }

    // MARK: 薪水

    func testSalaryIsPaidAfterFeedAndPower() throws {
        var state = twoHalls()
        state.staff.buyer = working(2)
        state.staff.guide = working(1)
        XCTAssertEqual(MuseumCosts.salary(state), 6, "採購員 2 級 3 張，導覽員 1 級 3 張")
        let bill = try XCTUnwrap(closeDay(&state))
        XCTAssertEqual([bill.gross, bill.feed, bill.power, bill.salary], [101, 12, 2, 6])
        XCTAssertEqual(bill.costs, 20)
        XCTAssertEqual(bill.net, 81)
        XCTAssertEqual(bill.waived, 0)
        XCTAssertEqual(state.due, 81, "留著等收的是扣完薪水的")
        let log = try XCTUnwrap(state.dayLog(on: firstDay))
        XCTAssertEqual([log.gross, log.feed, log.power, log.salary, log.tickets], [101, 12, 2, 6, 81])
        XCTAssertEqual(log.costs, 20)
    }

    func testSalaryStopsAtZeroAndNeverTouchesSavedTickets() throws {
        // 水電就扣光了，薪水一張都扣不到。
        var state = poor()
        state.staff = fullCrew(3)
        state.staff.clerk = MuseumStaff()
        state.tickets = 77
        state.sites[0]?.due = 7
        XCTAssertEqual(MuseumCosts.salary(state), 20, "7 加 9 加 4")
        let bill = try XCTUnwrap(closeDay(&state))
        XCTAssertEqual([bill.gross, bill.feed, bill.power, bill.salary, bill.net], [5, 0, 5, 0, 0])
        XCTAssertEqual(bill.waived, 18 + 20, "沒扣到的水電和薪水都不用補")
        XCTAssertEqual(state.tickets, 77, "手上的門票不動")
        XCTAssertEqual(state.due, 7, "之前留著的也不動")

        // 隔天再開一次：昨天沒付的薪水不會補扣。
        state.today = MuseumDay(day: nextDay, noSpend: true)
        let again = try XCTUnwrap(MuseumIncome.settleBill(&state, today: "2027-01-01", days: days, guest: .date))
        XCTAssertEqual(again, bill)
        XCTAssertEqual(state.tickets + state.due, 84)
    }

    func testSalaryTakesOnlyWhatIsLeft() throws {
        // 淺海館三個缸，只有一缸有魚：賣 15 張，飼料 1 張、水電 1 張，剩 13 張付 16 張的薪水。
        var state = MuseumState(openedOn: firstDay)
        state.sites[0] = MuseumTank(kind: .food, hall: 0, fish: ["D04", "D01"])
        state.sites[1] = MuseumTank(kind: .food, hall: 0)
        state.sites[2] = MuseumTank(kind: .food, hall: 0)
        state.staff.keeper = working(1)
        state.staff.guide = working(3)
        state.staff.buyer = working(3)
        state.tickets = 40
        XCTAssertEqual(MuseumCosts.salary(state), 3 + 9 + 4)
        let bill = try XCTUnwrap(closeDay(&state))
        XCTAssertEqual(bill.gross, 15)
        XCTAssertEqual(bill.feed, 1, "飼育員 1 級：2.1 張少三成剩 1.47 張")
        XCTAssertEqual(bill.power, 1)
        XCTAssertEqual(bill.salary, 13, "薪水 16 張只扣得到 13 張")
        XCTAssertEqual(bill.waived, 3)
        XCTAssertEqual(bill.net, 0)
        XCTAssertEqual(state.tickets, 40)
        XCTAssertEqual(state.due, 0)
    }

    func testClosedDaysPayNoSalaryAndDoNothing() {
        var state = twoHalls()
        state.staff = fullCrew(3)
        state.tickets = 300
        state.mats = MuseumMats(food: 3, shop: 3)
        state.lots[0] = MuseumLot(kind: .gift)
        state.sites[0]?.due = 9
        // 那天沒記帳：休館。
        state.today = MuseumDay(day: firstDay)
        XCTAssertNil(MuseumIncome.settleBill(&state, today: nextDay, days: days, guest: .photo))
        XCTAssertEqual(state.tickets, 300, "休館不付薪水，售票員也沒來收")
        XCTAssertEqual(state.due, 9)
        XCTAssertEqual(state.mats, MuseumMats(food: 3, shop: 3), "採購員沒補貨")
        XCTAssertEqual(state.lot(at: 0)?.stock, 0)
        XCTAssertNil(state.dayLog(on: firstDay))
    }

    // MARK: 售票員

    func testClerkAddsToTheBoothPercentOnce() {
        var state = twoHalls()
        XCTAssertEqual(MuseumIncome.takings(state, guest: .date).total, 101)
        state.staff.clerk = working(1)
        var takings = MuseumIncome.takings(state, guest: .date)
        XCTAssertEqual([takings.booth, takings.clerk, takings.total], [0, 4, 105], "101 張的 4%")

        state.boothLevel = 3
        state.staff.clerk = working(3)
        takings = MuseumIncome.takings(state, guest: .date)
        XCTAssertEqual(takings.booth, 25, "售票亭自己的 25% 不變")
        XCTAssertEqual(takings.clerk, 10, "加起來 35% 是 35 張，多的 10 張算售票員的")
        XCTAssertEqual(takings.total, 136, "不是 101 × 1.25 × 1.10")

        state.staff.clerk = MuseumStaff(level: 3, isHired: false)
        XCTAssertEqual(MuseumIncome.takings(state, guest: .date).total, 126, "請走了就只剩售票亭的")
    }

    func testClerkCollectsEverythingAtDayChange() throws {
        var state = twoHalls()
        state.staff.clerk = working(1)
        state.tickets = 50
        state.sites[0]?.due = 7
        state.extraDue = 3
        let forecast = MuseumIncome.bill(state, guest: .date)
        XCTAssertEqual(forecast.collected, 0, "預估的結算單不會收")
        let bill = try XCTUnwrap(closeDay(&state))
        XCTAssertEqual([bill.gross, bill.feed, bill.power, bill.salary, bill.net], [105, 12, 2, 3, 88])
        XCTAssertEqual(bill.collected, 98, "昨天的 88 張，加以前留著的 10 張")
        XCTAssertEqual(state.due, 0)
        XCTAssertEqual(state.tickets, 148)
        XCTAssertEqual(state.dayLog(on: firstDay)?.tickets, 88, "紀錄記的還是那天的實收")

        // 沒請售票員：照舊留著等人收。
        var plain = twoHalls()
        plain.tickets = 50
        let slip = try XCTUnwrap(closeDay(&plain))
        XCTAssertEqual(slip.collected, 0)
        XCTAssertEqual(plain.due, 87)
        XCTAssertEqual(plain.tickets, 50)
    }

    // MARK: 飼育員

    func testKeeperCutsFeed() throws {
        var state = twoHalls()
        XCTAssertEqual(MuseumCosts.feed(state), 12)
        XCTAssertEqual((0...3).map { MuseumCosts.feed(state, keeperLevel: $0) }, [12, 8, 6, 3], "12.6 張少 30%、50%、70%")
        state.staff.keeper = working(2)
        XCTAssertEqual(MuseumCosts.feed(state), 6)
        let bill = try XCTUnwrap(closeDay(&state))
        XCTAssertEqual([bill.feed, bill.power, bill.salary, bill.net], [6, 2, 5, 88])
        state.staff.keeper.isHired = false
        XCTAssertEqual(MuseumCosts.feed(state), 12, "請走了飼料變回來")
        XCTAssertEqual(MuseumCosts.power(state), 2, "水電不歸飼育員管")
    }

    // MARK: 導覽員

    func testGuideTakesGuestsToMoreTanks() {
        // 第 5 缸兩隻海龜（人氣 18），其他 14。攝影社每一缸都想看。
        var state = twoHalls()
        state.sites[5]?.fish = ["D04", "D04"]
        XCTAssertEqual(MuseumIncome.guidedSites(.photo, state: state), [], "沒請導覽員")
        let before = MuseumIncome.takings(state, guest: .photo)
        XCTAssertEqual([before.bonus, before.guide], [14, 0])

        state.staff.guide = working(1)
        XCTAssertEqual(MuseumIncome.guidedSites(.photo, state: state), [5], "人氣高的先")
        var takings = MuseumIncome.takings(state, guest: .photo)
        XCTAssertEqual([takings.bonus, takings.guide], [14, 18])
        XCTAssertEqual(takings.total, before.total + 18)

        state.staff.guide = working(3)
        XCTAssertEqual(MuseumIncome.guidedSites(.photo, state: state), [5, 1, 2], "一樣高拿排前面的，招牌缸不重複算")
        takings = MuseumIncome.takings(state, guest: .photo)
        XCTAssertEqual([takings.bonus, takings.guide], [14, 46])

        XCTAssertEqual(MuseumIncome.guidedSites(.school, state: state), [], "沒有一缸有三種魚")
        XCTAssertEqual(MuseumIncome.takings(state, guest: .school).guide, 0)
    }

    func testGuideWorksEvenWhenTheStarTankMisses() throws {
        // 只有第 3 缸有沉船：招牌缸（第 0 缸）沒對上約會的人，導覽員照樣帶去看第 3 缸。
        var state = twoHalls()
        state.sites[3]?.hasShip = true
        state.staff.guide = working(2)
        XCTAssertFalse(MuseumIncome.starHits(.date, state: state))
        XCTAssertEqual(MuseumIncome.guidedSites(.date, state: state), [3])
        let bill = try XCTUnwrap(closeDay(&state))
        XCTAssertEqual([bill.takings.bonus, bill.takings.guide], [0, 14])
        XCTAssertEqual([bill.gross, bill.feed, bill.power, bill.salary, bill.net], [115, 12, 2, 6, 95])
        XCTAssertEqual(state.due, 95, "每一缸留下的加起來剛好是實收")
        let dues = state.sites.compactMap { $0?.due }
        XCTAssertGreaterThan(dues[3], dues[0] + 8, "多賣的記在被帶去看的那一缸")
    }

    func testBoothAndClerkCountWhatTheGuideSells() {
        var state = twoHalls()
        state.staff.guide = working(1)
        state.staff.clerk = working(1)
        state.boothLevel = 1
        let takings = MuseumIncome.takings(state, guest: .photo)
        XCTAssertEqual([takings.base, takings.extra, takings.bonus, takings.guide], [84, 17, 14, 14])
        XCTAssertEqual(takings.booth, 10, "129 張的 8%")
        XCTAssertEqual(takings.clerk, 5, "129 張的 12% 是 15 張")
    }

    // MARK: 採購員

    func testBuyerRestocksEmptyShopsWithTheirOwnGoodsOnly() throws {
        var state = twoHalls()
        state.lots[0] = MuseumLot(kind: .gift)
        state.lots[1] = MuseumLot(kind: .snack)
        state.mats = MuseumMats(food: 0, shop: 1)
        state.free = 5
        XCTAssertEqual(MuseumRules.buyerPlan(state), [0, 0], "沒請採購員")
        state.staff.buyer = working(3)
        XCTAssertEqual(MuseumRules.buyerPlan(state), [1, 0], "小吃部要海藻，手上沒有；自選材料不動")
        XCTAssertEqual(MuseumIncome.bill(state, guest: .date).lots, [6, 0], "預估的結算單也算採購員會補的")

        let bill = try XCTUnwrap(closeDay(&state))
        XCTAssertEqual(bill.restocked, [1, 0])
        XCTAssertEqual(bill.lots, [6, 0], "補了就開張：101 張的 6%")
        XCTAssertEqual([bill.gross, bill.salary], [107, 4])
        XCTAssertEqual(state.mats.shop, 0)
        XCTAssertEqual(state.free, 5)
        XCTAssertEqual(state.materials, 5, "材料只少了補進去的那一份")
        XCTAssertEqual(state.lot(at: 0)?.stock, 0, "補一天份，當天用掉")
        XCTAssertEqual(state.lot(at: 1)?.stock, 0)

        // 沒有材料了：不補，店不開，只是沒有那一筆。
        state.today = MuseumDay(day: nextDay, noSpend: true)
        let empty = try XCTUnwrap(MuseumIncome.settleBill(&state, today: "2027-01-01", days: days, guest: .date))
        XCTAssertEqual(empty.restocked, [0, 0])
        XCTAssertEqual(empty.shop, 0)
        XCTAssertEqual(state.free, 5)
    }

    func testBuyerLevelSetsHowManyShops() throws {
        var state = twoHalls()
        state.lots[0] = MuseumLot(kind: .gift)
        state.lots[1] = MuseumLot(kind: .snack)
        state.mats = MuseumMats(food: 2, shop: 2)
        state.staff.buyer = working(1)
        XCTAssertEqual(MuseumRules.buyerPlan(state), [1, 0], "1 級一天顧一間，照館的順序")
        state.staff.buyer = working(2)
        XCTAssertEqual(MuseumRules.buyerPlan(state), [1, 1], "2 級顧三間")

        let bill = try XCTUnwrap(closeDay(&state))
        XCTAssertEqual(bill.restocked, [1, 1])
        XCTAssertEqual(state.mats, MuseumMats(food: 1, shop: 1))
        XCTAssertEqual(state.lot(at: 0)?.stock, 0)
        XCTAssertEqual(state.lot(at: 1)?.stock, 1, "一份海藻開 2 天，用掉 1 天")
        XCTAssertEqual(MuseumRules.buyerPlan(state), [1, 0], "還有貨的店不補")
    }

    func testBuyerSharesOneMaterialBetweenShops() {
        var state = twoHalls()
        state.lots[0] = MuseumLot(kind: .gift)
        state.lots[1] = MuseumLot(kind: .gift)
        state.mats = MuseumMats(shop: 1)
        state.staff.buyer = working(3)
        XCTAssertEqual(MuseumRules.buyerPlan(state), [1, 0], "只有一份貝殼，只補得了一間")
        state.lots[0] = MuseumLot(kind: .lounge)
        XCTAssertEqual(MuseumRules.buyerPlan(state), [0, 1], "休息區不用貨")
    }

    // MARK: 預估和結算、分攤

    func testForecastMatchesWhatSettleDoesWithStaff() throws {
        var state = twoHalls()
        state.sites[2]?.hasShip = true
        state.sites[4]?.fish = ["D04", "D01", "D02"]
        state.star = 1
        state.boothLevel = 2
        state.staff = fullCrew(2)
        state.staff.clerk = MuseumStaff()
        state.lots[0] = MuseumLot(kind: .snack)
        state.mats = MuseumMats(food: 1)
        for guest in MuseumGuest.allCases {
            var copy = state
            copy.today = MuseumDay(day: firstDay, noSpend: true)
            let forecast = MuseumIncome.bill(copy, guest: guest)
            let done = try XCTUnwrap(MuseumIncome.settleBill(&copy, today: nextDay, days: days, guest: guest))
            XCTAssertEqual(done, forecast, guest.rawValue)
            XCTAssertEqual(copy.due, forecast.net, "每一份留下的加起來剛好是實收：" + guest.rawValue)
            XCTAssertGreaterThan(forecast.takings.guide, 0, guest.rawValue)
            XCTAssertEqual(forecast.restocked, [1, 0])
        }
    }

    // MARK: 下一樣

    /// 兩塊空地都蓋好升滿、設施也升滿，剩下的只有員工。
    private func settled() -> MuseumState {
        var state = twoHalls()
        state.lots = [MuseumLot(kind: .lounge, level: 3), MuseumLot(kind: .lounge, level: 3)]
        state.boothLevel = 3
        state.filterLevel = 3
        state.pantryLevel = 3
        return state
    }

    func testNextSideOffersTheCheapestStaffStep() throws {
        var state = settled()
        state.tickets = 30
        state.sites[0]?.due = 20
        guard case let .staff(first)? = MuseumGoal.nextSide(state) else { return XCTFail("應該是請人") }
        XCTAssertEqual(first.kind, .buyer, "請採購員最便宜")
        XCTAssertEqual([first.level, first.price.tickets, first.price.materials], [1, 100, 0])
        XCTAssertTrue(first.isHire)
        XCTAssertEqual([first.tickets, first.shortTickets], [50, 50], "等著收的門票也算")
        XCTAssertFalse(first.isReady)
        XCTAssertEqual(MuseumGoal.nextSide(state)?.shortMaterials, 0)
        XCTAssertEqual(MuseumGoal.nextSide(state)?.shortTickets, 50)

        state.staff.buyer = working(1)
        var next = try XCTUnwrap(MuseumGoal.nextStaff(state))
        XCTAssertEqual([next.kind.rawValue, String(next.level), String(next.price.tickets)], ["keeper", "1", "120"])
        state.staff.keeper = working(1)
        state.staff.clerk = working(1)
        next = try XCTUnwrap(MuseumGoal.nextStaff(state))
        XCTAssertEqual(next.kind, .guide, "請導覽員和培訓採購員都是 200 張，一樣便宜拿排前面的")
        XCTAssertEqual(next.level, 1)
    }

    func testNextStaffSkipsDismissedAndFinishes() throws {
        var state = settled()
        state.staff = fullCrew(3)
        XCTAssertNil(MuseumGoal.nextStaff(state))
        XCTAssertNil(MuseumGoal.nextSide(state), "都做到底了")
        state.staff.keeper = MuseumStaff(level: 1, isHired: false)
        XCTAssertNil(MuseumGoal.nextStaff(state), "請走的不提")
        state.staff.guide = working(2)
        let next = try XCTUnwrap(MuseumGoal.nextStaff(state))
        XCTAssertEqual([next.kind.rawValue, String(next.level), String(next.price.tickets)], ["guide", "3", "1500"])
        XCTAssertFalse(next.isHire)
    }

    func testNextSideStillPrefersCheaperFacilitiesAndEmptyLots() {
        var state = twoHalls()
        guard case .lot? = MuseumGoal.nextSide(state) else { return XCTFail("有空地沒蓋先提空地") }
        state.lots = [MuseumLot(kind: .lounge, level: 3), MuseumLot(kind: .lounge, level: 3)]
        guard case let .facility(goal)? = MuseumGoal.nextSide(state) else { return XCTFail("過濾機房 60 張最便宜") }
        XCTAssertEqual(goal.facility, .filter)
        state.filterLevel = 1
        // 飼料間 60 張更便宜（第四段加的），先當它升過了。
        state.pantryLevel = 1
        guard case let .staff(staff)? = MuseumGoal.nextSide(state) else { return XCTFail("請採購員 100 張比售票亭 120 張便宜") }
        XCTAssertEqual(staff.kind, .buyer)
        XCTAssertNotNil(MuseumGoal.nextFacility(state), "只問設施的還在")
        XCTAssertEqual(MuseumGoal.next(state), MuseumGoal.next(twoHalls()), "主線不變")
    }

    // MARK: 存檔

    func testSaveKeepsStaff() throws {
        var state = twoHalls()
        state.staff.clerk = working(2)
        state.staff.keeper = MuseumStaff(level: 3, isHired: false)
        _ = closeDay(&state)
        let read = try JSONDecoder().decode(MuseumState.self, from: JSONEncoder().encode(state))
        XCTAssertEqual(read, state)
        XCTAssertEqual(read.staff.clerk, working(2))
        XCTAssertEqual(read.staff.keeper, MuseumStaff(level: 3, isHired: false))
        XCTAssertEqual(read.log.last?.salary, 5)
    }

    func testOldSaveHasNoStaff() throws {
        var state = twoHalls()
        state.tickets = 345
        state.lots[0] = MuseumLot(kind: .gift, level: 2, stock: 3)
        _ = closeDay(&state)
        let data = try JSONEncoder().encode(state)
        var json = try XCTUnwrap(JSONSerialization.jsonObject(with: data) as? [String: Any])
        XCTAssertNotNil(json.removeValue(forKey: "staff"))
        var logs = try XCTUnwrap(json["log"] as? [[String: Any]])
        XCTAssertNotNil(logs[0].removeValue(forKey: "salary"))
        json["log"] = logs
        let read = try JSONDecoder().decode(MuseumState.self, from: JSONSerialization.data(withJSONObject: json))
        XCTAssertEqual(read, state, "少了這一欄就是都沒請，其他都在")
        XCTAssertEqual(read.staff, MuseumCrew())
        XCTAssertEqual(MuseumCosts.salary(read), 0)
        XCTAssertEqual(read.log.last?.salary, 0, "舊紀錄沒有薪水")
        XCTAssertEqual(read.schemaVersion, MuseumState.currentSchema, "不用換版本號")
        XCTAssertEqual(read.tickets, 345)
        XCTAssertEqual(read.lot(at: 0)?.stock, 2)
    }

    func testBrokenStaffIsRepaired() throws {
        let json = """
        {"tickets":77,"halls":2,"staff":{"clerk":{"level":9,"isHired":true},"keeper":{"level":0,"isHired":true},
        "guide":"壞了","buyer":{"level":2}}}
        """
        let read = try JSONDecoder().decode(MuseumState.self, from: Data(json.utf8))
        XCTAssertEqual(read.tickets, 77)
        XCTAssertEqual(read.staff.clerk, working(3), "等級夾在範圍裡")
        XCTAssertEqual(read.staff.keeper, MuseumStaff(), "0 級的不會是在職")
        XCTAssertEqual(read.staff.guide, MuseumStaff(), "壞掉的那一位當沒請")
        XCTAssertEqual(read.staff.buyer, MuseumStaff(level: 2, isHired: false), "沒寫在不在職就是不在")

        let short = try JSONDecoder().decode(MuseumState.self, from: Data(#"{"halls":2,"staff":"壞了"}"#.utf8))
        XCTAssertEqual(short.staff, MuseumCrew())
    }
}
