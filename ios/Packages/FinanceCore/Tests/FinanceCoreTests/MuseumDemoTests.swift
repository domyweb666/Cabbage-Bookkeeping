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
        XCTAssertGreaterThanOrEqual(museum.paid, 4, "開了珊瑚館，至少還了 4 期")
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
        XCTAssertEqual(MuseumTakeover.debt(adopted, today: today, days: days).open, 1)
        XCTAssertEqual(MuseumTakeover.intro(mid), .letter)
    }

    func testRichCanOpenTheThirdHall() throws {
        let content = make(.rich)
        var museum = try XCTUnwrap(content.state.museum)
        XCTAssertEqual(museum.halls, 2)
        XCTAssertEqual(museum.paid, 6, "欠款還完了")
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
