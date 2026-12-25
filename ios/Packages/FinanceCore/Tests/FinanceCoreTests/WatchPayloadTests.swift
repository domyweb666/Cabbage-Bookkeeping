@testable import FinanceCore
import XCTest

/// 手錶記帳：兩包資料的編碼解碼、版本、防重複、挑分類。
final class WatchPayloadTests: XCTestCase {
    private let food = Categories.named("飲食")
    private let ledger = UUID(uuidString: "00000000-0000-4000-8000-0000000000A1")!
    private let entryID = UUID(uuidString: "00000000-0000-4000-8000-0000000000E1")!

    private func context(unlocked: Bool = true, budget: String? = "還能花 NT$3,200") -> WatchContext {
        WatchContext(
            isUnlocked: unlocked, ledgerId: ledger, ledgerName: "我的帳本", sign: "NT$",
            categories: [WatchPicks.watchCategory(food)], budgetLine: budget
        )
    }

    private func entry(_ amount: Int = 120, id: UUID? = nil) -> WatchEntry {
        WatchEntry(id: id ?? entryID, amount: amount, categoryId: food.id, createdAt: 1_800_000_000, ledgerId: ledger)
    }

    /// 把那一包的 JSON 改幾個欄位再裝回去，假裝是別的版本送來的。
    private func rewritten(_ packed: [String: Any], _ change: (inout [String: Any]) -> Void) throws -> [String: Any] {
        let data = try XCTUnwrap(packed[WatchWire.key] as? Data)
        var object = try XCTUnwrap(JSONSerialization.jsonObject(with: data) as? [String: Any])
        change(&object)
        return [WatchWire.key: try JSONSerialization.data(withJSONObject: object)]
    }

    // MARK: - 編碼解碼

    func testContextRoundTrip() throws {
        let sent = context()
        let packed = try XCTUnwrap(WatchWire.pack(sent))
        XCTAssertEqual(WatchWire.context(from: packed), sent)
        XCTAssertEqual(sent.schemaVersion, WatchContext.currentSchema)
        XCTAssertTrue(sent.isReadable)
    }

    func testEntryRoundTrip() throws {
        let sent = entry()
        let packed = try XCTUnwrap(WatchWire.pack(sent))
        XCTAssertEqual(WatchWire.entry(from: packed), sent)
        XCTAssertEqual(sent.schemaVersion, WatchEntry.currentSchema)
    }

    /// WatchConnectivity 的字典只能放 plist 認得的型別。
    func testPackedIsPropertyList() throws {
        let packed = try XCTUnwrap(WatchWire.pack(context()))
        XCTAssertEqual(Array(packed.keys), [WatchWire.key])
        XCTAssertTrue(packed[WatchWire.key] is Data)
    }

    func testNoBudgetLineSurvives() throws {
        let packed = try XCTUnwrap(WatchWire.pack(context(budget: nil)))
        XCTAssertNil(try XCTUnwrap(WatchWire.context(from: packed)).budgetLine)
    }

    func testContextKeepsAtMostEightCategories() {
        let many = Categories.of(.expense).prefix(12).map(WatchPicks.watchCategory)
        let made = WatchContext(
            isUnlocked: true, ledgerId: ledger, ledgerName: "我的帳本", sign: "¥", categories: many, budgetLine: nil
        )
        XCTAssertEqual(made.categories.count, WatchContext.maxCategories)
        XCTAssertEqual(made.categories.map(\.id), many.prefix(8).map(\.id))
    }

    // MARK: - 版本與不認得的欄位

    func testUnknownFieldsAreIgnored() throws {
        let sent = context()
        let packed = try rewritten(try XCTUnwrap(WatchWire.pack(sent))) { object in
            object["somethingNew"] = ["a": 1]
            object["anotherOne"] = "以後才有的欄位"
        }
        XCTAssertEqual(WatchWire.context(from: packed), sent)

        let row = entry()
        let packedEntry = try rewritten(try XCTUnwrap(WatchWire.pack(row))) { $0["note"] = "以後才有的欄位" }
        XCTAssertEqual(WatchWire.entry(from: packedEntry), row)
    }

    func testNewerContextIsReadButNotUsable() throws {
        let packed = try rewritten(try XCTUnwrap(WatchWire.pack(context()))) {
            $0["schemaVersion"] = WatchContext.currentSchema + 1
        }
        let read = try XCTUnwrap(WatchWire.context(from: packed))
        XCTAssertFalse(read.isReadable, "手機比手錶新：手錶要請人更新，不能照舊的讀法用")
    }

