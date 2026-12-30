@testable import FinanceCore
import XCTest

/// 畫面測試靠 MuseumDemo 走每一頁，這裡先確認條件真的成立。
final class MuseumDemoTests: XCTestCase {
    private let days = Days.taipei
    private let today = MuseumDemo.today

    private func make(_ demo: MuseumDemo) -> MuseumDemo.Content {
        demo.content(today: today, days: days)
    }

    func testStartHasNothing() {
        let content = make(.start)
        XCTAssertTrue(content.transactions.isEmpty)
        XCTAssertEqual(content.state, AquariumState())
    }

    func testMidHasTicketsAndWrongStar() throws {
        let museum = try XCTUnwrap(make(.mid).state.museum)
        XCTAssertEqual(museum.halls, 2)
        XCTAssertGreaterThanOrEqual(museum.paid, 4, "開了珊瑚館，至少裝了 4 樣")
        XCTAssertTrue(museum.sites.contains { $0 == nil }, "還有壞掉的缸可以修")
        XCTAssertGreaterThan(museum.due, 0, "有門票可以收")
        XCTAssertGreaterThanOrEqual(museum.tickets, 50, "手上的門票夠在珊瑚館修一缸")
        let guest = MuseumIncome.guest(on: today, state: museum, days: days)
        XCTAssertEqual(guest, .date)
        XCTAssertEqual(museum.tank(at: 7)?.hasShip, true, "沉船一定要放成")
        XCTAssertEqual(museum.freeShips, 0)
        XCTAssertFalse(MuseumIncome.starHits(guest, state: museum), "招牌沒對上")
        XCTAssertTrue(
            museum.sites.compactMap { $0 }.contains { MuseumIncome.wants(guest, tank: $0) }, "有別缸可以換"
        )
        let short = MuseumKind.allCases.map { MuseumRules.payment(6, of: $0, from: museum).short }
        XCTAssertEqual(short.first, 0, "海藻夠蓋一缸")
        XCTAssertGreaterThan(short.last ?? 0, 0, "貝殼不夠")
    }

    /// 空地的畫面測試認的條件：紀念品店有 2 份貨、補得了也升得起，珊瑚館的空地蓋得起。
    func testLotsHasAShopAndAnEmptyLot() throws {
        let museum = try XCTUnwrap(make(.lots).state.museum)
        let guest = MuseumIncome.guest(on: today, state: museum, days: days)
        XCTAssertTrue(MuseumRules.lotsAreOpen(museum))
        XCTAssertEqual(museum.lot(at: 0), MuseumLot(kind: .gift, level: 1, stock: 2))
        XCTAssertNil(museum.lot(at: 1))
        XCTAssertTrue(MuseumRules.canBuildLot(at: 1, state: museum), "珊瑚館的空地蓋得起")
        XCTAssertEqual(MuseumRules.restockable(at: 0, state: museum), 4, "補得到滿")
        XCTAssertTrue(MuseumRules.canUpgradeLot(at: 0, state: museum))
        XCTAssertGreaterThan(MuseumIncome.bill(museum, guest: guest).shop, 0, "結算單要有店賣的")
        XCTAssertGreaterThan(MuseumIncome.ticketsPerItem(at: 0, state: museum, guest: guest), 0)
        guard case let .lot(goal)? = MuseumGoal.nextSide(museum) else { return XCTFail("下一樣要是空地") }
        XCTAssertEqual(goal.hall, 1)
        XCTAssertNil(goal.kind)

        // 畫面測試的走法：蓋小吃部、補一份。
        var next = museum
        XCTAssertTrue(MuseumRules.buildLot(.snack, at: 1, state: &next))
        XCTAssertEqual(next.tickets, museum.tickets - 200)
        XCTAssertEqual(MuseumRules.restock(at: 1, state: &next), 1)
        // 紀念品店補滿、升級之後還改得起。
        XCTAssertEqual(MuseumRules.restock(at: 0, items: 4, state: &next), 4)
        XCTAssertTrue(MuseumRules.upgradeLot(at: 0, state: &next))
        XCTAssertTrue(MuseumRules.canChangeLot(to: .lounge, at: 0, state: next))
    }

    /// 休息區 2 級、小吃部沒貨，手上沒有貨可以補。
    func testLotsOutHasNothingToRestock() throws {
        let museum = try XCTUnwrap(make(.lotsOut).state.museum)
        XCTAssertEqual(museum.lot(at: 0), MuseumLot(kind: .lounge, level: 2))
        XCTAssertEqual(museum.lot(at: 1), MuseumLot(kind: .snack, level: 1))
        XCTAssertEqual(MuseumRules.restockable(at: 1, state: museum), 0)
        XCTAssertGreaterThan(MuseumRules.restockRoom(at: 1, state: museum), 0)
    }

