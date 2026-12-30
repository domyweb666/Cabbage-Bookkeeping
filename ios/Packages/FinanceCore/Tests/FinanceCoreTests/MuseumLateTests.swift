@testable import FinanceCore
import XCTest

// 後面四樣設施：飼料間、導覽板、繁殖室、表演池。
// 兩個館以內的數字另外由 MuseumGoldenTests 跟試玩版逐步比對；這裡測試玩版走不到的
// （館數的門檻、收起來的小魚、深海館的大魚、門票不夠扣、存檔）和每一條規則自己的邊界。

private let days = Days.taipei
/// 週三。
private let firstDay = "2026-12-30"
/// 週五、週六、週日。
private let friday = "2027-01-01"
private let saturday = "2027-01-02"
private let sunday = "2027-01-03"
/// 這一週的週一、下一週的週一。
private let monday = "2026-12-28"
private let nextMonday = "2027-01-04"

/// 6 缸海藻林（每缸一隻海龜一條孔雀魚，人氣 14）、開了 halls 個館，後面的缸都還沒修。
/// 門票 101 張（84 加兩成稱號），飼料 12 張（126 個十分之一張）。
private func museum(halls: Int = 2) -> MuseumState {
    var state = MuseumState(openedOn: firstDay)
    for site in 0..<6 {
        state.sites[site] = MuseumTank(kind: .food, hall: 0, fish: ["D04", "D01"])
    }
    state.halls = halls
    state.sites += Array(repeating: nil, count: (halls - 1) * 6)
    return state
}

/// 那一天有開館，過到隔天。
private func closeDay(
    _ state: inout MuseumState, on day: String = firstDay, guest: MuseumGuest = .date
) -> MuseumBill? {
    state.today = MuseumDay(day: day, noSpend: true)
    return MuseumIncome.settleBill(&state, today: days.adding(days: 1, to: day), days: days, guest: guest)
}

/// 從 start 那天起連開 count 天，回傳每天生的小魚（沒生是 nil）。
private func openDays(_ count: Int, from start: String, state: inout MuseumState) -> [String?] {
    (0..<count).map { closeDay(&state, on: days.adding(days: $0, to: start))?.born }
}

final class MuseumLateTests: XCTestCase {
    // MARK: 能不能蓋、價錢

    func testGates() {
        var early = MuseumState(openedOn: firstDay)
        early.tickets = 100_000
        early.free = 100
        XCTAssertFalse(MuseumRules.facilityIsOpen(.pantry, state: early), "還沒有開銷")
        XCTAssertTrue(MuseumRules.facilityIsOpen(.booth, state: early))
        XCTAssertTrue(MuseumRules.facilityIsOpen(.filter, state: early))
        for facility in [MuseumFacility.pantry, .board, .nursery, .pool] {
            XCTAssertNotNil(MuseumRules.facilityPrice(facility, state: early), "還不能蓋也看得到價錢")
            XCTAssertFalse(MuseumRules.canUpgradeFacility(facility, state: early))
            XCTAssertFalse(MuseumRules.upgradeFacility(facility, state: &early))
        }
        XCTAssertEqual(early.tickets, 100_000)
        XCTAssertEqual(early.free, 100)

        let opened: [(Int, [MuseumFacility])] = [
            (2, [.pantry]), (3, [.pantry, .board]), (4, [.pantry, .board]), (5, [.pantry, .board, .nursery, .pool]),
        ]
        for (halls, open) in opened {
            let state = museum(halls: halls)
            let late: [MuseumFacility] = [.pantry, .board, .nursery, .pool]
            XCTAssertEqual(late.filter { MuseumRules.facilityIsOpen($0, state: state) }, open, "\(halls) 個館")
        }
        let params = MuseumParams.standard
        XCTAssertEqual(
            MuseumFacility.allCases.map { params.fromHalls(of: $0) }, [1, 1, 1, 3, 5, 5]
        )
    }

