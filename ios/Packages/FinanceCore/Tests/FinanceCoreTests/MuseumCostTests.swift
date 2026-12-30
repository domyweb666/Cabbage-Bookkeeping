@testable import FinanceCore
import XCTest

// 開銷（飼料、水電）、結算單、售票亭和過濾機房、下一樣設施、舊存檔。
// 兩個館以內的數字另外由 MuseumGoldenTests 跟試玩版逐步比對；這裡測試玩版走不到的。

private let days = Days.taipei
private let firstDay = "2026-12-30"
private let nextDay = "2026-12-31"

/// 一個缸：蓋在第幾館、升過幾次、哪一種、住哪些魚。
private struct Spot {
    var hall = 0
    var level = 0
    var kind = MuseumKind.food
    var fish: [String] = []
}

/// 照順序把缸放進各自的館，館開到放得下為止。其他缸位是空的。
private func museum(_ spots: [Spot]) -> MuseumState {
    var state = MuseumState(openedOn: firstDay)
    state.halls = (spots.map(\.hall).max() ?? 0) + 1
    state.sites = Array(repeating: nil, count: state.halls * 6)
    var used: [Int: Int] = [:]
    for spot in spots {
        var tank = MuseumTank(kind: spot.kind, hall: spot.hall, fish: spot.fish)
        tank.level = spot.level
        state.sites[spot.hall * 6 + used[spot.hall, default: 0]] = tank
        used[spot.hall, default: 0] += 1
    }
    return state
}

/// 淺海館 count 個海藻林，每缸一隻海龜一條孔雀魚（人氣 14）。
private func turtles(_ count: Int) -> MuseumState {
    museum(Array(repeating: Spot(fish: ["D04", "D01"]), count: count))
}

/// 淺海館一缸有兩條小魚（人氣 5），珊瑚館和深海館各一個加到最大的空缸：水電比門票多。
private func poor() -> MuseumState {
    museum([
        Spot(fish: ["D01", "D02"]), Spot(hall: 1, level: 2, kind: .ride), Spot(hall: 4, level: 2, kind: .fun),
    ])
}

/// 那一天有開館，過到隔天。
private func closeDay(_ state: inout MuseumState) -> MuseumBill? {
    state.today = MuseumDay(day: firstDay, noSpend: true)
    return MuseumIncome.settleBill(&state, today: nextDay, days: days, guest: .date)
}

final class MuseumCostTests: XCTestCase {
    // MARK: 起算點

    func testNoCostsBeforeTheThirdTank() {
        var state = turtles(2)
        XCTAssertFalse(MuseumCosts.isCharging(state))
        XCTAssertEqual(MuseumCosts.feed(state), 0)
        XCTAssertEqual(MuseumCosts.power(state), 0)
        let bill = closeDay(&state)
        XCTAssertEqual(bill?.gross, 28)
        XCTAssertEqual(bill?.costs, 0)
        XCTAssertEqual(bill?.net, 28, "兩個缸賣多少收多少")
        XCTAssertEqual(state.due, 28)
    }

    func testCostsStartAtTheThirdTank() {
        var state = turtles(3)
        XCTAssertTrue(MuseumCosts.isCharging(state))
        XCTAssertEqual(MuseumCosts.feed(state), 6, "三隻海龜 6 張，三條孔雀魚 0.3 張不滿一張")
        XCTAssertEqual(MuseumCosts.power(state), 1, "淺海館三個小缸 1.2 張，零頭不收")
        let bill = closeDay(&state)
        XCTAssertEqual(bill?.gross, 46, "三缸 42，加海藻林專門館的一成")
        XCTAssertEqual(bill?.feed, 6)
        XCTAssertEqual(bill?.power, 1)
        XCTAssertEqual(bill?.waived, 0)
        XCTAssertEqual(bill?.net, 39)
        XCTAssertEqual(state.due, 39, "留著等收的是實收")
    }

    func testSmallFishEatAlmostNothing() {
        let state = museum(Array(repeating: Spot(fish: ["D01", "D02", "D01"]), count: 3))
        XCTAssertEqual(MuseumCosts.feed(state), 0, "九條小魚 0.9 張，不滿一張不收")
        var bigger = state
        bigger.sites[0]?.fish.append("D02")
        XCTAssertEqual(MuseumCosts.feed(bigger), 1)
        bigger.sites[1]?.fish = ["V01", "未來的魚"]
        XCTAssertEqual(MuseumCosts.feed(bigger), 1, "4 + 8 + 3 = 1.5 張；不認得的魚不算")
    }