    /// 錢的紀錄寧可收下：版本比較新、但認得的欄位都在，就照認得的記。
    func testNewerEntryIsStillAccepted() throws {
        let packed = try rewritten(try XCTUnwrap(WatchWire.pack(entry()))) {
            $0["schemaVersion"] = WatchEntry.currentSchema + 1
        }
        XCTAssertEqual(WatchWire.entry(from: packed)?.amount, 120)
    }

    /// 舊版手錶沒有帶哪一本帳，也要收。
    func testEntryWithoutLedgerIsAccepted() throws {
        let packed = try rewritten(try XCTUnwrap(WatchWire.pack(entry()))) { $0["ledgerId"] = nil }
        let read = try XCTUnwrap(WatchWire.entry(from: packed))
        XCTAssertNil(read.ledgerId)
        XCTAssertEqual(read.id, entryID)
    }

    func testGarbageIsRejected() throws {
        XCTAssertNil(WatchWire.context(from: [:]))
        XCTAssertNil(WatchWire.entry(from: [WatchWire.key: "不是資料"]))
        XCTAssertNil(WatchWire.entry(from: [WatchWire.key: Data("{}".utf8)]))
        XCTAssertNil(WatchWire.entry(from: try XCTUnwrap(WatchWire.pack(entry(0)))), "金額是 0 不收")
        XCTAssertNil(WatchWire.entry(from: try XCTUnwrap(WatchWire.pack(entry(-5)))))
        XCTAssertNil(WatchWire.entry(from: try XCTUnwrap(WatchWire.pack(entry(WatchAmount.maxAmount + 1)))))
        XCTAssertNotNil(WatchWire.entry(from: try XCTUnwrap(WatchWire.pack(entry(WatchAmount.maxAmount)))))
    }

    // MARK: - 防重複

    func testSameIdIsReceivedOnce() {
        var inbox = WatchInbox()
        XCTAssertTrue(inbox.receive(entry()))
        XCTAssertFalse(inbox.receive(entry()), "還在等的時候又送來")
        XCTAssertEqual(inbox.waiting.count, 1)

        inbox.finish(entryID)
        XCTAssertTrue(inbox.waiting.isEmpty)
        XCTAssertFalse(inbox.receive(entry()), "記進帳本之後又送來")
        XCTAssertFalse(inbox.receive(entry(999)), "同一個編號、金額不一樣，也當同一筆")
        XCTAssertTrue(inbox.waiting.isEmpty)
    }

    func testDifferentIdsAreAllKept() {
        var inbox = WatchInbox()
        let ids = (0..<3).map { _ in UUID() }
        for id in ids { XCTAssertTrue(inbox.receive(entry(50, id: id))) }
        XCTAssertEqual(inbox.waiting.map(\.id), ids, "照收到的順序")
        inbox.finish(ids[1])
        XCTAssertEqual(inbox.waiting.map(\.id), [ids[0], ids[2]])
    }

    func testInvalidAmountIsNotReceived() {
        var inbox = WatchInbox()
        XCTAssertFalse(inbox.receive(entry(0)))
        XCTAssertTrue(inbox.waiting.isEmpty)
    }

    /// 收下之後 app 被關掉再打開：等的和記過的都要還在。
    func testInboxSurvivesSaving() throws {
        var inbox = WatchInbox()
        let other = UUID()
        inbox.receive(entry())
        inbox.receive(entry(80, id: other))
        inbox.finish(other)
        var reopened = try JSONDecoder().decode(WatchInbox.self, from: JSONEncoder().encode(inbox))
        XCTAssertEqual(reopened, inbox)
        XCTAssertFalse(reopened.receive(entry()))
        XCTAssertFalse(reopened.receive(entry(80, id: other)))
    }

    func testDoneListIsBounded() {
        var inbox = WatchInbox()
        let ids = (0..<(WatchInbox.maxDone + 20)).map { _ in UUID() }
        for id in ids {
            inbox.receive(entry(10, id: id))
            inbox.finish(id)
        }
        XCTAssertEqual(inbox.done.count, WatchInbox.maxDone)
        XCTAssertFalse(inbox.receive(entry(10, id: ids[ids.count - 1])), "最近的還認得")
        inbox.finish(ids[ids.count - 1])
        XCTAssertEqual(inbox.done.count, WatchInbox.maxDone, "記過的再記一次不會多一格")
    }