    func testPricesAndTopLevel() {
        let prices: [MuseumFacility: [(Int, Int)]] = [
            .pantry: [(6, 60), (12, 300), (20, 1500)],
            .board: [(8, 400), (14, 1800), (20, 6000)],
            .nursery: [(10, 2000), (16, 4500), (24, 9000)],
            .pool: [(10, 3000), (16, 7000), (24, 14000)],
        ]
        for (facility, steps) in prices {
            var state = museum(halls: 5)
            state.free = steps.reduce(0) { $0 + $1.0 }
            state.tickets = steps.reduce(0) { $0 + $1.1 }
            for (level, step) in steps.enumerated() {
                let price = MuseumRules.facilityPrice(facility, state: state)
                XCTAssertEqual(price, MuseumPrice(materials: step.0, tickets: step.1), "\(facility) \(level + 1) 級")
                XCTAssertTrue(MuseumRules.canUpgradeFacility(facility, state: state))
                XCTAssertTrue(MuseumRules.upgradeFacility(facility, state: &state))
                XCTAssertEqual(state.level(of: facility), level + 1)
            }
            XCTAssertEqual(state.tickets, 0)
            XCTAssertEqual(state.materials, 0)
            XCTAssertNil(MuseumRules.facilityPrice(facility, state: state), "最高 3 級")
            state.tickets = 99999
            state.free = 99
            XCTAssertFalse(MuseumRules.upgradeFacility(facility, state: &state))
            XCTAssertEqual(MuseumParams.standard.topLevel(of: facility), 3)
        }
    }

    func testUpgradeNeedsCollectedTickets() {
        var state = museum()
        state.free = 6
        state.tickets = 59
        state.sites[0]?.due = 500
        XCTAssertFalse(MuseumRules.canUpgradeFacility(.pantry, state: state), "等著收的門票不算")
        XCTAssertFalse(MuseumRules.upgradeFacility(.pantry, state: &state))
        MuseumIncome.collect(&state)
        XCTAssertTrue(MuseumRules.upgradeFacility(.pantry, state: &state))
        XCTAssertEqual(state.pantryLevel, 1)
    }

    // MARK: 飼料間

    func testPantryCutsWhatTheKeeperLeft() {
        var state = museum()
        XCTAssertEqual(MuseumCosts.feed(state), 12)
        let table: [(keeper: Int, pantry: Int, feed: Int, cut: Int)] = [
            (0, 1, 10, 20), (0, 2, 8, 35), (0, 3, 6, 50),
            (1, 0, 8, 30), (1, 1, 7, 44), (2, 2, 4, 67), (3, 0, 3, 70), (3, 1, 3, 76), (3, 3, 1, 85),
        ]
        for row in table {
            XCTAssertEqual(
                MuseumCosts.feed(state, keeperLevel: row.keeper, pantryLevel: row.pantry), row.feed,
                "飼育員 \(row.keeper) 級、飼料間 \(row.pantry) 級"
            )
            XCTAssertEqual(MuseumCosts.feedCut(keeperLevel: row.keeper, pantryLevel: row.pantry), row.cut)
        }
        state.pantryLevel = 2
        state.staff.keeper = MuseumStaff(level: 1, isHired: true)
        XCTAssertEqual(MuseumCosts.feed(state), 5, "126 × 70% × 65% = 57.3，零頭不收")
        XCTAssertEqual(MuseumCosts.feedCut(state), 54)
        XCTAssertEqual(MuseumCosts.feed(state, keeperLevel: 0), 8, "只換飼育員的級數，飼料間照現在的")
        XCTAssertEqual(MuseumCosts.pantrySaving(state), 1)
        XCTAssertEqual(closeDay(&state)?.feed, 5)
        XCTAssertEqual(state.log.last?.feed, 5)
        state.pantryLevel = 3
        XCTAssertEqual(MuseumCosts.pantrySaving(state), 0, "滿級沒有下一級")
    }

    /// 最會省的時候（兩個都滿級）飼料還是要付，不會變成 0 或負的。
    func testFeedNeverGoesToZeroByStacking() {
        var state = museum(halls: 5)
        for site in 0..<30 {
            var tank = MuseumTank(kind: .food, hall: site / 6, fish: ["D04", "D04", "V01"])
            tank.level = 2
            state.sites[site] = tank
        }
        let raw = MuseumCosts.feed(state, keeperLevel: 0, pantryLevel: 0)
        XCTAssertEqual(raw, 144)
        state.pantryLevel = 3
        state.staff.keeper = MuseumStaff(level: 3, isHired: true)
        XCTAssertEqual(MuseumCosts.feed(state), 21, "剩原本的 15%")
        XCTAssertEqual(MuseumCosts.feedCut(state), 85)
    }