    /// 畫面測試認的條件：lotsOut 的空地都蓋了、一位都還沒請，館上面那一條是一樣設施（最便宜）。
    func testLotsOutNextSideIsAFacility() throws {
        var museum = try XCTUnwrap(make(.lotsOut).state.museum)
        MuseumIncome.collect(&museum)
        guard case .facility? = MuseumGoal.nextSide(museum) else { return XCTFail("下一樣要是設施") }
    }

    /// 員工的畫面測試認的條件：一位都沒請，館上面那一條是請採購員，門票夠請、培訓、請走再請回來。
    func testStaffDemoCanHireTheBuyer() throws {
        var museum = try XCTUnwrap(make(.staff).state.museum)
        MuseumIncome.collect(&museum)
        XCTAssertTrue(MuseumRules.staffIsOpen(museum))
        XCTAssertEqual(MuseumCosts.salary(museum), 0)
        for kind in MuseumStaffKind.allCases {
            XCTAssertEqual(museum.staff[kind].level, 0, kind.rawValue)
            XCTAssertTrue(MuseumRules.canHire(kind, state: museum), kind.rawValue)
        }
        guard case let .staff(goal)? = MuseumGoal.nextSide(museum) else { return XCTFail("下一樣要是員工") }
        XCTAssertEqual(goal.kind, .buyer)
        XCTAssertTrue(goal.isHire)
        XCTAssertGreaterThan(museum.lot(at: 0)?.stock ?? 0, 0, "店有貨，那一條才不會先說沒貨")

        let before = museum.tickets
        XCTAssertTrue(MuseumRules.hire(.buyer, state: &museum))
        XCTAssertTrue(MuseumRules.train(.buyer, state: &museum))
        XCTAssertTrue(MuseumRules.dismiss(.buyer, state: &museum))
        XCTAssertTrue(MuseumRules.hire(.buyer, state: &museum))
        XCTAssertEqual(museum.tickets, before - 100 - 200 - 100)
        XCTAssertEqual(museum.staff[.buyer], MuseumStaff(level: 2, isHired: true))
        XCTAssertTrue(MuseumRules.canHire(.clerk, state: museum), "還請得起售票員")
    }

    /// 打開 app 才換日：售票員把門票收進來，採購員補一份貝殼。換完沒有門票等著收。
    func testStaffOnDemoSettlesWhenOpened() throws {
        var museum = try XCTUnwrap(make(.staffOn).state.museum)
        XCTAssertEqual(museum.today?.day, "2026-12-22", "昨天還沒換日")
        XCTAssertEqual(museum.today?.isRecorded, true)
        XCTAssertEqual(museum.due, 0)
        XCTAssertEqual(museum.duty(of: .clerk), 2)
        XCTAssertEqual(museum.duty(of: .guide), 0, "導覽員請走了")
        XCTAssertEqual(museum.staff[.guide].level, 2, "等級留著")
        XCTAssertTrue(MuseumRules.canHire(.guide, state: museum), "請得回來")
        XCTAssertTrue(MuseumRules.canTrain(.keeper, state: museum))

        let tickets = museum.tickets
        let shells = museum.mats[.shop]
        let bill = try XCTUnwrap(MuseumIncome.settleBill(&museum, today: today, days: days))
        XCTAssertGreaterThan(bill.collected, 0, "售票員代收")
        XCTAssertEqual(bill.collected, bill.net)
        XCTAssertEqual(museum.tickets, tickets + bill.collected)
        XCTAssertEqual(museum.due, 0, "沒有門票等著收")
        XCTAssertEqual(bill.restocked.reduce(0, +), 1, "採購員補一份")
        XCTAssertEqual(museum.mats[.shop], shells - 1)
        XCTAssertGreaterThan(bill.salary, 0)
        XCTAssertEqual(bill.net, bill.gross - bill.feed - bill.power - bill.salary)

        // 今天的結算單：採購員會再補，店照算；薪水有一行。
        let guest = MuseumIncome.guest(on: today, state: museum, days: days)
        let next = MuseumIncome.bill(museum, guest: guest)
        XCTAssertEqual(next.salary, MuseumCosts.salary(museum))
        XCTAssertEqual(MuseumRules.buyerPlan(museum).first, 1)
        XCTAssertGreaterThan(next.shop, 0)
    }

