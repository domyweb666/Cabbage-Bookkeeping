@testable import FinanceCore
import XCTest

// 經營水族館：目錄、拿材料、換日收門票、客人、買魚、存檔容錯、舊玩家轉換。
// 修缸、升級、換材料、開館布置、星等的數字由 MuseumGoldenTests 跟試玩版逐步比對；舊存檔怎麼接上在 MuseumTakeoverTests。

private let days = Days.taipei
private let firstDay = "2026-12-23"

/// 一筆自己記的。written 是哪一天打開來記的，不給就是紀錄的那一天。
private func row(
    _ category: String = "飲食", on day: String = firstDay, written: String? = nil, minute: Int = 0,
    amount: Int = 100, fixed: FixedOrigin? = nil
) -> Txn {
    let kind = Categories.named(category)
    let noon = days.date(of: written ?? day) ?? Date(timeIntervalSince1970: 0)
    return Txn(
        fields: TxnFields(type: kind.kind, amount: amount, occurredOn: day, categoryId: kind.id),
        createdAt: noon.addingTimeInterval(Double(minute) * 60), timeZone: "Asia/Taipei", fixed: fixed
    )
}

private func fresh() -> MuseumState {
    MuseumState(openedOn: firstDay)
}

@discardableResult
private func credit(
    _ state: inout MuseumState, _ rows: [Txn], today: String = firstDay, reconciliations: [Reconciliation] = []
) -> Int {
    MuseumRules.creditEntries(&state, today: today, transactions: rows, reconciliations: reconciliations, days: days)
        .reduce(0) { $0 + $1.count }
}

private func decode<Value: Decodable>(_ type: Value.Type, _ json: String) throws -> Value {
    try JSONDecoder().decode(type, from: Data(json.utf8))
}

final class MuseumCatalogTests: XCTestCase {
    func testFishCatalog() {
        XCTAssertEqual(Set(MuseumFish.all.map(\.id)), Set(Fish.all.map(\.id)), "圖鑑 21 種都要能進館")
        XCTAssertEqual(MuseumFish.all.count, 21, "代號不能重複")
        XCTAssertEqual(MuseumFish.little.count, 67, "每個支出分類一種記帳小魚")
        XCTAssertEqual(MuseumFish.named("D09")?.home, .fun, "神仙魚喜歡珊瑚礁")
        XCTAssertEqual(MuseumFish.named("D09")?.size, .medium)
        XCTAssertEqual(MuseumFish.named("F01")?.size, .small)
        let deep: [(String, MuseumSize)] = [("S01", .small), ("S02", .medium), ("S03", .large)]
        for (id, size) in deep {
            XCTAssertEqual(MuseumFish.named(id)?.size, size, id)
            XCTAssertEqual(MuseumFish.named(id)?.home, .ride, id)
            XCTAssertEqual(MuseumFish.named(id)?.source, .lastHall, id)
        }
        XCTAssertNil(MuseumFish.named("Z99"))
    }

    func testLittleFishLikesItsGroup() {
        func home(_ name: String) -> MuseumKind? {
            MuseumFish.littleID(of: Categories.named(name)).flatMap { MuseumFish.named($0) }?.home
        }
        XCTAssertEqual(home("早餐"), .food)
        XCTAssertEqual(home("停車"), .ride)
        XCTAssertEqual(home("電影"), .fun)
        XCTAssertEqual(home("衣服"), .shop)
        XCTAssertNil(home("房租"), "住家不屬四大類，沒有偏好")
        XCTAssertEqual(MuseumFish.littleID(of: Categories.named("早餐")), "s101")
        XCTAssertNil(MuseumFish.littleID(of: Categories.named("薪水")), "收入沒有記帳小魚")
        XCTAssertTrue(MuseumFish.little.allSatisfy { $0.size == .small && $0.source == .met })
    }

    func testDecorPrices() {
        let params = MuseumParams.standard
        XCTAssertEqual(
            Set(params.decorTickets.keys).union([Decor.shipID]), Set(Decor.all.map(\.id)), "八種造景都要有票價"
        )
        XCTAssertNil(params.decorTickets[Decor.shipID], "沉船只看 shipTickets")
        let state = fresh()
        let costs = Decor.all.map { MuseumRules.decorCost($0.id, state) }
        XCTAssertEqual(costs, [18, 18, 24, 36, 36, 48, 60, 72])
        XCTAssertNil(MuseumRules.decorCost("G99", state))
    }