    func testNextFacilityOffersPantryOnlyWhenItPaysBack() throws {
        // 兩隻海龜一隻河豚兩條孔雀魚：50 個十分之一張，飼料 5 張，升一級只省 1 張，60 張門票要 60 天才省得回來。
        var state = MuseumState(openedOn: firstDay)
        state.sites[0] = MuseumTank(kind: .food, hall: 0, fish: ["D04"])
        state.sites[1] = MuseumTank(kind: .food, hall: 0, fish: ["D04"])
        state.sites[2] = MuseumTank(kind: .food, hall: 0, fish: ["V01", "D01", "D02"])
        state.boothLevel = 3
        XCTAssertEqual(MuseumCosts.feed(state), 5)
        XCTAssertEqual(MuseumCosts.pantrySaving(state), 1)
        XCTAssertFalse(MuseumCosts.pantryIsWorth(state))
        XCTAssertEqual(MuseumGoal.nextFacility(state)?.facility, .filter, "不划算的時候不提飼料間")
        state.free = 6
        state.tickets = 60
        XCTAssertTrue(MuseumRules.canUpgradeFacility(.pantry, state: state), "不提也還是可以自己升")

        // 6 缸各一隻海龜一條孔雀魚：飼料 12 張，升一級省 2 張，30 天省得回來。
        var busy = museum()
        busy.boothLevel = 3
        busy.filterLevel = 3
        XCTAssertEqual(MuseumCosts.pantrySaving(busy), 2)
        XCTAssertTrue(MuseumCosts.pantryIsWorth(busy))
        let goal = try XCTUnwrap(MuseumGoal.nextFacility(busy))
        XCTAssertEqual(goal.facility, .pantry)
        XCTAssertEqual(goal.level, 1)
        XCTAssertEqual(goal.price, MuseumPrice(materials: 6, tickets: 60))
        busy.pantryLevel = 1
        XCTAssertEqual(MuseumCosts.pantrySaving(busy), 2)
        XCTAssertFalse(MuseumCosts.pantryIsWorth(busy), "2 級要 300 張，省 2 張要 150 天")
        XCTAssertNil(MuseumGoal.nextFacility(busy), "兩個館還不能蓋導覽板，其他都滿了")
    }

    // MARK: 導覽板

    func testBoardRaisesEveryTankThatHits() throws {
        var state = museum(halls: 3)
        state.staff.guide = MuseumStaff(level: 2, isHired: true)
        let plain = MuseumIncome.takings(state, guest: .photo)
        XCTAssertEqual([plain.bonus, plain.guide, plain.board], [14, 28, 0])
        XCTAssertEqual(MuseumIncome.hitSites(.photo, state: state), [0, 1, 2], "招牌缸在前，再來是導覽員帶的")

        for (level, extra) in [(1, 4), (2, 7), (3, 14)] {
            state.boardLevel = level
            let takings = MuseumIncome.takings(state, guest: .photo)
            XCTAssertEqual(takings.board, extra * 3, "\(level) 級：三缸各多 \(extra) 張")
            XCTAssertEqual([takings.bonus, takings.guide], [14, 28], "招牌缸和導覽員名下的不變")
            XCTAssertEqual(takings.total, plain.total + extra * 3)
        }

        // 導覽板算在對上的那幾缸頭上：收門票的時候跟著那一缸。
        state.boardLevel = 3
        let bill = try XCTUnwrap(closeDay(&state, guest: .photo))
        XCTAssertEqual(bill.takings.board, 42)
        XCTAssertEqual(state.due, bill.net)
        XCTAssertGreaterThan(state.sites[0]?.due ?? 0, state.sites[5]?.due ?? 0)
        XCTAssertEqual(state.sites[1]?.due, state.sites[0]?.due)
    }

    func testBoardDoesNothingWithoutAHit() {
        var state = museum(halls: 3)
        state.boardLevel = 3
        state.staff.guide = MuseumStaff(level: 3, isHired: true)
        let miss = MuseumIncome.takings(state, guest: .date)
        XCTAssertEqual(MuseumIncome.hitSites(.date, state: state), [], "沒有沉船，約會的人一缸都對不上")
        XCTAssertEqual([miss.bonus, miss.guide, miss.board], [0, 0, 0])

        // 沒請導覽員也有用：招牌缸對上就多賣。
        state.staff.guide = MuseumStaff()
        let alone = MuseumIncome.takings(state, guest: .photo)
        XCTAssertEqual([alone.bonus, alone.guide, alone.board], [14, 0, 14])
    }

    func testBoothCountsWhatTheBoardSells() {
        var state = museum(halls: 3)
        state.boardLevel = 3
        state.boothLevel = 3
        let takings = MuseumIncome.takings(state, guest: .photo)
        // 84 加兩成稱號 17、招牌 14、導覽板 14 = 129，售票亭 25%。
        XCTAssertEqual(takings.booth, 32)
        XCTAssertEqual(takings.total, 161)
    }

    // MARK: 表演池