    // MARK: 水電

    func testPowerGrowsWithSizeAndHall() {
        XCTAssertEqual(MuseumCosts.power(museum(Array(repeating: Spot(level: 2), count: 6))), 4, "淺海館六個大缸 4.8 張")
        XCTAssertEqual(MuseumCosts.power(museum(Array(repeating: Spot(hall: 1), count: 3))), 7, "珊瑚館三個小缸 7.2 張")
        XCTAssertEqual(MuseumCosts.power(museum(Array(repeating: Spot(hall: 1, level: 1), count: 3))), 10, "10.8 張")
        XCTAssertEqual(MuseumCosts.power(museum(Array(repeating: Spot(hall: 2, level: 2), count: 3))), 36)
        XCTAssertEqual(MuseumCosts.power(museum(Array(repeating: Spot(hall: 3, level: 2), count: 3))), 48)
        XCTAssertEqual(MuseumCosts.power(museum(Array(repeating: Spot(hall: 4, level: 2), count: 3))), 55, "55.2 張")
        XCTAssertEqual(MuseumCosts.power(poor()), 23, "0.4 + 4.8 + 18.4")
    }

    func testFilterRoomCutsPower() {
        var state = poor()
        XCTAssertEqual(MuseumCosts.power(state, filterLevel: 1), 18, "少兩成：18.88")
        XCTAssertEqual(MuseumCosts.power(state, filterLevel: 2), 15, "少三成半：15.34")
        XCTAssertEqual(MuseumCosts.power(state, filterLevel: 3), 11, "少一半：11.8")
        XCTAssertEqual(MuseumCosts.power(state, filterLevel: 9), 11, "超出範圍照最高的算")
        state.filterLevel = 3
        XCTAssertEqual(MuseumCosts.power(state), 11)
        XCTAssertEqual(MuseumRules.facilityPercent(.filter, state: state), 50)
        XCTAssertEqual(MuseumCosts.feed(state), 0, "飼料不受影響")
    }

    // MARK: 扣到 0、休館不扣

    func testCostsStopAtZeroAndNeverTouchSavedTickets() throws {
        var state = poor()
        state.tickets = 77
        state.sites[0]?.due = 7
        state.extraDue = 3
        let bill = try XCTUnwrap(closeDay(&state))
        XCTAssertEqual(bill.gross, 5)
        XCTAssertEqual(bill.feed, 0)
        XCTAssertEqual(bill.power, 5, "水電要 23 張，只扣得到 5 張")
        XCTAssertEqual(bill.waived, 18, "沒扣到的不用補")
        XCTAssertEqual(bill.net, 0)
        XCTAssertEqual(state.tickets, 77, "手上的門票不動")
        XCTAssertEqual(state.sites[0]?.due, 7, "之前留著的也不動")
        XCTAssertEqual(state.extraDue, 3)
        let log = try XCTUnwrap(state.dayLog(on: firstDay))
        XCTAssertEqual([log.gross, log.feed, log.power, log.tickets], [5, 0, 5, 0])
        XCTAssertEqual(log.costs, 5)
        XCTAssertTrue(log.isOpen, "實收 0 張還是有開館")
        XCTAssertTrue(log.hasGains)

        // 隔天再開一次：昨天沒扣到的不會補扣。
        state.today = MuseumDay(day: nextDay, noSpend: true)
        let again = try XCTUnwrap(MuseumIncome.settleBill(&state, today: "2027-01-01", days: days, guest: .date))
        XCTAssertEqual(again, bill)
        XCTAssertEqual(state.tickets + state.due, 77 + 10)
    }

    func testFeedIsTakenBeforePower() throws {
        // 淺海館一隻海龜（人氣 9），深海館兩個加到最大的空缸。
        var state = museum([
            Spot(fish: ["D04"]), Spot(hall: 4, level: 2, kind: .ride), Spot(hall: 4, level: 2, kind: .fun),
        ])
        XCTAssertEqual(MuseumCosts.feed(state), 2)
        XCTAssertEqual(MuseumCosts.power(state), 37, "0.4 + 18.4 + 18.4")
        let bill = try XCTUnwrap(closeDay(&state))
        XCTAssertEqual([bill.gross, bill.feed, bill.power, bill.net, bill.waived], [9, 2, 7, 0, 30])
    }