    func testParamsLineUp() {
        let params = MuseumParams.standard
        XCTAssertEqual(params.halls.map(\.stars), [1, 3, 4, 5, 5], "開館看星等，不收材料")
        XCTAssertEqual(params.halls.map(\.tickets), [0, 300, 1000, 4000, 9000])
        XCTAssertEqual(params.pieceTickets, [30, 50, 80, 110, 150, 180])
        XCTAssertEqual(params.pieceTickets.reduce(0, +), 600)
        XCTAssertEqual(params.pieceTickets.count, MuseumPiece.allCases.count, "還一期亮一塊，要一樣多")
        XCTAssertEqual(params.stars.count, 4, "2 到 5 星")
        XCTAssertEqual(MuseumRefit.allCases.map { MuseumTakeover.refitPrice($0) }, [200, 400, 800])
        XCTAssertEqual(params.swap, 3)
        XCTAssertEqual(MuseumState().free, 6, "開局 6 份自選，剛好修一缸")
        XCTAssertEqual(MuseumState().mats, MuseumMats())
        XCTAssertEqual(MuseumState().tickets, 20)
        XCTAssertEqual(params.halls.map(\.tankTickets), [10, 50, 300, 1000, 2500])
        XCTAssertEqual(params.upgradeMaterials.count, params.capacity.count - 1, "升級次數要跟格子級數對上")
        XCTAssertEqual(params.upgradeTickets.map(\.count), [5, 5], "每一館都要有升級價")
    }
}

final class MuseumRulesTests: XCTestCase {
    // MARK: 記帳拿材料

    func testEntriesGiveTwoOneOneThenNothing() {
        var state = fresh()
        let rows = [
            row("飲食", minute: 0), row("交通", minute: 1), row("娛樂", minute: 2), row("購物", minute: 3),
        ]
        XCTAssertEqual(credit(&state, Array(rows.prefix(1))), 2, "第 1 筆 2 份")
        XCTAssertEqual(credit(&state, Array(rows.prefix(2))), 1, "第 2 筆 1 份")
        XCTAssertEqual(credit(&state, Array(rows.prefix(3))), 1, "第 3 筆 1 份")
        XCTAssertEqual(credit(&state, rows), 0, "第 4 筆開始沒有")
        XCTAssertEqual(state.mats, MuseumMats(food: 2, ride: 1, fun: 1), "照那一筆的類別給")
        XCTAssertEqual(state.free, 6, "開局那 6 份自選沒動")
    }

    func testCategoryDecidesMaterial() {
        let expected: [(String, MuseumKind)] = [("飲食", .food), ("計程車", .ride), ("旅行", .fun), ("美妝", .shop)]
        for (name, kind) in expected {
            var state = fresh()
            let before = state.mats[kind]
            credit(&state, [row(name)])
            XCTAssertEqual(state.mats[kind], before + 2, name)
        }
        for name in ["房租", "醫療", "薪水", "其他"] {
            var state = fresh()
            credit(&state, [row(name)])
            XCTAssertEqual(state.free, 6 + 2, "\(name) 給自選")
            XCTAssertEqual(state.mats, fresh().mats, name)
        }
    }

    func testCallerCanMapItsOwnCategories() {
        var state = fresh()
        let gains = MuseumRules.creditEntries(
            &state, today: firstDay, transactions: [row("房租")], days: days, kindOf: { _ in .shop }
        )
        XCTAssertEqual(gains, [MuseumGain(kind: .shop, count: 2)], "自己新增的分類可以由 App 決定")
    }

    func testOrderFollowsCreatedAtAndAmountDoesNotMatter() {
        var state = fresh()
        credit(&state, [row("交通", minute: 9, amount: 5000), row("飲食", minute: 1, amount: 1)])
        XCTAssertEqual(state.mats.food, 2, "先記的那筆拿 2 份，不管清單順序和金額")
        XCTAssertEqual(state.mats.ride, 1)
    }

    func testOnlyEntriesWrittenTodayCount() {
        var state = fresh()
        var deleted = row()
        deleted.deletedAt = deleted.createdAt
        let posted = row("居住", fixed: FixedOrigin(itemId: UUID(), period: "2026-12", isYearly: false))
        let old = row(on: firstDay, written: "2026-12-22")
        XCTAssertEqual(credit(&state, [deleted, posted, old]), 0, "刪掉的、固定支出、昨天記的都不算")
        XCTAssertNil(state.today, "沒有拿到就不算有記帳")
        XCTAssertEqual(credit(&state, [row(on: "2026-12-20", written: firstDay)]), 2, "今天補記以前的算今天")
    }

    func testReconcileAdjustmentDoesNotCount() {
        var state = fresh()
        let fix = row("其他")
        let check = Reconciliation(
            ledgerId: nil, day: firstDay, balance: 0, bookNet: 0, difference: -100, adjustmentId: fix.id,
            createdAt: fix.createdAt
        )
        XCTAssertEqual(credit(&state, [fix], reconciliations: [check]), 0, "補差額那一筆不算")
        XCTAssertEqual(credit(&state, [fix, row(minute: 1)], reconciliations: [check]), 2, "自己記的照算第 1 筆")
    }

    func testRerunAndDeleteDoNotGiveMore() {
        var state = fresh()
        let first = row(minute: 0)
        let second = row(minute: 1)
        XCTAssertEqual(credit(&state, [first, second]), 3)
        let saved = state
        XCTAssertEqual(credit(&state, [first, second]), 0, "重跑不多發")
        XCTAssertEqual(credit(&state, []), 0)
        XCTAssertEqual(credit(&state, [second, row(minute: 5)]), 0, "刪掉再記不多發")
        XCTAssertEqual(state, saved)
    }