    func testShowDayIsTheFirstOpenDayOfTheWeek() {
        var state = museum(halls: 5)
        XCTAssertNil(state.showWeek)
        XCTAssertTrue(MuseumIncome.isShowDay(firstDay, state: state, days: days), "這週還沒開過館")
        XCTAssertEqual(MuseumIncome.nextShowDay(from: firstDay, state: state, days: days), firstDay, "今天開館就是")

        _ = closeDay(&state, on: firstDay)
        XCTAssertEqual(state.showWeek, monday, "沒有表演池也記這一週開過館了")
        for day in [friday, saturday, sunday] {
            XCTAssertFalse(MuseumIncome.isShowDay(day, state: state, days: days), day)
            XCTAssertEqual(MuseumIncome.nextShowDay(from: day, state: state, days: days), nextMonday)
        }
        XCTAssertTrue(MuseumIncome.isShowDay(nextMonday, state: state, days: days), "跨週重置")
        XCTAssertTrue(MuseumIncome.isShowDay("2027-01-07", state: state, days: days), "新的一週哪一天開都算")
        XCTAssertFalse(MuseumIncome.isShowDay("2026-12-20", state: state, days: days), "時鐘倒退不算")
    }

    func testShowSellsMoreOnTheFirstOpenDayOnly() throws {
        var state = museum(halls: 5)
        XCTAssertEqual(try XCTUnwrap(closeDay(&state, on: saturday)).takings.show, 0, "沒有表演池")

        for (level, show) in [(1, 51), (2, 101), (3, 152)] {
            var copy = museum(halls: 5)
            copy.poolLevel = level
            let bill = try XCTUnwrap(closeDay(&copy, on: saturday))
            XCTAssertEqual(bill.takings.show, show, "\(level) 級：101 張的 \(level * 50)%")
            XCTAssertEqual(bill.tickets, 101 + show)
            XCTAssertEqual(copy.due, bill.net)
            XCTAssertEqual(copy.log.last?.show, show)
            XCTAssertEqual(copy.log.last?.gross, bill.gross)
            XCTAssertEqual(copy.showWeek, monday)
        }

        // 同一週第二個開館日不算。
        state = museum(halls: 5)
        state.poolLevel = 3
        XCTAssertEqual(try XCTUnwrap(closeDay(&state, on: firstDay)).takings.show, 152)
        for day in [friday, saturday, sunday] {
            let later = try XCTUnwrap(closeDay(&state, on: day))
            XCTAssertEqual(later.takings.show, 0, day)
            XCTAssertEqual(later.tickets, 101)
            XCTAssertEqual(state.log.last?.show, 0)
        }
        // 跨週重置。
        XCTAssertEqual(try XCTUnwrap(closeDay(&state, on: nextMonday)).takings.show, 152)
        XCTAssertEqual(state.showWeek, nextMonday)
    }

    /// 一週只記一、三、五的人每週拿到一場；只記週末的人也一樣。
    func testEveryWeekWithAnOpenDayGetsOneShow() throws {
        for offsets in [[0, 2, 4], [5, 6], [3]] {
            var state = museum(halls: 5)
            state.poolLevel = 2
            for week in 0..<4 {
                var shows: [Int] = []
                for offset in offsets {
                    let day = days.adding(days: week * 7 + offset, to: monday)
                    shows.append(try XCTUnwrap(closeDay(&state, on: day)).takings.show)
                }
                XCTAssertEqual(shows, [101] + Array(repeating: 0, count: offsets.count - 1), "第 \(week + 1) 週 \(offsets)")
            }
            XCTAssertEqual(state.log.map(\.show).reduce(0, +), 404)
        }
    }

    /// 整週沒開館就沒有特展，下一週也不會補成兩場。
    func testMissedWeekIsNotMadeUp() throws {
        var state = museum(halls: 5)
        state.poolLevel = 3
        _ = closeDay(&state, on: firstDay)
        // 下一週整週休館。
        state.today = MuseumDay(day: nextMonday)
        XCTAssertNil(MuseumIncome.settleBill(&state, today: "2027-01-11", days: days, guest: .date), "休館")
        XCTAssertEqual(state.showWeek, monday, "休館不算開過")
        let first = try XCTUnwrap(closeDay(&state, on: "2027-01-12"))
        XCTAssertEqual(first.takings.show, 152)
        let second = try XCTUnwrap(closeDay(&state, on: "2027-01-13"))
        XCTAssertEqual(second.takings.show, 0, "上一週沒辦的不會補")
    }

    /// 週中才蓋好表演池：那一週的第一個開館日已經過了，下週才有。
    func testPoolBuiltMidWeekWaitsForNextWeek() throws {
        var state = museum(halls: 5)
        _ = closeDay(&state, on: firstDay)
        state.poolLevel = 1
        XCTAssertEqual(try XCTUnwrap(closeDay(&state, on: friday)).takings.show, 0)
        XCTAssertEqual(try XCTUnwrap(closeDay(&state, on: nextMonday)).takings.show, 51)
    }

