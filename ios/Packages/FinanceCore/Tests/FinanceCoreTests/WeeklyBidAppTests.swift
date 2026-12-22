@testable import FinanceCore
import XCTest

// 每週喊價接進 app 的地基：存檔、揭曉收尾、再記一筆還剩多少、自訂分類算在哪一組、畫面測試的假資料。
// 規則本身的測試在 WeeklyBidTests。2026-12-21 是週一。

private let days = Days.taipei
private let mainLedger = Ledger.mainID
private let monday = "2026-12-21"
private let epoch = Date(timeIntervalSince1970: 0)

private func row(
    _ amount: Int, on day: String, _ categoryId: UUID = Categories.named("飲食").id, ledger: UUID? = nil,
    oneOff: Bool = false
) -> Txn {
    Txn(
        fields: TxnFields(type: .expense, amount: amount, occurredOn: day, categoryId: categoryId, isOneOff: oneOff),
        createdAt: days.date(of: day) ?? epoch, timeZone: "Asia/Taipei", ledgerId: ledger
    )
}

private func input(_ rows: [Txn], _ today: String, book: CategoryBook = CategoryBook()) -> WeeklyBidInput {
    WeeklyBidInput(transactions: rows, ledger: mainLedger, book: book, days: days, today: today)
}

/// 喊吃喝中的那一級：1,890。
private func foodBid(_ week: String = monday) -> WeeklyBid {
    WeeklyBid(
        weekStart: week, group: .food, ledgerId: mainLedger, usual: 2300, limits: WeeklyBidRules.limits(usual: 2300),
        level: .medium, placedOn: week
    )
}

/// 連續四天各花 amount。
private func fourDays(_ amount: Int, from week: String = monday) -> [Txn] {
    (0..<4).map { row(amount, on: days.adding(days: $0, to: week)) }
}

// MARK: - 存檔

final class WeeklyBidSaveTests: XCTestCase {
    func testRoundTripInsideTheAquarium() throws {
        var state = AquariumState()
        state.startedOn = "2026-12-01"
        state.bids.current = foodBid("2026-12-14")
        _ = WeeklyBidRules.reveal(in: &state, input(fourDays(100, from: "2026-12-14"), monday))
        state.bids.current = foodBid()
        WeeklyBidRules.markNoSpend(&state.bids, on: monday)
        let back = try JSONDecoder().decode(AquariumState.self, from: JSONEncoder().encode(state))
        XCTAssertEqual(back, state)
        XCTAssertEqual(back.bids.history.count, 1)
        XCTAssertEqual(back.bids.fishCounts, ["B02": 1])
        XCTAssertEqual(back.schemaVersion, 2)
    }