    /// 後面四樣設施的畫面測試認的條件：開到第 5 館、四樣都有等級、繁殖室滿了、今天開館是特展日、導覽板有多賣。
    func testLateDemoHasFacilitiesBabiesAndShowDay() throws {
        var museum = try XCTUnwrap(make(.late).state.museum)
        XCTAssertEqual(museum.halls, 5)
        XCTAssertEqual(museum.sites.count, 30)
        for facility in MuseumFacility.allCases {
            XCTAssertGreaterThan(museum.level(of: facility), 0, facility.rawValue)
        }
        XCTAssertEqual(museum.babies.count, 3)
        XCTAssertEqual(MuseumRules.nurseryRoom(museum), 0)
        XCTAssertEqual(MuseumRules.daysToBaby(museum), 0, "滿了，在等位子")
        XCTAssertTrue(MuseumIncome.isShowDay(today, state: museum, days: days), "這一週還沒辦過特展")
        let bill = MuseumIncome.bill(museum, on: today, days: days)
        XCTAssertGreaterThan(bill.takings.show, 0, "特展多賣的")
        XCTAssertGreaterThan(bill.takings.board, 0, "導覽板多賣的")
        XCTAssertGreaterThan(bill.shop, 0)
        XCTAssertEqual(bill.net, bill.tickets + bill.shop - bill.feed - bill.power - bill.salary)
        XCTAssertTrue(MuseumRules.canUpgradeFacility(.pantry, state: museum), "飼料間升得起")

        // 畫面測試的走法：第一隻放進淺海館第一個放得下的缸，第二隻收起來。
        let site = try XCTUnwrap(museum.sites.indices.first { index in
            museum.tank(at: index).map { MuseumRules.room(in: $0) >= 1 } ?? false
        })
        XCTAssertTrue(MuseumRules.placeBaby(at: 0, to: site, state: &museum))
        XCTAssertTrue(MuseumRules.storeBaby(at: 0, state: &museum))
        XCTAssertEqual(museum.babies.count, 1)

        let quiet = try XCTUnwrap(make(.lateQuiet).state.museum)
        XCTAssertFalse(MuseumIncome.isShowDay(today, state: quiet, days: days), "這一週辦過了")
        XCTAssertTrue(quiet.babies.isEmpty)
        XCTAssertEqual(MuseumRules.daysToBaby(quiet), 4)
    }

    /// 只開淺海館：有開銷、有那一條，還不能請人。
    func testOneHallDemoCannotHireYet() throws {
        let museum = try XCTUnwrap(make(.oneHall).state.museum)
        XCTAssertEqual(museum.halls, 1)
        XCTAssertGreaterThanOrEqual(museum.tankCount, 3)
        XCTAssertTrue(MuseumCosts.isCharging(museum))
        XCTAssertFalse(MuseumRules.staffIsOpen(museum))
    }

    func testVeteranIsAnOldSaveWithTheSameMuseum() throws {
        let old = try XCTUnwrap(make(.veteran).state.museum)
        let mid = try XCTUnwrap(make(.mid).state.museum)
        XCTAssertNil(old.takeoverOn, "還沒補上接手日")
        XCTAssertEqual(old.sites, mid.sites, "缸和魚跟 mid 一樣")
        XCTAssertEqual(old.tickets, mid.tickets)
        let adopted = MuseumUpgrade.museum(old, from: AquariumState(), on: today)
        XCTAssertEqual(MuseumTakeover.intro(adopted), .veteranNote)
        XCTAssertEqual(adopted.halls, 2, "開過的珊瑚館還在")
        XCTAssertEqual(MuseumTakeover.stars(adopted), 1)
        XCTAssertEqual(MuseumTakeover.setup(adopted).nextPiece, .sign)
        XCTAssertEqual(MuseumTakeover.intro(mid), .letter)
    }

    func testRichCanOpenTheThirdHall() throws {
        let content = make(.rich)
        var museum = try XCTUnwrap(content.state.museum)
        XCTAssertEqual(museum.halls, 2)
        XCTAssertEqual(museum.paid, 6, "六樣都裝了")
        XCTAssertEqual(MuseumTakeover.stars(museum), 4, "洄游館要 4 星")
        MuseumIncome.collect(&museum)
        XCTAssertTrue(MuseumRules.canOpenHall(museum))
        XCTAssertEqual(
            MonthClose.pending(today: today, state: content.state, transactions: content.transactions, days: days),
            "2026-11", "看得到月結的入口"
        )
    }

    /// 造景的畫面測試靠這些：八種都看得到，每一館第一缸還有位子，也還買得起。
    func testRichShowsEveryDecor() throws {
        var museum = try XCTUnwrap(make(.rich).state.museum)
        let tanks = museum.sites.compactMap { $0 }
        XCTAssertEqual(Set(tanks.flatMap(\.decor)).count, Decor.all.count - 1)
        let star = try XCTUnwrap(museum.tank(at: museum.star))
        XCTAssertTrue(star.hasShip)
        XCTAssertEqual(MuseumRules.decorUsed(star), 3, "招牌缸放滿")
        XCTAssertEqual(star.level, 2)
        XCTAssertGreaterThanOrEqual(MuseumRules.room(in: star), 0)
        XCTAssertEqual(museum.decorStock, [:])
        XCTAssertEqual(museum.freeShips, 0)
        for site in [0, 6] {
            XCTAssertEqual(museum.tank(at: site).map { MuseumRules.decorUsed($0) }, 0)
            for decor in Decor.all {
                var next = museum
                XCTAssertTrue(MuseumRules.addDecor(decor.id, to: site, state: &next), decor.id)
            }
        }
        XCTAssertTrue(MuseumRules.upgrade(at: 6, state: &museum), "第一缸付得起變大")
    }