    func testShowIsItsOwnShareNotTimesBooth() {
        var state = museum(halls: 5)
        state.poolLevel = 2
        state.boothLevel = 3
        state.staff.clerk = MuseumStaff(level: 3, isHired: true)
        let usual = MuseumIncome.takings(state, guest: .date)
        let show = MuseumIncome.takings(state, guest: .date, show: true)
        XCTAssertEqual(usual.show, 0)
        XCTAssertEqual(show.show, 101, "算在還沒加售票亭的 101 張上")
        XCTAssertEqual([show.booth, show.clerk], [usual.booth, usual.clerk], "售票亭、售票員多賣的不變")
        XCTAssertEqual(show.total, usual.total + 101)
    }

    func testShopsSellMoreOnShowDay() {
        var state = museum(halls: 5)
        state.poolLevel = 3
        state.lots[0] = MuseumLot(kind: .lounge, level: 3)
        state.lots[1] = MuseumLot(kind: .gift, level: 3, stock: 2)
        let usual = MuseumIncome.bill(state, guest: .date)
        let show = MuseumIncome.bill(state, guest: .date, show: true)
        XCTAssertEqual(usual.lots, [3, 12, 0, 0, 0])
        XCTAssertEqual(show.lots, [8, 29, 0, 0, 0], "店照那天賣的 253 張算")
        XCTAssertEqual(show.gross, 253 + 37)
    }

    func testForecastByDateMatchesSettle() throws {
        var state = museum(halls: 5)
        state.poolLevel = 2
        state.boardLevel = 2
        state.pantryLevel = 1
        state.boothLevel = 1
        state.staff.guide = MuseumStaff(level: 1, isHired: true)
        state.lots[0] = MuseumLot(kind: .lounge)
        for (day, held) in [(friday, false), (saturday, true), (nextMonday, true)] {
            var copy = state
            // held：這一週（12/28 那週）已經開過館了。
            copy.showWeek = held ? monday : nil
            copy.today = MuseumDay(day: day, noSpend: true)
            let forecast = MuseumIncome.bill(copy, on: day, days: days)
            let done = try XCTUnwrap(
                MuseumIncome.settleBill(&copy, today: days.adding(days: 1, to: day), days: days)
            )
            XCTAssertEqual(done, forecast, day)
            XCTAssertEqual(copy.due, forecast.net, "每一份留下的加起來剛好是實收：" + day)
            XCTAssertEqual(forecast.takings.show > 0, day != saturday, "這週還沒開過館，今天開館就是特展日：" + day)
        }
    }

    /// 開銷比賣的多的特展日：一樣只扣到 0，存著的門票不動。
    func testShowDayStillOnlyChargesThatDay() throws {
        var state = MuseumState(openedOn: firstDay)
        state.halls = 5
        state.sites = Array(repeating: nil, count: 30)
        state.sites[0] = MuseumTank(kind: .food, hall: 0, fish: ["D01", "D02"])
        for (site, hall) in [(6, 1), (24, 4)] {
            var tank = MuseumTank(kind: .ride, hall: hall)
            tank.level = 2
            state.sites[site] = tank
        }
        state.poolLevel = 3
        state.tickets = 40
        let bill = try XCTUnwrap(closeDay(&state, on: saturday))
        XCTAssertEqual(bill.takings.show, 8, "5 張的 150%")
        XCTAssertEqual(bill.net, 0)
        XCTAssertGreaterThan(bill.waived, 0)
        XCTAssertEqual(state.tickets, 40)
        XCTAssertEqual(state.due, 0)
    }

    // MARK: 繁殖室

    func testNurseryCountsOpenDaysOnly() {
        var state = museum(halls: 5)
        XCTAssertNil(MuseumRules.daysToBaby(state), "還沒蓋")
        XCTAssertEqual(MuseumRules.nurseryRoom(state), 0)
        XCTAssertEqual(openDays(6, from: firstDay, state: &state), Array(repeating: nil, count: 6), "沒蓋不會生")

        state.nurseryLevel = 1
        XCTAssertEqual(MuseumRules.daysToBaby(state), 5)
        XCTAssertEqual(MuseumRules.nurseryRoom(state), 3)
        var born = openDays(4, from: "2027-02-01", state: &state)
        XCTAssertEqual(born, [nil, nil, nil, nil])
        XCTAssertEqual(state.breedDays, 4)
        XCTAssertEqual(MuseumRules.daysToBaby(state), 1)

        // 休館三天：天數不動。
        state.today = MuseumDay(day: "2027-02-05")
        XCTAssertNil(MuseumIncome.settleBill(&state, today: "2027-02-08", days: days))
        XCTAssertEqual(state.breedDays, 4)
        XCTAssertEqual(state.babies, [])

        born = openDays(1, from: "2027-02-08", state: &state)
        XCTAssertNotNil(born[0], "第 5 個開館日生")
        XCTAssertEqual(state.babies, [born[0]].compactMap { $0 })
        XCTAssertEqual(state.breedDays, 0)
        XCTAssertEqual(state.bornCount, 1)
        XCTAssertEqual(state.log.last?.born, born[0])
        XCTAssertEqual(state.log.last?.day, "2027-02-08")
        XCTAssertEqual(MuseumRules.nurseryRoom(state), 2)
    }

