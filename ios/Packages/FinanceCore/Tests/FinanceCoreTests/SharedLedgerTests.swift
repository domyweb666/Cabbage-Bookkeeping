import XCTest
@testable import FinanceCore

/// 共用帳本：兩支手機加一個假的雲端，看兩邊最後是不是一樣。
final class SharedLedgerTests: XCTestCase {
    private let ledger = Ledger(name: "家用", color: .blue, createdAt: Date(timeIntervalSince1970: 1_000))
    private var food: UUID { Categories.named("飲食").id }

    private func at(_ seconds: Double) -> Date { Date(timeIntervalSince1970: 10_000 + seconds) }

    private func row(_ amount: Int, at seconds: Double = 0, category: UUID? = nil, note: String = "") -> Txn {
        Txn(
            fields: TxnFields(
                type: .expense, amount: amount, occurredOn: "2026-12-22", categoryId: category ?? food, note: note
            ),
            createdAt: at(seconds), timeZone: "Asia/Taipei", ledgerId: ledger.id
        )
    }

    private func edited(_ row: Txn, _ amount: Int, at seconds: Double) -> Txn {
        var fields = row.fields
        fields.amount = amount
        return row.applying(fields, at: at(seconds))
    }

    /// 雲端：只認最後送來的，版本對不上就退回。
    private final class Cloud {
        var entries: [String: (entry: SharedEntry, version: Int, author: String)] = [:]
    }

    /// 一支手機。
    private final class Phone {
        let name: String
        var state: SharedLedgerState
        var items: [String: SharedItem] = [:]

        init(_ name: String, ledger: UUID, isOwner: Bool) {
            self.name = name
            state = SharedLedgerState(ledgerId: ledger, isOwner: isOwner, zoneOwner: "甲", isReady: isOwner)
        }

        func write(_ item: SharedItem, now: Date) {
            items[item.key] = item
            _ = state.notice(Array(items.values), now: now)
        }

        private func seen(_ stored: (entry: SharedEntry, version: Int, author: String)) -> SharedEntry {
            SharedEntry(
                item: stored.entry.item, editedAt: stored.entry.editedAt,
                author: stored.author == name ? nil : stored.author, tag: Data([UInt8(stored.version)])
            )
        }

        func fetch(_ cloud: Cloud) {
            for stored in cloud.entries.values {
                if let item = state.receive(seen(stored)) { items[item.key] = item }
            }
            for item in state.finishFirstFetch(local: Array(items.values)) { items[item.key] = item }
        }

        func send(_ cloud: Cloud) {
            for (key, payload) in state.pending {
                let known = state.base[key]?.tag.map { Int($0[0]) } ?? 0
                if let stored = cloud.entries[key], stored.version != known {
                    if let item = state.receive(seen(stored)) { items[item.key] = item }
                    guard let again = state.pending[key] else { continue }
                    put(key, again, cloud)
                } else {
                    put(key, payload, cloud)
                }
            }
        }

        private func put(_ key: String, _ payload: SharedPayload, _ cloud: Cloud) {
            let old = cloud.entries[key]
            let entry = SharedEntry(item: payload.item, editedAt: payload.editedAt, author: nil, tag: nil)
            cloud.entries[key] = (entry, (old?.version ?? 0) + 1, old?.author ?? name)
            if let stored = cloud.entries[key] { _ = state.sent(key, seen(stored)) }
        }

        func txn(_ id: UUID) -> Txn? {
            if case .txn(let row)? = items["txn-" + id.uuidString] { return row }
            return nil
        }
    }

    private func pair() -> (Cloud, Phone, Phone) {
        let cloud = Cloud()
        let a = Phone("甲", ledger: ledger.id, isOwner: true)
        let b = Phone("乙", ledger: ledger.id, isOwner: false)
        a.write(.ledger(ledger), now: at(0))
        a.send(cloud)
        b.fetch(cloud)
        return (cloud, a, b)
    }

    private func settle(_ cloud: Cloud, _ phones: Phone...) {
        for _ in 0..<3 {
            for phone in phones {
                phone.send(cloud)
                phone.fetch(cloud)
            }
        }
        for phone in phones { XCTAssertTrue(phone.state.pending.isEmpty, "\(phone.name) 還有沒送完的") }
        XCTAssertEqual(phones[0].items, phones[1].items, "兩支手機最後要一樣")
    }