    func testNoSpend() {
        var state = fresh()
        XCTAssertEqual(MuseumRules.creditNoSpend(&state, today: firstDay, days: days), 4)
        XCTAssertEqual(MuseumRules.creditNoSpend(&state, today: firstDay, days: days), 0, "一天一次")
        XCTAssertEqual(credit(&state, [row()]), 0, "按過之後再記不再給")
        XCTAssertEqual(state.free, 6 + 4)
        XCTAssertEqual(credit(&state, [row(on: "2026-12-24")], today: "2026-12-24"), 2, "隔天照常")
        XCTAssertEqual(MuseumRules.creditNoSpend(&state, today: "2026-12-24", days: days), 0, "已經記過帳不能按")
    }

    func testReconcileOncePerWeek() {
        var state = fresh()
        XCTAssertEqual(MuseumRules.creditReconcile(&state, day: "2026-12-23", days: days), 5)
        XCTAssertEqual(MuseumRules.creditReconcile(&state, day: "2026-12-27", days: days), 0, "同一週的週日")
        XCTAssertEqual(MuseumRules.creditReconcile(&state, day: "2026-12-28", days: days), 5, "下週一")
        XCTAssertEqual(MuseumRules.creditReconcile(&state, day: "2026-12-23", days: days), 0, "日期倒退不多給")
        XCTAssertNil(state.today, "只對帳不算有記帳")
    }

    func testMonthCloseOncePerMonth() {
        var state = fresh()
        XCTAssertEqual(MuseumRules.creditMonthClose(&state, month: "2026-12", on: "2026-12-31"), 0, "還沒過完")
        XCTAssertEqual(MuseumRules.creditMonthClose(&state, month: "2026-12", on: "2027-01-01"), 10)
        XCTAssertEqual(MuseumRules.creditMonthClose(&state, month: "2026-12-01", on: "2027-01-02"), 0, "同一個月只給一次")
        XCTAssertEqual(state.free, 6 + 10)
    }

    // MARK: 買魚、沉船、搬家

    func testDeepFishNeedsLastHallUnlessAlreadyOwned() {
        var state = fresh()
        state.tickets = 9999
        XCTAssertFalse(MuseumRules.addFish("S01", to: 0, state: &state), "深海館還沒開買不到")
        state.store = ["S01"]
        XCTAssertTrue(MuseumRules.addFish("S01", to: 0, state: &state), "本來就有的可以直接放")
        XCTAssertEqual(state.tickets, 9999, "收起來的不用門票")
        XCTAssertTrue(state.store.isEmpty)
        state.halls = 5
        XCTAssertTrue(MuseumRules.addFish("S01", to: 0, state: &state), "開了深海館就買得到")
        XCTAssertEqual(state.tickets, 9989)
    }

    func testLittleFishNeedsToBeMet() {
        var state = fresh()
        XCTAssertFalse(MuseumRules.addFish("s101", to: 0, state: &state), "沒遇到過買不到")
        XCTAssertTrue(MuseumRules.addFish("s101", to: 0, state: &state, met: ["s101"]))
        XCTAssertEqual(state.tickets, 10)
        XCTAssertFalse(MuseumRules.addFish("Z99", to: 0, state: &state, met: ["Z99"]), "不認得的不能買")
    }

    func testFishWithoutPreferenceAddsPopularityOnly() {
        var state = fresh()
        state.sites[0] = MuseumTank(kind: .food, hall: 0, fish: ["D01", "s118"])
        XCTAssertEqual(MuseumIncome.score(at: 0, state: state)?.popularity, 4, "房租的小魚不算喜歡這裡")
        state.sites[0] = MuseumTank(kind: .food, hall: 0, fish: ["D01", "s101"])
        XCTAssertEqual(MuseumIncome.score(at: 0, state: state)?.popularity, 5, "早餐的小魚喜歡海藻林")
        state.sites[0] = MuseumTank(kind: .food, hall: 0, fish: ["D01", "D01"])
        XCTAssertEqual(MuseumIncome.score(at: 0, state: state)?.popularity, 4, "同一種放兩條不算兩種")
    }

    func testFreeShip() {
        var state = fresh()
        state.freeShips = 1
        XCTAssertEqual(MuseumRules.shipCost(state), 0)
        XCTAssertTrue(MuseumRules.addShip(to: 0, state: &state))
        XCTAssertEqual(state.tickets, 20)
        XCTAssertEqual(state.freeShips, 0)
        XCTAssertEqual(MuseumRules.shipCost(state), 60, "只免費一艘")
    }

    // MARK: 造景

    func testEveryDecorCanBeBoughtOnce() {
        for decor in Decor.all {
            var state = fresh()
            guard let cost = MuseumRules.decorCost(decor.id, state) else {
                XCTFail("\(decor.id) 沒有票價")
                continue
            }
            state.sites[0]?.level = 2
            state.tickets = cost - 1
            let poor = state
            XCTAssertFalse(MuseumRules.addDecor(decor.id, to: 0, state: &state), "\(decor.id) 差一張買不起")
            XCTAssertEqual(state, poor, "買不起什麼都不動")

            state.tickets = cost * 2
            XCTAssertTrue(MuseumRules.addDecor(decor.id, to: 0, state: &state), decor.id)
            XCTAssertEqual(state.tickets, cost)
            XCTAssertEqual(state.tank(at: 0).map { MuseumRules.decorUsed($0) }, 1)
            let placed = state
            XCTAssertFalse(MuseumRules.addDecor(decor.id, to: 0, state: &state), "\(decor.id) 同一種只能放一個")
            XCTAssertEqual(state, placed)
        }
    }