    // MARK: - 數字鍵

    func testTypingAmount() {
        var amount = 0
        for digit in [1, 2, 0] { amount = WatchAmount.typing(digit, after: amount) }
        XCTAssertEqual(amount, 120)
        XCTAssertEqual(WatchAmount.typing(0, after: 0), 0, "開頭的 0 不算")
        XCTAssertEqual(WatchAmount.deleting(120), 12)
        XCTAssertEqual(WatchAmount.deleting(7), 0)
        XCTAssertEqual(WatchAmount.deleting(0), 0)
        XCTAssertEqual(WatchAmount.typing(12, after: 5), 5, "不是 0 到 9 就不動")
    }

    func testAmountStopsAtEightDigits() {
        var amount = 0
        for _ in 0..<12 { amount = WatchAmount.typing(9, after: amount) }
        XCTAssertEqual(amount, WatchAmount.maxAmount)
        XCTAssertEqual(String(amount).count, WatchAmount.maxDigits)
        // 32 位元的手錶也放得下。
        XCTAssertLessThan(Int64(WatchAmount.maxAmount), Int64(Int32.max))
    }

    func testGrouped() {
        XCTAssertEqual(WatchAmount.grouped(0), "0")
        XCTAssertEqual(WatchAmount.grouped(999), "999")
        XCTAssertEqual(WatchAmount.grouped(1_234), Money.grouped(1_234))
        XCTAssertEqual(WatchAmount.grouped(99_999_999), Money.grouped(99_999_999))
    }

    // MARK: - 挑分類

    private func row(_ name: String, _ day: String, deleted: Bool = false) -> Txn {
        let category = Categories.named(name)
        var made = Txn(
            fields: TxnFields(type: category.kind, amount: 100, occurredOn: day, categoryId: category.id),
            createdAt: Date(timeIntervalSince1970: 0), timeZone: "Asia/Taipei"
        )
        if deleted { made.deletedAt = Date(timeIntervalSince1970: 1) }
        return made
    }

    private func picks(_ rows: [Txn], shown: [TxCategory]? = nil) -> [String] {
        WatchPicks.categories(
            shown: shown ?? CategoryBook().shown(of: .expense), rows: rows, today: "2026-12-25", days: .taipei
        ).map(\.name)
    }

    func testPicksFirstEightWhenNothingRecorded() {
        XCTAssertEqual(picks([]), ["飲食", "交通", "購物", "日用", "居住", "娛樂", "醫療", "學習"])
    }

    func testPicksFewerThanEightAsTheyAre() {
        let few = Array(CategoryBook().shown(of: .expense).prefix(3))
        XCTAssertEqual(picks([], shown: few), ["飲食", "交通", "購物"])
    }

    /// 最近記過的排得進來，順序還是照記一筆的格子。
    func testRecentlyUsedGetIn() {
        let rows = [row("人情", "2026-12-20"), row("其他", "2026-12-01"), row("其他", "2026-12-02")]
        XCTAssertEqual(picks(rows), ["飲食", "交通", "購物", "日用", "居住", "娛樂", "人情", "其他"])
    }

    func testOldDeletedAndIncomeRowsDoNotCount() {
        let rows = [
            row("人情", "2026-10-01"), // 60 天以前
            row("旅行", "2026-12-20", deleted: true),
            row("薪水", "2026-12-20"),
        ]
        XCTAssertEqual(picks(rows), ["飲食", "交通", "購物", "日用", "居住", "娛樂", "醫療", "學習"])
    }

    func testIncomeCategoriesNeverShow() {
        let mixed = CategoryBook().shown(of: .income) + CategoryBook().shown(of: .expense).prefix(2)
        XCTAssertEqual(picks([], shown: mixed), ["飲食", "交通"])
    }

    func testTintNamesAreStable() {
        XCTAssertEqual(WatchPicks.watchCategory(food).tint, "food")
        XCTAssertEqual(WatchPicks.watchCategory(Categories.named("交通")).tint, "transport")
        XCTAssertEqual(WatchPicks.watchCategory(Categories.named("居住")).tint, "home")
        XCTAssertEqual(WatchPicks.watchCategory(Categories.named("購物")).tint, "shopping")
        XCTAssertEqual(WatchPicks.watchCategory(Categories.named("醫療")).tint, "other")
        XCTAssertEqual(WatchPicks.watchCategory(food).icon, food.icon)
    }
}