    func testClosedDaysCostNothing() {
        var state = poor()
        state.tickets = 77
        let saved = state
        XCTAssertNil(MuseumIncome.settleBill(&state, today: nextDay, days: days), "沒有要結算的日子")
        XCTAssertEqual(state, saved)

        // 那天打開過但沒記帳：休館。
        state.today = MuseumDay(day: firstDay)
        XCTAssertNil(MuseumIncome.settleBill(&state, today: "2027-03-01", days: days))
        XCTAssertEqual(state.tickets, 77, "休館兩個月也不扣")
        XCTAssertEqual(state.due, 0)
        XCTAssertEqual(state.log, [])
        XCTAssertEqual(state.sites, saved.sites)
    }

    func testEveryTankKeepsItsShare() throws {
        // 兩個館十二缸：門票 168，加兩成稱號 34，一共 202；飼料 25.2 張、水電 16.8 張。
        var state = museum(
            Array(repeating: Spot(fish: ["D04", "D01"]), count: 6)
                + Array(repeating: Spot(hall: 1, fish: ["D04", "D01"]), count: 6)
        )
        let bill = try XCTUnwrap(closeDay(&state))
        XCTAssertEqual([bill.gross, bill.feed, bill.power, bill.net], [202, 25, 16, 161])
        XCTAssertEqual(state.due, 161, "每一缸留下的加起來剛好是實收")
        XCTAssertLessThanOrEqual(state.extraDue, 34)
        for tank in state.sites.compactMap({ $0 }) {
            XCTAssertLessThanOrEqual(tank.due, 14)
            XCTAssertGreaterThanOrEqual(tank.due, 10, "每一缸都分攤一點")
        }
        let before = state.tickets
        MuseumIncome.collect(&state)
        XCTAssertEqual(state.tickets, before + 161, "收進來的就是實收")
    }

    func testForecastMatchesWhatSettleDoes() throws {
        var state = turtles(4)
        state.star = 2
        state.boothLevel = 2
        state.filterLevel = 1
        for guest in MuseumGuest.allCases {
            var copy = state
            copy.today = MuseumDay(day: firstDay, noSpend: true)
            let forecast = MuseumIncome.bill(copy, guest: guest)
            let done = try XCTUnwrap(MuseumIncome.settleBill(&copy, today: nextDay, days: days, guest: guest))
            XCTAssertEqual(done, forecast, guest.rawValue)
            XCTAssertEqual(copy.due, forecast.net, guest.rawValue)
        }
    }
}

final class MuseumFacilityTests: XCTestCase {
    func testBoothSellsMoreTickets() {
        var state = turtles(3)
        state.tickets = 7000
        state.free = 40
        XCTAssertEqual(MuseumIncome.takings(state, guest: .date).booth, 0)
        XCTAssertEqual(MuseumRules.facilityPrice(.booth, state: state), MuseumPrice(materials: 6, tickets: 120))

        XCTAssertTrue(MuseumRules.upgradeFacility(.booth, state: &state))
        XCTAssertEqual(state.boothLevel, 1)
        XCTAssertEqual(state.tickets, 6880)
        XCTAssertEqual(state.free, 34)
        XCTAssertEqual(MuseumIncome.takings(state, guest: .date).booth, 4, "46 張多 8%")
        XCTAssertEqual(MuseumIncome.takings(state, guest: .date).total, 50)

        XCTAssertTrue(MuseumRules.upgradeFacility(.booth, state: &state))
        XCTAssertEqual(MuseumIncome.takings(state, guest: .date).booth, 7, "多 16%")
        XCTAssertTrue(MuseumRules.upgradeFacility(.booth, state: &state))
        XCTAssertEqual(MuseumIncome.takings(state, guest: .date).booth, 12, "多 25%，11.5 進位")
        XCTAssertEqual(MuseumRules.facilityPercent(.booth, state: state), 25)
        XCTAssertEqual(state.tickets, 7000 - 120 - 900 - 5000)
        XCTAssertEqual(state.free, 40 - 6 - 12 - 20)

        XCTAssertNil(MuseumRules.facilityPrice(.booth, state: state), "最高三級")
        let saved = state
        XCTAssertFalse(MuseumRules.upgradeFacility(.booth, state: &state))
        XCTAssertEqual(state, saved)

        XCTAssertEqual(MuseumIncome.popularity(state).total, 46, "人氣和星等不看售票亭")
        let bill = MuseumIncome.bill(state, guest: .date)
        XCTAssertEqual([bill.gross, bill.feed, bill.power, bill.net], [58, 6, 1, 51])
    }