    func testHigherLevelBreedsFaster() {
        for (level, period) in [(1, 5), (2, 4), (3, 3)] {
            var state = museum(halls: 5)
            state.nurseryLevel = level
            let born = openDays(period * 2, from: "2027-02-01", state: &state)
            XCTAssertEqual(born.map { $0 == nil ? 0 : 1 }.reduce(0, +), 2, "\(level) 級")
            XCTAssertNotNil(born[period - 1])
            XCTAssertNotNil(born[period * 2 - 1])
            XCTAssertEqual(MuseumParams.standard.nurseryDays(level: level), period)
        }
    }

    /// 繁殖室滿了就先不生，天數停在該生的那一天；接走一隻，下一個開館日就生。
    func testFullNurseryWaitsAndLosesNothing() {
        var state = museum(halls: 5)
        state.nurseryLevel = 3
        _ = openDays(9, from: "2027-02-01", state: &state)
        XCTAssertEqual(state.babies.count, 3)
        XCTAssertEqual(MuseumRules.nurseryRoom(state), 0)

        let waiting = openDays(7, from: "2027-02-10", state: &state)
        XCTAssertEqual(waiting, Array(repeating: nil, count: 7))
        XCTAssertEqual(state.babies.count, 3, "不會超過 3 隻")
        XCTAssertEqual(state.bornCount, 3)
        XCTAssertEqual(state.breedDays, 3, "停在該生了，不會一直加")
        XCTAssertEqual(MuseumRules.daysToBaby(state), 0)

        let first = state.babies[0]
        XCTAssertTrue(MuseumRules.storeBaby(at: 0, state: &state))
        XCTAssertEqual(state.store, [first])
        let born = openDays(1, from: "2027-02-17", state: &state)
        XCTAssertNotNil(born[0], "有位子了，下一個開館日就生")
        XCTAssertEqual(state.babies.count, 3)
        XCTAssertEqual(state.bornCount, 4)
    }

    func testSameSaveBreedsTheSameFish() {
        var one = museum(halls: 5)
        one.nurseryLevel = 3
        var two = one
        XCTAssertEqual(
            openDays(9, from: "2027-02-01", state: &one), openDays(9, from: "2027-03-01", state: &two),
            "生哪一種照生過幾隻算，跟日期沒關係"
        )
        XCTAssertEqual(MuseumRules.nextBaby(one), MuseumRules.nextBaby(two))
        XCTAssertEqual(MuseumIncome.stableHash("baby0"), MuseumIncome.stableHash("baby0"))
        XCTAssertNotEqual(MuseumIncome.stableHash("baby0"), MuseumIncome.stableHash("baby1"))
    }

    func testBabiesAreFishYouOwnAndSometimesABigOne() {
        var state = museum(halls: 5)
        state.sites[1]?.fish = ["V01", "D04"]
        state.store = ["s101", "D10", "看不懂"]
        XCTAssertEqual(MuseumRules.ownedFish(state).map(\.id), ["D01", "V01", "D04", "D10", "s101"])
        XCTAssertEqual(MuseumRules.breedable(state).map(\.id), ["D01", "V01", "D10", "s101"], "平常不生大魚")
        XCTAssertEqual(MuseumRules.rareBabies(state).map(\.id), ["D04", "V03", "D11", "D07", "S03"])
        var four = state
        four.halls = 4
        XCTAssertEqual(MuseumRules.rareBabies(four).map(\.id), ["D04", "V03", "D11", "D07"], "深海館沒開沒有皇帶魚")

        for (level, low, high) in [(1, 20, 80), (2, 80, 160), (3, 130, 230)] {
            state.nurseryLevel = level
            var big = 0
            var seen: Set<String> = []
            for count in 0..<600 {
                state.bornCount = count
                guard let id = MuseumRules.nextBaby(state), let fish = MuseumFish.named(id) else {
                    return XCTFail("第 \(count) 隻生不出來")
                }
                seen.insert(id)
                if fish.size == .large {
                    big += 1
                    XCTAssertTrue(["D04", "V03", "D11", "D07", "S03"].contains(id))
                } else {
                    XCTAssertTrue(["D01", "V01", "D10", "s101"].contains(id), id)
                }
            }
            XCTAssertTrue((low...high).contains(big), "\(level) 級 600 隻裡大魚 \(big) 隻")
            XCTAssertEqual(seen.count, 9, "每一種都會出")
        }
    }