    func testDecorRoomGrowsWithTheTank() {
        var state = fresh()
        state.tickets = 9999
        state.free = 99
        XCTAssertTrue(MuseumRules.addDecor("G01", to: 0, state: &state))
        XCTAssertFalse(MuseumRules.addDecor("G02", to: 0, state: &state), "小缸只放得下一個")
        XCTAssertFalse(MuseumRules.addShip(to: 0, state: &state), "沉船也占一個")
        XCTAssertTrue(MuseumRules.upgrade(at: 0, state: &state))
        XCTAssertEqual(state.tank(at: 0)?.decor, ["G01"], "變大造景還在")
        XCTAssertTrue(MuseumRules.addDecor(Decor.shipID, to: 0, state: &state))
        XCTAssertEqual(state.tank(at: 0)?.hasShip, true)
        XCTAssertFalse(MuseumRules.addDecor("G02", to: 0, state: &state))
        XCTAssertTrue(MuseumRules.upgrade(at: 0, state: &state))
        XCTAssertTrue(MuseumRules.addDecor("G08", to: 0, state: &state))
        XCTAssertEqual(state.tank(at: 0)?.decor, ["G01", "G08"], "照放的先後")
        XCTAssertFalse(MuseumRules.addDecor("G02", to: 0, state: &state), "最大也只有三個")
        XCTAssertFalse(MuseumRules.addDecor("G02", to: 1, state: &state), "沒有缸不能放")
        XCTAssertFalse(MuseumRules.addDecor("G02", to: 99, state: &state))
    }

    func testStoredDecorIsFree() {
        var state = fresh()
        state.tickets = 18
        XCTAssertTrue(MuseumRules.addDecor("G01", to: 0, state: &state))
        XCTAssertFalse(MuseumRules.takeDecor("G02", from: 0, state: &state), "沒放的不能收")
        XCTAssertFalse(MuseumRules.takeDecor("G01", from: 1, state: &state), "沒有缸")
        XCTAssertTrue(MuseumRules.takeDecor("G01", from: 0, state: &state))
        XCTAssertEqual(state.tank(at: 0)?.decor, [])
        XCTAssertEqual(state.decorStock, ["G01": 1])
        XCTAssertEqual(state.tickets, 0, "收起來不退門票")
        XCTAssertEqual(MuseumRules.decorCost("G01", state), 0)
        XCTAssertTrue(MuseumRules.addDecor("G01", to: 0, state: &state), "收著的不用門票")
        XCTAssertEqual(state.decorStock, [:])
        XCTAssertEqual(MuseumRules.decorCost("G01", state), 18, "下一個照買")
    }

    func testShipCanBeStored() {
        var state = fresh()
        state.tickets = 60
        XCTAssertFalse(MuseumRules.takeDecor(Decor.shipID, from: 0, state: &state))
        XCTAssertTrue(MuseumRules.addDecor(Decor.shipID, to: 0, state: &state))
        XCTAssertEqual(state.tickets, 0)
        XCTAssertTrue(MuseumRules.takeDecor(Decor.shipID, from: 0, state: &state))
        XCTAssertEqual(state.tank(at: 0)?.hasShip, false)
        XCTAssertEqual(state.freeShips, 1)
        XCTAssertEqual(state.decorStock, [:], "沉船不記在這裡")
        XCTAssertTrue(MuseumRules.addShip(to: 0, state: &state))
        XCTAssertEqual(state.freeShips, 0)
    }

    func testDecorDoesNotChangePopularityOrTickets() {
        var plain = fresh()
        plain.sites[0]?.level = 2
        plain.today = MuseumDay(day: firstDay, credited: 1)
        var decorated = plain
        for id in ["G01", "G06", "G08"] {
            decorated.decorStock[id] = 1
            XCTAssertTrue(MuseumRules.addDecor(id, to: 0, state: &decorated))
        }
        XCTAssertEqual(MuseumIncome.score(at: 0, state: decorated), MuseumIncome.score(at: 0, state: plain))
        for guest in MuseumGuest.allCases {
            XCTAssertEqual(
                MuseumIncome.takings(decorated, guest: guest), MuseumIncome.takings(plain, guest: guest), guest.rawValue
            )
            var first = plain
            var second = decorated
            XCTAssertEqual(
                MuseumIncome.settle(&first, today: "2026-12-24", days: days, guest: guest),
                MuseumIncome.settle(&second, today: "2026-12-24", days: days, guest: guest), guest.rawValue
            )
        }
    }