    func testBothRecordsStayAndKnowWhoWrote() {
        let (cloud, a, b) = pair()
        let mine = row(100)
        let yours = row(200)
        a.write(.txn(mine), now: at(1))
        b.write(.txn(yours), now: at(2))
        settle(cloud, a, b)
        XCTAssertEqual(a.items.count, 3)
        XCTAssertEqual(a.state.otherAuthors, [yours.id: "乙"])
        XCTAssertEqual(b.state.otherAuthors, [mine.id: "甲"])
    }

    func testLaterEditWinsAndKeepsTheOther() {
        let (cloud, a, b) = pair()
        let start = row(100)
        a.write(.txn(start), now: at(1))
        settle(cloud, a, b)
        // 兩邊都沒網路時各改各的，乙比較晚；甲先連上線。
        a.write(.txn(edited(start, 150, at: 10)), now: at(10))
        b.write(.txn(edited(start, 180, at: 20)), now: at(20))
        settle(cloud, a, b)
        XCTAssertEqual(a.txn(start.id)?.amount, 180)
        XCTAssertEqual(Set(a.txn(start.id)?.revisions.map(\.amount) ?? []), [100, 150], "被蓋掉的 150 留在修改紀錄")
    }

    func testLaterEditWinsEvenWhenSentFirst() {
        let (cloud, a, b) = pair()
        let start = row(100)
        a.write(.txn(start), now: at(1))
        settle(cloud, a, b)
        a.write(.txn(edited(start, 150, at: 10)), now: at(10))
        b.write(.txn(edited(start, 180, at: 20)), now: at(20))
        settle(cloud, b, a)
        XCTAssertEqual(a.txn(start.id)?.amount, 180)
    }

    /// 一個改備註、一個改金額：兩個都留。
    func testDifferentFieldsBothSurvive() {
        let (cloud, a, b) = pair()
        let start = row(100)
        a.write(.txn(start), now: at(1))
        settle(cloud, a, b)
        var fields = start.fields
        fields.note = "全聯"
        a.write(.txn(start.applying(fields, at: at(10))), now: at(10))
        b.write(.txn(edited(start, 180, at: 20)), now: at(20))
        settle(cloud, a, b)
        XCTAssertEqual(a.txn(start.id)?.amount, 180)
        XCTAssertEqual(a.txn(start.id)?.note, "全聯")
        XCTAssertEqual(a.txn(start.id)?.revisions.count, 1, "沒有東西被蓋掉，只有改金額那一次")
    }

    /// 兩個都改備註：晚的算數，早的那一句找得回來。
    func testLostNoteIsKept() {
        let (cloud, a, b) = pair()
        let start = row(100)
        a.write(.txn(start), now: at(1))
        settle(cloud, a, b)
        var fields = start.fields
        fields.note = "全聯"
        a.write(.txn(start.applying(fields, at: at(10))), now: at(10))
        fields.note = "家樂福"
        b.write(.txn(start.applying(fields, at: at(20))), now: at(20))
        settle(cloud, a, b)
        XCTAssertEqual(a.txn(start.id)?.note, "家樂福")
        XCTAssertEqual(a.txn(start.id)?.revisions.compactMap(\.note), ["全聯"])
    }

    /// 一個刪掉、一個只改金額：刪掉的不會復活。
    func testDeletedRowStaysDeletedAfterAnEdit() {
        let (cloud, a, b) = pair()
        let start = row(100)
        a.write(.txn(start), now: at(1))
        settle(cloud, a, b)
        var gone = start
        gone.deletedAt = at(10)
        a.write(.txn(gone), now: at(10))
        b.write(.txn(edited(start, 180, at: 20)), now: at(20))
        settle(cloud, a, b)
        XCTAssertNotNil(b.txn(start.id)?.deletedAt)
    }

    /// 改一筆的畫面開著時對方改了金額：我只改備註，金額要照對方的。
    func testOldFormDoesNotUndoTheOther() {
        let opened = row(100)
        let now = edited(opened, 150, at: 5)
        var typed = opened.fields
        typed.note = "晚餐"
        let saved = now.applying(now.editing(typed, openedAs: opened.fields), at: at(9))
        XCTAssertEqual(saved.amount, 150)
        XCTAssertEqual(saved.note, "晚餐")
    }

    /// 晚到的舊回應不會把新的蓋回去。
    func testLateOldAnswerIsIgnored() {
        var state = SharedLedgerState(ledgerId: ledger.id, isOwner: true, zoneOwner: "甲", isReady: true)
        let old = row(100)
        let new = edited(old, 200, at: 5)
        XCTAssertNotNil(state.receive(SharedEntry(item: .txn(new), editedAt: at(5), author: nil, tag: nil, savedAt: at(6))))
        XCTAssertNil(state.receive(SharedEntry(item: .txn(old), editedAt: at(1), author: nil, tag: nil, savedAt: at(2))))
        XCTAssertEqual(state.base["txn-" + old.id.uuidString]?.item, .txn(new))
    }