    func testOnlyBigFishOrNoFishAtAll() {
        var state = museum(halls: 5)
        state.nurseryLevel = 1
        for site in 0..<6 {
            state.sites[site]?.fish = ["D04"]
        }
        state.bornCount = 1
        XCTAssertEqual(MuseumRules.breedable(state).map(\.id), ["D04"], "館裡只有大魚就生那一種")
        XCTAssertNotNil(MuseumRules.nextBaby(state))

        for site in 0..<6 {
            state.sites[site]?.fish = []
        }
        state.nurseryLevel = 0
        state.bornCount = 0
        // 0 級沒有機會生大魚，館裡又沒有魚：生不出來。
        XCTAssertNil(MuseumRules.nextBaby(state))
    }

    func testPlaceBabyNeedsRoomAndCostsNothing() {
        var state = museum(halls: 5)
        state.nurseryLevel = 1
        state.babies = ["D04", "D01", "V01"]
        state.tickets = 7
        XCTAssertFalse(MuseumRules.placeBaby(at: 0, to: 0, state: &state), "4 格的缸已經用掉 4 格")
        XCTAssertFalse(MuseumRules.placeBaby(at: 0, to: 6, state: &state), "缸還沒修")
        XCTAssertFalse(MuseumRules.placeBaby(at: 3, to: 0, state: &state), "沒有這一隻")
        XCTAssertFalse(MuseumRules.storeBaby(at: -1, state: &state))
        XCTAssertEqual(state.babies, ["D04", "D01", "V01"])

        state.sites[6] = MuseumTank(kind: .ride, hall: 1)
        XCTAssertTrue(MuseumRules.placeBaby(at: 0, to: 6, state: &state))
        XCTAssertFalse(MuseumRules.placeBaby(at: 1, to: 6, state: &state), "河豚要 2 格，只剩 1 格")
        XCTAssertTrue(MuseumRules.placeBaby(at: 0, to: 6, state: &state))
        XCTAssertEqual(state.sites[6]?.fish, ["D04", "D01"])
        XCTAssertEqual(state.babies, ["V01"])
        XCTAssertTrue(MuseumRules.storeBaby(at: 0, state: &state))
        XCTAssertEqual(state.store, ["V01"])
        XCTAssertEqual(state.babies, [])
        XCTAssertEqual(state.tickets, 7, "接小魚不用門票")

        // 收起來的小魚之後照原本的規則放回缸裡，不用門票。
        state.sites[7] = MuseumTank(kind: .ride, hall: 1)
        XCTAssertTrue(MuseumRules.addFish("V01", to: 7, state: &state))
        XCTAssertEqual(state.tickets, 7)
        XCTAssertEqual(state.store, [])
    }

    /// 還在繁殖室的小魚不算人氣、不吃飼料。
    func testBabiesInTheNurseryDoNotCount() {
        var state = museum(halls: 5)
        let before = (MuseumIncome.popularity(state).total, MuseumCosts.feed(state))
        state.nurseryLevel = 3
        state.babies = ["D04", "D04", "D04"]
        XCTAssertEqual(MuseumIncome.popularity(state).total, before.0)
        XCTAssertEqual(MuseumCosts.feed(state), before.1)
    }

    // MARK: 下一樣

    func testNextSideIncludesLateFacilities() throws {
        var state = museum(halls: 5)
        state.lots = Array(repeating: MuseumLot(kind: .lounge, level: 3), count: 5)
        state.boothLevel = 3
        state.filterLevel = 3
        for kind in MuseumStaffKind.allCases {
            state.staff[kind] = MuseumStaff(level: 3, isHired: true)
        }
        state.pantryLevel = 3
        state.tickets = 100
        state.free = 0
        state.sites[0]?.due = 50
        var order: [String] = []
        while let side = MuseumGoal.nextSide(state) {
            guard case let .facility(goal) = side else { return XCTFail("只剩設施") }
            order.append("\(goal.facility.rawValue)\(goal.level)")
            XCTAssertEqual(goal.tickets, 150, "等著收的也算")
            XCTAssertEqual(goal.shortTickets, goal.price.tickets - 150)
            XCTAssertEqual(goal.shortMaterials, goal.price.materials)
            XCTAssertFalse(side.isReady)
            switch goal.facility {
            case .board: state.boardLevel += 1
            case .nursery: state.nurseryLevel += 1
            case .pool: state.poolLevel += 1
            default: return XCTFail("不該提 \(goal.facility)")
            }
        }
        XCTAssertEqual(
            order, ["board1", "board2", "nursery1", "pool1", "nursery2", "board3", "pool2", "nursery3", "pool3"],
            "門票最便宜的先"
        )
    }