    func testBoothCountsTheStarTankBonus() {
        var state = turtles(3)
        state.boothLevel = 3
        // 攝影社想看大魚，招牌缸多賣 14 張：(42 + 14 + 4) 的 25% 是 15。
        XCTAssertEqual(MuseumIncome.takings(state, guest: .photo), MuseumTakings(base: 42, bonus: 14, extra: 4, booth: 15))
    }

    func testUpgradeTakesAnyMaterialMostHeldFirst() {
        var state = turtles(3)
        state.tickets = 60
        state.mats = MuseumMats(food: 2, ride: 9, shop: 4)
        state.free = 1
        XCTAssertTrue(MuseumRules.canUpgradeFacility(.filter, state: state))
        XCTAssertTrue(MuseumRules.upgradeFacility(.filter, state: &state))
        XCTAssertEqual(state.filterLevel, 1)
        XCTAssertEqual(state.mats, MuseumMats(food: 2, ride: 3, shop: 4), "從最多的礁石拿")
        XCTAssertEqual(state.free, 1, "材料夠就不動自選")
        XCTAssertEqual(state.tickets, 0)
    }

    func testCannotUpgradeWithoutEnough() {
        var state = turtles(3)
        state.tickets = 59
        state.free = 6
        let saved = state
        XCTAssertFalse(MuseumRules.canUpgradeFacility(.filter, state: state), "門票差一張")
        XCTAssertFalse(MuseumRules.upgradeFacility(.filter, state: &state))
        XCTAssertEqual(state, saved)

        state.tickets = 500
        state.free = 3
        state.mats = MuseumMats(food: 1, fun: 1)
        XCTAssertFalse(MuseumRules.upgradeFacility(.filter, state: &state), "材料只有 5 份")
        state.free = 6
        state.tickets = 100
        state.sites[0]?.due = 999
        XCTAssertFalse(MuseumRules.canUpgradeFacility(.booth, state: state), "等著收的門票要先收")
    }

    // MARK: 下一樣設施

    func testNextFacilityIsTheCheapestOneThatHelps() throws {
        // 剛開館沒有水電，過濾機房先不推。
        var state = MuseumState(openedOn: firstDay)
        var goal = try XCTUnwrap(MuseumGoal.nextFacility(state))
        XCTAssertEqual(goal.facility, .booth)
        XCTAssertEqual(goal.level, 1)
        XCTAssertEqual(goal.price, MuseumPrice(materials: 6, tickets: 120))
        XCTAssertEqual(goal.tickets, 20)
        XCTAssertEqual(goal.shortTickets, 100)
        XCTAssertEqual(goal.shortMaterials, 0, "開館送的 6 份自選夠")
        XCTAssertFalse(goal.isReady)

        // 有水電了，過濾機房比較便宜。
        state = turtles(3)
        state.free = 2
        state.mats = MuseumMats(fun: 1)
        state.sites[1]?.due = 30
        state.extraDue = 5
        goal = try XCTUnwrap(MuseumGoal.nextFacility(state))
        XCTAssertEqual(goal.facility, .filter)
        XCTAssertEqual(goal.tickets, 55, "等著收的也算")
        XCTAssertEqual(goal.shortTickets, 5)
        XCTAssertEqual(goal.shortMaterials, 3)

        state.extraDue = 10
        state.free = 5
        goal = try XCTUnwrap(MuseumGoal.nextFacility(state))
        XCTAssertTrue(goal.isReady)
        XCTAssertFalse(MuseumRules.canUpgradeFacility(.filter, state: state), "要先收門票")
        MuseumIncome.collect(&state)
        XCTAssertTrue(MuseumRules.upgradeFacility(.filter, state: &state))

        // 過濾機房 1 級之後下一級要 500 張，售票亭 120 張比較便宜。
        goal = try XCTUnwrap(MuseumGoal.nextFacility(state))
        XCTAssertEqual(goal.facility, .booth)
        state.boothLevel = 1
        goal = try XCTUnwrap(MuseumGoal.nextFacility(state))
        XCTAssertEqual(goal.facility, .filter)
        XCTAssertEqual(goal.level, 2)
        XCTAssertEqual(goal.price.tickets, 500)
    }