    func testDeleteReachesTheOther() {
        let (cloud, a, b) = pair()
        let start = row(100)
        a.write(.txn(start), now: at(1))
        settle(cloud, a, b)
        var gone = start
        gone.deletedAt = at(5)
        b.write(.txn(gone), now: at(5))
        settle(cloud, a, b)
        XCTAssertNotNil(a.txn(start.id)?.deletedAt)
    }

    /// 還沒送又改一次：時間要跟著新的那次走。
    func testSecondEditBeforeSendingCounts() {
        let (cloud, a, b) = pair()
        let start = row(100)
        a.write(.txn(start), now: at(1))
        settle(cloud, a, b)
        let first = edited(start, 110, at: 10)
        a.write(.txn(first), now: at(10))
        b.write(.txn(edited(start, 120, at: 20)), now: at(20))
        a.write(.txn(edited(first, 130, at: 30)), now: at(30))
        settle(cloud, a, b)
        XCTAssertEqual(b.txn(start.id)?.amount, 130)
    }

    /// 改回跟雲端一樣就不用送。
    func testChangingBackSendsNothing() {
        let (cloud, a, b) = pair()
        let start = row(100)
        a.write(.txn(start), now: at(1))
        settle(cloud, a, b)
        a.write(.txn(start.reordered(to: 5)), now: at(2))
        XCTAssertEqual(a.state.pending.count, 1)
        a.write(.txn(start), now: at(3))
        XCTAssertTrue(a.state.pending.isEmpty)
    }

    func testDeletedBeforeSharingIsNotSent() {
        let a = Phone("甲", ledger: ledger.id, isOwner: true)
        var gone = row(100)
        gone.deletedAt = at(1)
        a.write(.txn(gone), now: at(2))
        XCTAssertTrue(a.state.pending.isEmpty)
    }

    // MARK: - 固定支出

    private func rent() -> FixedExpense {
        FixedExpense(
            fields: FixedFields(amount: 9000, categoryId: Categories.named("居住").id, schedule: .monthly(day: 5)),
            startsOn: "2026-12-01", createdAt: at(0), ledgerId: ledger.id
        )
    }

    private func post(_ item: FixedExpense, at seconds: Double) -> Txn {
        FixedPlan.due(
            items: [item], transactions: [], today: "2026-12-22", days: Days.taipei, now: at(seconds)
        )[0]
    }

    func testFixedPostedOnBothPhonesIsOneRow() {
        let (cloud, a, b) = pair()
        let item = rent()
        let mine = post(item, at: 100)
        let yours = post(item, at: 200)
        XCTAssertEqual(mine.id, yours.id, "同一項、同一期是同一個編號")
        a.write(.txn(mine), now: at(100))
        b.write(.txn(yours), now: at(200))
        settle(cloud, a, b)
        XCTAssertEqual(a.items.values.filter { if case .txn = $0 { true } else { false } }.count, 1)
        XCTAssertEqual(a.txn(mine.id)?.revisions.count, 0)
    }

    /// 甲改過房租那一筆，乙晚一點才打開、又自動記了一次：甲改的要留著。
    func testLateAutomaticRowDoesNotUndoAnEdit() {
        let (cloud, a, b) = pair()
        let item = rent()
        let mine = post(item, at: 100)
        a.write(.txn(mine), now: at(100))
        a.send(cloud)
        a.write(.txn(edited(mine, 8500, at: 110)), now: at(110))
        a.send(cloud)
        b.write(.txn(post(item, at: 500)), now: at(500))
        settle(cloud, a, b)
        XCTAssertEqual(b.txn(mine.id)?.amount, 8500)
    }

    func testRecordIDsDiffer() {
        let item = UUID()
        let ids = Set((1...12).map { FixedExpense.recordID(item: item, period: String(format: "2026-%02d", $0)) })
        XCTAssertEqual(ids.count, 12)
        XCTAssertNotEqual(
            FixedExpense.recordID(item: item, period: "2026"), FixedExpense.recordID(item: UUID(), period: "2026")
        )
    }

    // MARK: - 加入、檔案不見

    func testJoiningWaitsForTheWholeBook() {
        let cloud = Cloud()
        let a = Phone("甲", ledger: ledger.id, isOwner: true)
        a.write(.ledger(ledger), now: at(0))
        a.write(.txn(row(100)), now: at(1))
        a.send(cloud)
        var state = SharedLedgerState(ledgerId: ledger.id, isOwner: false, zoneOwner: "甲", isReady: false)
        for stored in cloud.entries.values { XCTAssertNil(state.receive(stored.entry), "還沒下載完不寫進手機") }
        XCTAssertEqual(state.finishFirstFetch(local: []).count, 2)
        XCTAssertTrue(state.pending.isEmpty)
    }