    func testUpgradeStillHasTheOldAquarium() {
        let old = make(.upgrade).state
        XCTAssertNil(old.museum)
        XCTAssertTrue(old.hasStarted)
        let museum = MuseumUpgrade.museum(old.museum, from: old, on: today)
        XCTAssertEqual(museum.tickets, 55, "35 顆珍珠加開館送的 20 張")
        XCTAssertEqual(museum.store.count, 7)
    }

    /// 最後一天發的材料，跟那天的紀錄對得上；今天還沒記，也還沒對帳。
    func testRecordsMatchTheMuseum() throws {
        for demo in [MuseumDemo.mid, .rich] {
            let content = make(demo)
            var museum = try XCTUnwrap(content.state.museum)
            XCTAssertEqual(museum.lastDay, "2026-12-22", demo.rawValue)
            XCTAssertNil(museum.today, demo.rawValue)
            XCTAssertTrue(MuseumRules.creditEntries(
                &museum, today: today, transactions: content.transactions, reconciliations: content.reconciliations,
                days: days
            ).isEmpty, "今天還沒記")
            XCTAssertFalse(content.reconciliations.isEmpty)
            XCTAssertFalse(Reconcile.doneThisWeek(
                content.reconciliations, ledger: Ledger.mainID, today: today, days: days
            ))
            XCTAssertEqual(MuseumRules.creditReconcile(&museum, day: today, days: days), 5)
        }
    }

    // MARK: - 記一筆前先說拿幾份

    private func row(_ minute: Int) -> Txn {
        let noon = days.date(of: today) ?? Date(timeIntervalSince1970: 0)
        return Txn(
            fields: TxnFields(type: .expense, amount: 100, occurredOn: today, categoryId: Categories.named("飲食").id),
            createdAt: noon.addingTimeInterval(Double(minute) * 60), timeZone: "Asia/Taipei"
        )
    }

    func testNextGainMatchesWhatIsCredited() {
        var state = MuseumState(openedOn: today)
        var rows: [Txn] = []
        for minute in 0..<5 {
            let count = MuseumRules.entryCount(today: today, transactions: rows, reconciliations: [], days: days)
            let promised = MuseumRules.nextGain(state, today: today, written: count)
            rows.append(row(minute))
            let got = MuseumRules.creditEntries(&state, today: today, transactions: rows, days: days)
            XCTAssertEqual(got.reduce(0) { $0 + $1.count }, promised, "第 \(minute + 1) 筆")
        }
    }

    func testNextGainAfterDeletingOrNoSpend() {
        var state = MuseumState(openedOn: today)
        MuseumRules.creditEntries(&state, today: today, transactions: [row(0)], days: days)
        XCTAssertEqual(MuseumRules.nextGain(state, today: today, written: 0), 0, "刪掉再記不會多拿")
        XCTAssertEqual(MuseumRules.nextGain(state, today: today, written: 1), 1)
        XCTAssertEqual(MuseumRules.nextGain(state, today: "2026-12-24", written: 0), 2, "隔天重算")

        var none = MuseumState(openedOn: today)
        MuseumRules.creditNoSpend(&none, today: today, days: days)
        XCTAssertEqual(MuseumRules.nextGain(none, today: today, written: 0), 0)
    }

    func testCategoryKind() throws {
        XCTAssertEqual(MuseumKind(category: Categories.named("早餐")), .food)
        XCTAssertEqual(MuseumKind(category: Categories.named("交通")), .ride)
        XCTAssertEqual(MuseumKind(category: Categories.named("電影")), .fun)
        XCTAssertEqual(MuseumKind(category: Categories.named("購物")), .shop)
        XCTAssertNil(MuseumKind(category: Categories.named("居住")))
        XCTAssertNil(MuseumKind(category: Categories.named("薪水")))

        var book = CategoryBook()
        let id = UUID()
        XCTAssertTrue(book.add("模型", icon: "circle.fill", kind: .expense, id: id, at: Date(timeIntervalSince1970: 0)))
        XCTAssertNil(MuseumKind(category: try XCTUnwrap(book.find(id))), "沒選算在哪一組就是自選")
        book.setBidGroup(.shopping, for: id)
        XCTAssertEqual(MuseumKind(category: try XCTUnwrap(book.find(id))), .shop)
    }
}