    func testDecorMovesWithTheTank() {
        var state = fresh()
        state.tickets = 18
        XCTAssertTrue(MuseumRules.addDecor("G02", to: 0, state: &state))
        XCTAssertTrue(MuseumRules.move(from: 0, to: 4, state: &state))
        XCTAssertEqual(state.tank(at: 4)?.decor, ["G02"])
    }

    func testMoveKeepsPriceStarAndTickets() {
        var state = fresh()
        state.halls = 2
        state.sites += Array(repeating: nil, count: 6)
        state.sites[6] = MuseumTank(kind: .fun, hall: 1, fish: ["V02"])
        state.sites[6]?.due = 7
        XCTAssertTrue(MuseumRules.setStar(6, state: &state))
        XCTAssertTrue(MuseumRules.move(from: 6, to: 0, state: &state))
        XCTAssertEqual(state.star, 0, "招牌跟著缸走")
        XCTAssertEqual(state.tank(at: 0)?.due, 7, "還沒收的門票跟著缸走")
        XCTAssertEqual(MuseumRules.upgradePrice(at: 0, state: state)?.tickets, 150, "搬到淺海館不會變便宜")
        XCTAssertEqual(MuseumRules.upgradePrice(at: 6, state: state)?.tickets, 50)
        XCTAssertFalse(MuseumRules.move(from: 0, to: 12, state: &state), "還沒開的館不能搬去")
        XCTAssertFalse(MuseumRules.setStar(3, state: &state), "空的缸位不能當招牌")
    }

    func testNeighborsDoNotChangePopularity() {
        var state = fresh()
        state.sites[1] = MuseumTank(kind: .food, hall: 0, fish: ["D04"])
        XCTAssertEqual(MuseumIncome.score(at: 1, state: state)?.reasons, [], "隔壁同一種也不扣")
        XCTAssertEqual(MuseumIncome.score(at: 1, state: state)?.popularity, 9)
        state.sites[2] = MuseumTank(kind: .ride, hall: 0, fish: ["D10"])
        XCTAssertEqual(MuseumIncome.score(at: 1, state: state)?.popularity, 9, "隔壁不同種也不加")
        XCTAssertEqual(MuseumIncome.score(at: 0, state: state)?.reasons, [.mix], "放對環境的魚照樣加")
        XCTAssertEqual(MuseumIncome.popularities(state), [5, 9, 2, 0, 0, 0])
        XCTAssertNil(MuseumIncome.score(at: 3, state: state))
    }

    func testPaymentUsesOwnKindThenFreeAndNeverSwaps() {
        var state = fresh()
        state.mats = MuseumMats(food: 3, ride: 3, fun: 5, shop: 1)
        state.free = 2
        let plan = MuseumRules.payment(4, of: .shop, from: state)
        XCTAssertEqual(plan.use, MuseumMats(shop: 1), "別種不會自動拿去換")
        XCTAssertEqual(plan.free, 2)
        XCTAssertEqual(plan.short, 1)
        XCTAssertEqual(MuseumRules.payment(3, of: .shop, from: state).short, 0)
        let any = MuseumRules.payment(9, of: nil, from: state)
        XCTAssertEqual(any.use, MuseumMats(food: 3, ride: 2, fun: 4), "哪一種都收時一份一份從最多的拿，一樣多拿前面的")
        XCTAssertEqual(any.free, 0)
    }

    func testSwapThreeOfAKindForOneFree() {
        var state = fresh()
        state.mats = MuseumMats(food: 2, ride: 7)
        XCTAssertFalse(MuseumRules.canSwap(.food, state: state))
        XCTAssertFalse(MuseumRules.swap(.food, state: &state), "2 份不夠換")
        XCTAssertEqual(state.mats.food, 2)
        XCTAssertTrue(MuseumRules.swap(.ride, state: &state))
        XCTAssertTrue(MuseumRules.swap(.ride, state: &state))
        XCTAssertFalse(MuseumRules.swap(.ride, state: &state), "剩 1 份")
        XCTAssertEqual(state.mats, MuseumMats(food: 2, ride: 1))
        XCTAssertEqual(state.free, 6 + 2)
    }
}

final class MuseumIncomeTests: XCTestCase {
    func testRecordedDayLeavesTicketsUntilCollected() {
        var state = fresh()
        credit(&state, [row()])
        XCTAssertEqual(MuseumIncome.settle(&state, today: firstDay, days: days), 0, "今天還沒過完")
        XCTAssertEqual(MuseumIncome.settle(&state, today: "2026-12-24", days: days), 5)
        XCTAssertEqual(state.tickets, 20, "收了才入帳")
        XCTAssertEqual(state.due, 5)
        XCTAssertEqual(MuseumIncome.settle(&state, today: "2026-12-24", days: days), 0, "重跑不重複")
        XCTAssertEqual(MuseumIncome.collect(&state), [5, 0, 0, 0, 0, 0])
        XCTAssertEqual(state.tickets, 25)
        XCTAssertEqual(MuseumIncome.collect(&state).reduce(0, +), 0)
    }