    func testNextFacilityIsNilWhenAllDone() {
        var state = turtles(3)
        state.boothLevel = 3
        XCTAssertEqual(MuseumGoal.nextFacility(state)?.facility, .filter)
        state.filterLevel = 3
        XCTAssertNil(MuseumGoal.nextFacility(state))

        var early = MuseumState(openedOn: firstDay)
        early.boothLevel = 3
        XCTAssertNil(MuseumGoal.nextFacility(early), "售票亭滿了，又還沒有水電")
    }

    func testMainGoalIsUnchanged() {
        let state = MuseumState(openedOn: firstDay)
        guard case .build = MuseumGoal.next(state) else { return XCTFail("主線還是修缸") }
    }

    // MARK: 存檔

    func testSaveKeepsLevelsAndBills() throws {
        var state = turtles(3)
        state.boothLevel = 2
        state.filterLevel = 3
        _ = closeDay(&state)
        let read = try JSONDecoder().decode(MuseumState.self, from: JSONEncoder().encode(state))
        XCTAssertEqual(read, state)
        XCTAssertEqual(read.level(of: .booth), 2)
        XCTAssertEqual(read.level(of: .filter), 3)
        XCTAssertEqual(read.log.last?.feed, 6)
    }

    func testOldSaveHasNoFacilities() throws {
        var state = turtles(3)
        state.tickets = 345
        state.paid = 4
        _ = closeDay(&state)
        let data = try JSONEncoder().encode(state)
        var json = try XCTUnwrap(JSONSerialization.jsonObject(with: data) as? [String: Any])
        XCTAssertNotNil(json.removeValue(forKey: "boothLevel"))
        XCTAssertNotNil(json.removeValue(forKey: "filterLevel"))
        let read = try JSONDecoder().decode(MuseumState.self, from: JSONSerialization.data(withJSONObject: json))
        XCTAssertEqual(read, state, "少了這兩欄就是 0 級，其他都在")
        XCTAssertEqual(read.schemaVersion, MuseumState.currentSchema, "不用換版本號")
        XCTAssertEqual(read.tickets, 345)
        XCTAssertEqual(read.sites, state.sites)
    }

    func testOldLogHasNoCosts() throws {
        let json = """
        {"tickets":77,"boothLevel":99,"filterLevel":-3,
        "log":[{"day":"2026-12-23","mats":{"food":2},"tickets":5},{"day":"2026-12-24","tickets":9,"gross":12,"feed":"壞了","power":3}]}
        """
        let read = try JSONDecoder().decode(MuseumState.self, from: Data(json.utf8))
        XCTAssertEqual(read.boothLevel, 3, "太大夾到最高")
        XCTAssertEqual(read.filterLevel, 0, "負的當 0")
        XCTAssertEqual(read.log, [
            MuseumDayLog(day: "2026-12-23", mats: MuseumMats(food: 2), tickets: 5, gross: 5),
            MuseumDayLog(day: "2026-12-24", tickets: 9, gross: 12, feed: 0, power: 3),
        ], "舊紀錄沒有開銷，賣多少就是收多少")
    }

    func testVeteranKeepsEverythingAfterAdopting() throws {
        // 第 1 版的存檔：沒有接手日，也沒有設施。
        let json = #"{"openedOn":"2026-12-01","tickets":500,"halls":2,"schemaVersion":1,"store":["D04"]}"#
        let old = try JSONDecoder().decode(MuseumState.self, from: Data(json.utf8))
        let state = MuseumUpgrade.museum(old, from: AquariumState(), on: firstDay)
        XCTAssertEqual(state.tickets, 500)
        XCTAssertEqual(state.halls, 2)
        XCTAssertEqual(state.store, ["D04"])
        XCTAssertEqual(state.boothLevel, 0)
        XCTAssertEqual(state.filterLevel, 0)
    }
}