    // MARK: 存檔

    func testSaveKeepsLateFacilities() throws {
        var state = museum(halls: 5)
        state.pantryLevel = 1
        state.boardLevel = 2
        state.nurseryLevel = 3
        state.poolLevel = 3
        state.babies = ["D01", "s101"]
        state.breedDays = 2
        state.bornCount = 9
        _ = closeDay(&state, on: saturday)
        XCTAssertEqual(state.babies.count, 3)
        let read = try JSONDecoder().decode(MuseumState.self, from: JSONEncoder().encode(state))
        XCTAssertEqual(read, state)
        XCTAssertEqual(read.log.last?.show, 152)
        XCTAssertEqual(read.log.last?.born, state.babies.last)
        XCTAssertEqual(read.bornCount, 10)
        XCTAssertEqual(read.showWeek, monday)
    }

    func testOldSaveHasNoLateFacilities() throws {
        var state = museum(halls: 5)
        state.tickets = 345
        state.boothLevel = 2
        _ = closeDay(&state, on: saturday)
        let data = try JSONEncoder().encode(state)
        var json = try XCTUnwrap(JSONSerialization.jsonObject(with: data) as? [String: Any])
        let keys = ["pantryLevel", "boardLevel", "nurseryLevel", "poolLevel", "babies", "breedDays", "bornCount", "showWeek"]
        for key in keys {
            XCTAssertNotNil(json.removeValue(forKey: key), key)
        }
        var logs = try XCTUnwrap(json["log"] as? [[String: Any]])
        XCTAssertNotNil(logs[0].removeValue(forKey: "show"))
        XCTAssertNil(logs[0]["born"], "沒生就不寫")
        json["log"] = logs
        let read = try JSONDecoder().decode(MuseumState.self, from: JSONSerialization.data(withJSONObject: json))
        XCTAssertNil(read.showWeek, "舊存檔讀出來是這週還沒辦過")
        XCTAssertTrue(MuseumIncome.isShowDay(sunday, state: read, days: days))
        state.showWeek = nil
        XCTAssertEqual(read, state, "少了這幾欄就是都還沒蓋，其他都在")
        XCTAssertEqual(
            [read.pantryLevel, read.boardLevel, read.nurseryLevel, read.poolLevel, read.breedDays, read.bornCount],
            [0, 0, 0, 0, 0, 0]
        )
        XCTAssertEqual(read.babies, [])
        XCTAssertEqual(read.log.last?.show, 0)
        XCTAssertNil(read.log.last?.born)
        XCTAssertEqual(read.schemaVersion, MuseumState.currentSchema, "不用換版本號")
        XCTAssertEqual(read.tickets, 345)
        XCTAssertEqual(read.boothLevel, 2)
    }

    func testBrokenLateFieldsAreRepaired() throws {
        let json = """
        {"tickets":77,"halls":5,"pantryLevel":9,"boardLevel":-2,"nurseryLevel":2,"poolLevel":"壞了",
        "babies":["D01",7,"D04","V01","D02"],"breedDays":99,"bornCount":-5,"showWeek":"壞了"}
        """
        let read = try JSONDecoder().decode(MuseumState.self, from: Data(json.utf8))
        XCTAssertEqual(read.tickets, 77)
        XCTAssertEqual([read.pantryLevel, read.boardLevel, read.nurseryLevel, read.poolLevel], [3, 0, 2, 0])
        XCTAssertEqual(read.babies, ["D01", "D04", "V01"], "壞掉的跳過，最多留 3 隻")
        XCTAssertEqual(read.breedDays, 4, "最多到該生的那一天")
        XCTAssertEqual(read.bornCount, 0)
        XCTAssertNil(read.showWeek, "壞掉的日期不留，不然可能永遠比今天大")

        let none = try JSONDecoder().decode(
            MuseumState.self, from: Data(#"{"halls":5,"babies":["D01"],"breedDays":3}"#.utf8)
        )
        XCTAssertEqual(none.babies, [], "沒蓋繁殖室不會有小魚")
        XCTAssertEqual(none.breedDays, 0)
    }
}