    func testDaysAwayGiveNothingAndTicketsDoNotExpire() {
        var state = fresh()
        XCTAssertEqual(MuseumIncome.settle(&state, today: "2026-12-30", days: days), 0, "沒記就沒有")
        MuseumRules.creditNoSpend(&state, today: "2026-12-30", days: days)
        XCTAssertEqual(MuseumIncome.settle(&state, today: "2027-03-01", days: days, guest: .date), 5, "隔兩個月也只算有記的那天")
        XCTAssertEqual(MuseumIncome.settle(&state, today: "2027-06-01", days: days), 0)
        XCTAssertEqual(state.due, 5, "不過期")
    }

    func testCreditSettlesPreviousDayFirst() {
        var state = fresh()
        credit(&state, [row()])
        credit(&state, [row(on: "2026-12-25")], today: "2026-12-25")
        XCTAssertEqual(state.due, 5, "忘了先叫換日，前一天的門票也不會不見")
        XCTAssertEqual(state.lastDay, firstDay)
        XCTAssertEqual(state.today?.day, "2026-12-25")
    }

    func testClockGoingBackGivesNothing() {
        var state = fresh()
        credit(&state, [row(on: "2026-12-25")], today: "2026-12-25")
        XCTAssertEqual(credit(&state, [row(on: "2026-12-24")], today: "2026-12-24"), 0, "手上那天還沒過完")
        XCTAssertEqual(MuseumIncome.settle(&state, today: "2026-12-24", days: days), 0)
        MuseumIncome.settle(&state, today: "2026-12-26", days: days, guest: .date)
        let saved = state
        XCTAssertEqual(credit(&state, [row(on: "2026-12-25")], today: "2026-12-25"), 0, "結算過的日子不再給")
        XCTAssertEqual(MuseumRules.creditNoSpend(&state, today: "2026-12-25", days: days), 0)
        XCTAssertEqual(MuseumIncome.settle(&state, today: "2026-12-26", days: days), 0)
        XCTAssertEqual(state, saved)
    }

    func testStarDoublesOnlyThatTank() {
        var state = fresh()
        state.sites[2] = MuseumTank(kind: .fun, hall: 0, fish: ["D11"])
        state.star = 2
        XCTAssertEqual(MuseumIncome.takings(state, guest: .photo), MuseumTakings(base: 14, bonus: 9, extra: 0))
        XCTAssertEqual(MuseumIncome.takings(state, guest: .school).total, 14, "沒對上照賣")
        credit(&state, [row()])
        XCTAssertEqual(MuseumIncome.settle(&state, today: "2026-12-24", days: days, guest: .photo), 23)
        XCTAssertEqual(MuseumIncome.collect(&state), [5, 0, 18, 0, 0, 0])
    }

    func testWhatGuestsWant() {
        var tank = MuseumTank(kind: .food, hall: 0, fish: ["D01", "D02", "D01"])
        XCTAssertFalse(MuseumIncome.wants(.school, tank: tank), "只有兩種")
        tank.fish.append("V01")
        XCTAssertTrue(MuseumIncome.wants(.school, tank: tank))
        XCTAssertFalse(MuseumIncome.wants(.photo, tank: tank))
        XCTAssertFalse(MuseumIncome.wants(.date, tank: tank))
        tank.hasShip = true
        XCTAssertTrue(MuseumIncome.wants(.date, tank: tank))
        tank.fish = []
        XCTAssertFalse(MuseumIncome.wants(.date, tank: tank), "空缸沒有人看")
    }

    func testGuestIsStable() {
        XCTAssertEqual(MuseumIncome.stableHash(""), 0xcbf2_9ce4_8422_2325)
        XCTAssertEqual(MuseumIncome.stableHash("foobar"), 0x8594_4171_f739_67e8, "FNV-1a 的標準答案")
        let state = fresh()
        XCTAssertEqual(MuseumIncome.guest(on: firstDay, state: state, days: days), .school)
        XCTAssertEqual(MuseumIncome.guest(on: "2026-12-24", state: state, days: days), .school)
        var counts: [MuseumGuest: Int] = [:]
        for index in 2..<367 {
            let day = days.adding(days: index, to: firstDay)
            counts[MuseumIncome.guest(on: day, state: state, days: days), default: 0] += 1
        }
        for guest in MuseumGuest.allCases {
            XCTAssertGreaterThan(counts[guest] ?? 0, 90, "一年裡三種客人要差不多：\(counts)")
        }
    }
}

final class MuseumStorageTests: XCTestCase {
    func testRoundTrip() throws {
        var state = fresh()
        credit(&state, [row(), row("交通", minute: 1)])
        state.store = ["S03", "D05"]
        state.sites[3] = MuseumTank(kind: .shop, hall: 0, fish: ["F02"])
        state.sites[3]?.due = 4
        state.sites[3]?.hasShip = true
        state.sites[3]?.level = 2
        state.sites[3]?.decor = ["G08", "G01"]
        state.star = 3
        state.lastDay = "2026-12-22"
        state.lastReconcileWeek = "2026-12-21"
        state.closedMonths = ["2026-11"]
        state.decor = ["G07"]
        state.decorStock = ["G02": 2]
        state.freeShips = 1
        state.paid = 3
        state.refits = [.lamp, .carpet]
        state.extraDue = 9
        state.isVeteran = true
        state.introSeen = true
        state.starsSeen = 2
        let data = try JSONEncoder().encode(state)
        XCTAssertEqual(try JSONDecoder().decode(MuseumState.self, from: data), state)
    }