    /// 喊價以前的存檔：讀得到，喊價是空的。
    func testOldStateHasNoBids() throws {
        let old = Data(#"{"startedOn":"2026-12-01","pearlsEarned":5,"schemaVersion":2}"#.utf8)
        let state = try JSONDecoder().decode(AquariumState.self, from: old)
        XCTAssertEqual(state.startedOn, "2026-12-01")
        XCTAssertEqual(state.pearls, 5)
        XCTAssertEqual(state.bids, WeeklyBidState())
    }

    /// 喊價那一欄壞了，只丟那一欄。
    func testBrokenBidsKeepTheRest() throws {
        for broken in ["7", #"{"fishCounts":"x"}"#, "null"] {
            let data = Data((#"{"pearlsEarned":5,"schemaVersion":2,"bids":"# + broken + "}").utf8)
            let state = try JSONDecoder().decode(AquariumState.self, from: data)
            XCTAssertEqual(state.pearls, 5, broken)
            XCTAssertEqual(state.bids, WeeklyBidState(), broken)
        }
    }
}

// MARK: - 揭曉的收尾

final class WeeklyBidAftermathTests: XCTestCase {
    private func settle(_ state: inout AquariumState, _ week: String, daily: Int) -> WeeklyBidReveal? {
        state.bids.current = foodBid(week)
        return WeeklyBidRules.reveal(in: &state, input(fourDays(daily, from: week), days.adding(days: 7, to: week)))
    }

    func testKept() throws {
        var state = AquariumState()
        let first = try XCTUnwrap(settle(&state, "2026-12-07", daily: 455))
        XCTAssertEqual(first.result.outcome, .kept)
        XCTAssertEqual(first.left, 70)
        XCTAssertEqual(first.over, 0)
        XCTAssertTrue(first.isNewFish)
        XCTAssertNil(first.crabTimes)
        XCTAssertTrue(state.visits.isEmpty, "喊價的魚不記在晚上來的那一份")
        let second = try XCTUnwrap(settle(&state, "2026-12-14", daily: 455))
        XCTAssertEqual(second.fishTimes, 2)
        XCTAssertFalse(second.isNewFish)
    }

    /// 第一次沒守住，寄居蟹算來過一次；第二次沒守住就沒有。
    func testCrabCountsAsOneVisit() throws {
        var state = AquariumState()
        let first = try XCTUnwrap(settle(&state, "2026-12-07", daily: 490))
        XCTAssertEqual(first.result.outcome, .missed)
        XCTAssertEqual(first.over, 70)
        XCTAssertEqual(first.fishTimes, 0)
        XCTAssertEqual(first.crabTimes, 1)
        XCTAssertEqual(state.visits["F02"], FishVisit(times: 1, first: "2026-12-14", last: "2026-12-14"))
        XCTAssertNil(state.settled["F02"])
        XCTAssertNil(try XCTUnwrap(settle(&state, "2026-12-14", daily: 490)).crabTimes)
        XCTAssertEqual(state.visits["F02"]?.times, 1)
    }

    /// 來過四次的，這次就住下來，跟晚上來的一樣。
    func testCrabMovesInOnTheFifthVisit() {
        var state = AquariumState()
        state.visits["F02"] = FishVisit(times: 4, first: "2026-12-01", last: "2026-12-10")
        XCTAssertEqual(settle(&state, "2026-12-07", daily: 490)?.crabTimes, 5)
        XCTAssertEqual(state.visits["F02"]?.first, "2026-12-01")
        XCTAssertEqual(state.settled["F02"], "2026-12-14")
    }

    func testNothingChangesBeforeTheWeekEnds() {
        var state = AquariumState()
        state.bids.current = foodBid()
        let before = state
        XCTAssertNil(WeeklyBidRules.reveal(in: &state, input(fourDays(900), "2026-12-27")))
        XCTAssertEqual(state, before)
    }
}

// MARK: - 再記一筆還剩多少

final class WeeklyBidLeftTests: XCTestCase {
    private let book = CategoryBook()
    private let food = Categories.named("飲食")

    private func left(
        _ amount: Int, _ category: String = "午餐", on day: String = "2026-12-23", ledger: UUID = mainLedger,
        editing old: Txn? = nil, spent: Int = 1250
    ) -> Int? {
        WeeklyBidRules.left(
            adding: amount, to: Categories.named(category), on: day, ledger: ledger, editing: old,
            progress: WeeklyBidProgress(bid: foodBid(), spent: spent, daysLeft: 5), book: book, days: days
        )
    }

    func testNewRow() {
        XCTAssertEqual(left(0), 640)
        XCTAssertEqual(left(190), 450)
        XCTAssertEqual(left(700), -60)
        XCTAssertEqual(left(100, on: monday), 540)
        XCTAssertEqual(left(100, on: "2026-12-27"), 540)
    }

    func testRowsThatDoNotCount() {
        XCTAssertNil(left(100, "交通"))
        XCTAssertNil(left(100, "薪水"))
        XCTAssertNil(left(100, on: "2026-12-20"))
        XCTAssertNil(left(100, on: "2026-12-28"))
        XCTAssertNil(left(100, ledger: UUID()))
    }

    /// 改舊的一筆：原本的 420 已經算在 1,250 裡，不重複扣。
    func testEditingDoesNotCountTwice() {
        let old = row(420, on: monday, food.id)
        XCTAssertEqual(left(420, editing: old), 640, "金額沒改，剩的跟現在一樣")
        XCTAssertEqual(left(500, editing: old), 560)
        // 原本不在這一週、或原本是別類：現在才要算進來。
        XCTAssertEqual(left(100, editing: row(420, on: "2026-12-18", food.id)), 540)
        XCTAssertEqual(left(100, editing: row(420, on: monday, Categories.named("交通").id)), 540)
        XCTAssertNil(left(100, editing: row(420, on: monday, food.id, oneOff: true)), "一次性的兩邊都不算")
    }

    /// 算出來的要跟真的存下去之後一樣。
    func testMatchesTheRealProgress() throws {
        var state = WeeklyBidState()
        state.current = foodBid()
        let old = row(420, on: monday, food.id)
        let rows = [old, row(830, on: "2026-12-22", food.id)]
        let now = try XCTUnwrap(WeeklyBidRules.progress(state: state, input(rows, "2026-12-23")))
        let guess = WeeklyBidRules.left(
            adding: 500, to: food, on: monday, ledger: mainLedger, editing: old, progress: now, book: book, days: days
        )
        let after = [row(500, on: monday, food.id), rows[1]]
        XCTAssertEqual(guess, WeeklyBidRules.progress(state: state, input(after, "2026-12-23"))?.left)
    }

    func testWaterPercent() {
        XCTAssertEqual(WeeklyBidProgress(bid: foodBid(), spent: 0, daysLeft: 7).waterPercent, 100)
        XCTAssertEqual(WeeklyBidProgress(bid: foodBid(), spent: 945, daysLeft: 7).waterPercent, 50)
        XCTAssertEqual(WeeklyBidProgress(bid: foodBid(), spent: 5000, daysLeft: 7).waterPercent, 0)
    }
}

// MARK: - 自己新增的分類算在哪一組

final class CustomCategoryBidGroupTests: XCTestCase {
    private let id = UUID()

    private func made(_ kind: TxType = .expense) -> CategoryBook {
        var book = CategoryBook()
        XCTAssertTrue(book.add("早午餐", icon: "cat", kind: kind, id: id, at: epoch))
        return book
    }

    private func group(_ book: CategoryBook) -> WeeklyBidGroup? {
        book.find(id).flatMap { WeeklyBidGroup.of($0) }
    }

    func testDefaultIsNoneAndCanBePicked() {
        var book = made()
        XCTAssertNil(group(book))
        book.setBidGroup(.food, for: id)
        XCTAssertEqual(group(book), .food)
        XCTAssertEqual(book.find(id)?.group, Categories.customGroup, "其他畫面的分組不變")
        XCTAssertTrue(book.edit(id, name: "早餐店", icon: "cup"))
        XCTAssertEqual(group(book), .food, "改名字不會掉")
        book.setBidGroup(nil, for: id)
        XCTAssertNil(group(book))
    }

    func testOnlyCustomExpenses() {
        var income = made(.income)
        income.setBidGroup(.food, for: id)
        XCTAssertNil(group(income))
        var book = CategoryBook()
        book.setBidGroup(.fun, for: Categories.named("飲食").id)
        XCTAssertEqual(book, CategoryBook(), "內建的不能改")
    }

    /// 記在這一類的錢算進喊價；沒選的不算。
    func testCountsInTheBid() {
        var state = WeeklyBidState()
        state.current = foodBid()
        let rows = [row(300, on: monday, id), row(100, on: monday)]
        var book = made()
        XCTAssertEqual(WeeklyBidRules.progress(state: state, input(rows, monday, book: book))?.spent, 100)
        book.setBidGroup(.food, for: id)
        XCTAssertEqual(WeeklyBidRules.progress(state: state, input(rows, monday, book: book))?.spent, 400)
    }

    func testSaveAndOldData() throws {
        // 沒選過就不寫這一欄，跟舊版存的一模一樣。
        let old = try JSONEncoder().encode(made())
        XCTAssertFalse(String(decoding: old, as: UTF8.self).contains("bidGroupCode"))
        XCTAssertNil(group(try JSONDecoder().decode(CategoryBook.self, from: old)))

        var book = made()
        book.setBidGroup(.food, for: id)
        let saved = try JSONEncoder().encode(book)
        XCTAssertEqual(group(try JSONDecoder().decode(CategoryBook.self, from: saved)), .food)

        // 比這一版新的組：當成不算，整份分類設定還是讀得出來。
        let newer = String(decoding: saved, as: UTF8.self)
            .replacingOccurrences(of: #""bidGroupCode":"food""#, with: #""bidGroupCode":"moon""#)
        let back = try JSONDecoder().decode(CategoryBook.self, from: Data(newer.utf8))
        XCTAssertEqual(back.find(id)?.name, "早午餐")
        XCTAssertNil(group(back))
    }

    /// 舊版 app 認得的共用分類，沒有新欄位。
    private struct OldShared: Codable {
        let id: UUID
        let type: TxType
        let name: String
        let icon: String
        let createdAt: Date
    }

    func testSharedWithTheOtherPhone() throws {
        var mine = made()
        mine.setBidGroup(.food, for: id)
        var yours = CategoryBook()
        yours.adopt(try XCTUnwrap(mine.shared(id)))
        XCTAssertEqual(group(yours), .food)

        // 舊版收得到；舊版改了名字送回來，這邊選的不會不見。
        let sent = try JSONEncoder().encode(try XCTUnwrap(mine.shared(id)))
        let old = try JSONDecoder().decode(OldShared.self, from: sent)
        XCTAssertEqual(old.name, "早午餐")
        let renamed = OldShared(id: id, type: .expense, name: "早餐店", icon: old.icon, createdAt: old.createdAt)
        let received = try JSONDecoder().decode(SharedCategory.self, from: JSONEncoder().encode(renamed))
        XCTAssertNil(received.bidGroupCode)
        mine.adopt(received)
        XCTAssertEqual(mine.find(id)?.name, "早餐店")
        XCTAssertEqual(group(mine), .food)

        // 改成不算，對方也跟著不算。
        mine.setBidGroup(nil, for: id)
        yours.adopt(try XCTUnwrap(mine.shared(id)))
        XCTAssertNil(group(yours))
    }
}

// MARK: - 魚、假資料

final class WeeklyBidDemoTests: XCTestCase {
    func testThirteenFish() {
        let numbers: [String] = (1...13).map { $0 < 10 ? "B0\($0)" : "B\($0)" }
        XCTAssertEqual(WeeklyBidFish.all.map { $0.id }, numbers)
        XCTAssertEqual(WeeklyBidFish.named("B01")?.pixelCell, 32)
        XCTAssertEqual(WeeklyBidFish.named("B05")?.pixelCell, 48)
        XCTAssertEqual(WeeklyBidFish.named("B12")?.pixelCell, 64)
        XCTAssertEqual(WeeklyBidFish.named("B13")?.pixelCell, 96)
        XCTAssertNil(WeeklyBidFish.named("D01"))
    }

    private func made(_ demo: WeeklyBidDemo) -> (state: AquariumState, input: WeeklyBidInput) {
        let rows = demo.transactions(today: demo.today, days: days)
        return (demo.state(today: demo.today, days: days), input(rows, demo.today))
    }

    private func stage(_ demo: WeeklyBidDemo) -> WeeklyBidStage {
        let item = made(demo)
        return WeeklyBidRules.stage(state: item.state.bids, item.input)
    }

    func testBeforeAndDuringTheWeek() {
        guard case .canBid(let offers) = stage(.canBid) else { return XCTFail("要可以喊") }
        XCTAssertEqual(offers.map { $0.group }, [.food, .shopping, .fun, .transport])
        XCTAssertEqual(offers.first?.usual, 2300)
        XCTAssertEqual(offers.first?.lastWeekSpent, 1980)
        XCTAssertEqual(offers.first?.limits, WeeklyBidLimits(small: 2190, medium: 1890, large: 1610))

        guard case .running(let now) = stage(.running) else { return XCTFail("要在進行中") }
        XCTAssertEqual(now.left, 640)
        XCTAssertEqual(now.daysLeft, 5)

        guard case .canChange(let thursday, let levels) = stage(.canChange) else { return XCTFail("要可以改喊") }
        XCTAssertEqual(thursday.spent, 800)
        XCTAssertEqual(levels, [.small, .large])

        XCTAssertEqual(stage(.unavailable), .unavailable(weeksShort: 2))
    }

    func testWaiting() throws {
        let expected: [(WeeklyBidDemo, WeeklyBidOutcome, Int)] = [
            (.waitingKept, .kept, 1820), (.waitingMissed, .missed, 1970), (.tooFew, .tooFewRecords, 600),
        ]
        for (demo, outcome, spent) in expected {
            var item = made(demo)
            guard case .waitingReveal = stage(demo) else { return XCTFail("\(demo) 要等揭曉") }
            let shown = try XCTUnwrap(WeeklyBidRules.reveal(in: &item.state, item.input))
            XCTAssertEqual(shown.result.outcome, outcome)
            XCTAssertEqual(shown.result.spent, spent)
            XCTAssertEqual(shown.crabTimes, demo == .waitingMissed ? 1 : nil)
            // 揭曉完可以接著喊新的一週。
            guard case .canBid = WeeklyBidRules.stage(state: item.state.bids, item.input) else {
                return XCTFail("\(demo) 揭曉完要可以喊")
            }
        }
    }
}