    /// 同步的檔案不見了，重新下載：手機上舊的那份不能蓋掉雲端比較新的。
    func testLosingTheFileDoesNotBringBackOldRows() {
        let (cloud, a, b) = pair()
        let start = row(100)
        let other = row(50)
        a.write(.txn(start), now: at(1))
        settle(cloud, a, b)
        b.write(.txn(edited(start, 300, at: 50)), now: at(50))
        b.send(cloud)
        a.write(.txn(other), now: at(60))
        a.state = SharedLedgerState(ledgerId: ledger.id, isOwner: true, zoneOwner: "甲", isReady: false)
        a.fetch(cloud)
        XCTAssertEqual(a.txn(start.id)?.amount, 300)
        settle(cloud, a, b)
        XCTAssertEqual(b.txn(other.id)?.amount, 50, "檔案不見前還沒送的那筆要補送")
    }

    // MARK: - 不能收的

    func testRejectsOtherLedgersAndBadAmounts() {
        var state = SharedLedgerState(ledgerId: ledger.id, isOwner: true, zoneOwner: "甲", isReady: true)
        let stray = Txn(
            fields: TxnFields(type: .expense, amount: 1, occurredOn: "2026-12-22", categoryId: food),
            createdAt: at(0), timeZone: "Asia/Taipei"
        )
        for item in [SharedItem.txn(stray), .txn(row(-5)), .ledger(.main)] {
            XCTAssertNil(state.receive(SharedEntry(item: item, editedAt: at(9), author: "乙", tag: nil)))
        }
        XCTAssertTrue(state.base.isEmpty)
    }

    // MARK: - 存檔、分類

    func testStateSurvivesSaving() throws {
        let (_, a, _) = pair()
        a.write(.txn(row(100)), now: at(1.123456))
        let back = try JSONDecoder().decode(SharedLedgerState.self, from: JSONEncoder().encode(a.state))
        XCTAssertEqual(back.base, a.state.base)
        XCTAssertEqual(back.pending, a.state.pending)
        var again = back
        XCTAssertTrue(again.notice(Array(a.items.values), now: at(99)).isEmpty, "讀回來再比一次不會多出改動")
    }

    /// 一列一列存、再拼回來，要跟原本一樣。
    func testRowsRebuildTheState() {
        let (_, a, _) = pair()
        a.write(.txn(row(100)), now: at(1))
        let rows = Dictionary(uniqueKeysWithValues: a.state.touched.map { ($0, a.state.row($0)) })
        let back = SharedLedgerState(header: a.state.header, rows: rows)
        XCTAssertEqual(back.base, a.state.base)
        XCTAssertEqual(back.pending, a.state.pending)
        XCTAssertTrue(back.isReady)
    }

    /// app 中途被關掉：手機上是對方的第一次改動，進度卻是更舊的。重開後不能把對方第二次改的蓋掉。
    func testReopeningWithOldProgressDoesNotWin() {
        let (cloud, a, b) = pair()
        let start = row(100)
        a.write(.txn(start), now: at(1))
        settle(cloud, a, b)
        let first = edited(start, 150, at: 10)
        a.items["txn-" + start.id.uuidString] = .txn(first)
        b.write(.txn(edited(first, 180, at: 20)), now: at(20))
        b.send(cloud)
        _ = a.state.notice(Array(a.items.values), now: nil)
        settle(cloud, a, b)
        XCTAssertEqual(a.txn(start.id)?.amount, 180)
    }

    func testAdoptedCategoryHasNameButIsNotShown() {
        var mine = CategoryBook()
        let id = UUID()
        XCTAssertTrue(mine.add("貓砂", icon: "cat", kind: .expense, id: id, at: at(0)))
        var yours = CategoryBook()
        guard let sent = mine.shared(id) else { return XCTFail("自己加的分類要送得出去") }
        yours.adopt(sent)
        XCTAssertEqual(yours.find(id)?.name, "貓砂")
        XCTAssertFalse(yours.isShown(id))
        XCTAssertNil(mine.shared(food), "內建的不用送")
        yours.adopt(SharedCategory(id: food, type: .expense, name: "亂改", icon: "x", createdAt: at(0)))
        XCTAssertEqual(yours.find(food)?.name, "飲食", "內建的不能被對方改掉")
    }
}