    func testMissingFieldsUseInitialValues() throws {
        XCTAssertEqual(try decode(MuseumState.self, "{}"), MuseumState())
        let state = try decode(MuseumState.self, #"{"tickets":77}"#)
        XCTAssertEqual(state.tickets, 77)
        XCTAssertEqual(state.sites, MuseumState().sites)
    }

    func testBrokenFieldOnlyLosesItself() throws {
        let state = try decode(MuseumState.self, """
        {"tickets":"壞了","free":-3,"mats":{"food":-2,"ride":5,"fun":"x"},"halls":2,"star":99,
        "today":{"day":"zzz","credited":1},"lastDay":"9999","store":["D05",7,"未來魚"],"closedMonths":5,"decor":["G01"],
        "sites":[{"kind":"food","hall":0,"level":9,"fish":["D01","未來魚",3],"due":-8},null,"壞掉的缸",
        {"kind":"未來缸","hall":88,"fish":["D02"]}]}
        """)
        XCTAssertEqual(state.tickets, 20, "壞一欄用初值")
        XCTAssertEqual(state.free, 0, "負數夾到 0")
        XCTAssertEqual(state.mats, MuseumMats(ride: 5))
        XCTAssertEqual(state.halls, 2)
        XCTAssertEqual(state.sites.count, 12, "缸位要跟館數對上")
        XCTAssertEqual(state.star, 0)
        XCTAssertNil(state.today, "壞掉的日期留著會永遠拿不到材料")
        XCTAssertNil(state.lastDay)
        XCTAssertEqual(state.store, ["D05", "未來魚"])
        XCTAssertEqual(state.closedMonths, [])
        XCTAssertEqual(state.decor, ["G01"])
        XCTAssertEqual(state.decorStock, ["G01": 1], "沒有這一格，以前買過的各收著一個")
        XCTAssertEqual(state.sites[0]?.fish, ["D01", "未來魚"])
        XCTAssertEqual(state.sites[0]?.level, 2)
        XCTAssertEqual(state.sites[0]?.due, 0)
        XCTAssertNil(state.sites[2])
        XCTAssertEqual(state.sites[3]?.fish, ["D02"], "缸的種類讀不懂，魚還在")
        XCTAssertNil(MuseumRules.upgradePrice(at: 0, state: state))
        XCTAssertEqual(MuseumRules.upgradePrice(at: 3, state: state)?.tickets, 2000)
    }

    func testUnknownDecorIsDropped() throws {
        let state = try decode(MuseumState.self, """
        {"decorStock":{"G01":2,"G02":"壞了","G03":-1,"G04":0,"G07":3,"G99":1,"G05":9223372036854775807},
        "sites":[{"kind":"food","hall":0,"level":2,"fish":[],"decor":["G99","G01","G01",5,"G07","G02","G03","G04"]},
        {"kind":"ride","hall":0,"level":1,"fish":[],"hasShip":true,"decor":["G08","G01"]},
        {"kind":"fun","hall":0,"fish":["V02"],"decor":"壞了"},{"kind":"shop","hall":0,"fish":["F02"]}]}
        """)
        XCTAssertEqual(state.decorStock, ["G01": 2, "G05": 1_000_000_000], "不認得的、壞的、0 個的不留")
        XCTAssertEqual(state.sites[0]?.decor, ["G01", "G02", "G03"], "不認得的、重複的、放不下的都丟掉")
        XCTAssertEqual(state.sites[1]?.decor, ["G08"], "沉船占一個")
        XCTAssertEqual(state.sites[2]?.decor, [])
        XCTAssertEqual(state.sites[2]?.fish, ["V02"], "造景壞了，魚還在")
        XCTAssertEqual(state.sites[3]?.decor, [], "舊存檔的缸沒有這一格")
    }

    func testUnknownFishIsHarmless() {
        var state = fresh()
        state.sites[0] = MuseumTank(kind: .food, hall: 0, fish: ["D01", "未來魚"])
        XCTAssertEqual(MuseumIncome.score(at: 0, state: state)?.popularity, 2)
        XCTAssertEqual(state.sites[0].map { MuseumRules.room(in: $0) }, 2, "先算 1 格")
        XCTAssertTrue(MuseumRules.takeFish(at: 1, from: 0, state: &state))
        XCTAssertFalse(MuseumRules.addFish("未來魚", to: 0, state: &state))
        XCTAssertEqual(state.store, ["未來魚"], "放不進去也不能不見")
    }

    func testHugeNumbersDoNotOverflow() throws {
        var state = try decode(MuseumState.self, #"{"tickets":9223372036854775807,"free":9223372036854775807}"#)
        XCTAssertEqual(MuseumRules.creditReconcile(&state, day: firstDay, days: days), 5)
        XCTAssertEqual(state.tickets, 1_000_000_000)
    }

    func testMissingHallsFollowSites() throws {
        let nulls = Array(repeating: "null", count: 13).joined(separator: ",")
        let state = try decode(MuseumState.self, "{\"sites\":[\(nulls)]}")
        XCTAssertEqual(state.halls, 3)
        XCTAssertEqual(state.sites.count, 18)
    }
}

final class MuseumUpgradeTests: XCTestCase {
    private func old() -> AquariumState {
        var state = AquariumState()
        AquariumRules.start(&state, on: "2026-11-01")
        state.pearlsEarned = 95
        state.pearlsSpent = 50
        state.lastPearlWeek = "2026-12-21"
        state.closedMonths = ["2026-11": "2026-12-01"]
        for id in ["D02", "D05", "S02"] {
            state.visits[id] = FishVisit(times: 1, first: "2026-12-01", last: "2026-12-01")
        }
        state.settled = ["D01": "2026-12-05", "V03": "2026-12-06"]
        state.guests = [NightGuest(night: "2026-12-22", spot: "x", fish: "D08", clueFish: nil, clue: nil)]
        state.decor = ["G07": "2026-12-10", "G01": "2026-12-09"]
        return state
    }

    func testOldPlayer() {
        let state = MuseumUpgrade.convert(old(), on: firstDay)
        XCTAssertEqual(state.tickets, 20 + 45, "手上的珍珠一顆換一張")
        XCTAssertEqual(state.store, ["D05", "V03", "D08", "S02"], "小丑魚、孔雀魚已經在第一缸；沒揭曉的也算來過")
        XCTAssertEqual(state.sites[0]?.fish, ["D02", "D01"])
        XCTAssertEqual(state.decor, ["G01", "G07"])
        XCTAssertEqual(state.freeShips, 1, "買過沉船的免費放一艘")
        XCTAssertEqual(state.decorStock, ["G01": 1], "沉船以外的也免費放一次")
        XCTAssertEqual(state.openedOn, firstDay)
        var next = state
        XCTAssertTrue(MuseumRules.addDecor("G01", to: 0, state: &next))
        XCTAssertEqual(next.tickets, state.tickets, "以前買過的不用門票")
        XCTAssertEqual(MuseumRules.decorCost("G01", next), 18, "只免費一次")
        XCTAssertEqual(MuseumRules.creditReconcile(&next, day: firstDay, days: days), 0, "這週對帳已經拿過珍珠")
        XCTAssertEqual(MuseumRules.creditMonthClose(&next, month: "2026-11", on: firstDay), 0, "月結也拿過了")
        XCTAssertTrue(MuseumRules.addFish("S02", to: 0, state: &next), "舊玩家的深海魚可以直接放")
    }

    func testKeptFishOnlyCountsOwnFish() {
        XCTAssertEqual(
            Set(MuseumUpgrade.keptFish(from: old())), ["D01", "D02", "D05", "D08", "S02", "V03"],
            "以前就有的小丑魚、孔雀魚照算"
        )
        XCTAssertEqual(MuseumUpgrade.keptFish(from: AquariumState()), [], "開館送的兩種不算以前的魚")
        var state = AquariumState()
        state.settled = ["D05": "2026-12-05"]
        XCTAssertEqual(MuseumUpgrade.keptFish(from: state), ["D05"])
        XCTAssertEqual(MuseumUpgrade.convert(state, on: firstDay).store, ["D05"])
    }

    func testFixedTankKeepsAnemone() {
        var state = old()
        state.opened[SpecialTank.fixed.rawValue] = "2026-12-01"
        XCTAssertTrue(MuseumUpgrade.convert(state, on: firstDay).store.contains("F01"))
        XCTAssertFalse(MuseumUpgrade.convert(old(), on: firstDay).store.contains("F01"))
    }

    func testConvertsOnlyOnce() {
        let source = old()
        var state = MuseumUpgrade.museum(nil, from: source, on: firstDay)
        XCTAssertEqual(state, MuseumUpgrade.convert(source, on: firstDay))
        credit(&state, [row()])
        XCTAssertEqual(MuseumUpgrade.museum(state, from: source, on: "2026-12-24"), state, "換過就不再換")
    }

    func testNewPlayerGetsFreshMuseum() {
        XCTAssertEqual(MuseumUpgrade.convert(AquariumState(), on: firstDay), fresh())
    }

    func testOldSaveJSON() throws {
        // 第 1 版存檔：遇到過的在 met，每月訪客在 visitors。
        let source = try decode(AquariumState.self, """
        {"startedOn":"2026-10-01","pearlsEarned":12,"hatched":{"D03":"2026-10-20"},"met":{"D06":"2026-10-21"},
        "visitors":{"2026-10":{"kind":"puffer","stayed":true}},"opened":{"fixed":"2026-10-05"},
        "decor":{"G02":"2026-10-06"},"schemaVersion":1}
        """)
        let state = MuseumUpgrade.convert(source, on: firstDay)
        XCTAssertEqual(state.store, ["V01", "D03", "D06", "F01"])
        XCTAssertEqual(state.tickets, 32)
        XCTAssertEqual(state.freeShips, 0)
    }
}
