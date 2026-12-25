import XCTest
@testable import FinanceCore

/// 分帳的結清跟著共用帳本送：它是 SharedItem 的一種，照同一套規則合。
final class SplitSettleSyncTests: XCTestCase {
    private let ledger = Ledger(name: "家用", color: .blue, createdAt: Date(timeIntervalSince1970: 1_000))

    private func at(_ seconds: Double) -> Date { Date(timeIntervalSince1970: 10_000 + seconds) }

    private func record(_ seconds: Double = 5, ledger other: UUID? = nil, amount: Int = 117) -> SplitSettlement {
        SplitSettlement(
            ledgerId: other ?? ledger.id, throughDay: "2026-12-25", settledAt: at(seconds), settledBy: "_甲",
            members: ["_乙", "_甲"], transfers: [SplitTransfer(from: "_甲", to: "_乙", amount: amount)], total: 405
        )
    }

    private func ready(isOwner: Bool) -> SharedLedgerState {
        SharedLedgerState(ledgerId: ledger.id, isOwner: isOwner, zoneOwner: "甲", isReady: true)
    }

    /// 甲送出去、乙收到的那一份。
    private func arriving(_ state: SharedLedgerState, _ key: String, from author: String) throws -> SharedEntry {
        let waiting = try XCTUnwrap(state.pending[key])
        return SharedEntry(item: waiting.item, editedAt: waiting.editedAt, author: author, tag: Data([1]))
    }

    // MARK: - 編號、能不能收

    func testKeyDoesNotCollideWithOtherKinds() {
        let one = record()
        XCTAssertEqual(SharedItem.settlement(one).key, "settle-" + one.id.uuidString)
        XCTAssertEqual(SharedItem.settlement(one).key.prefix { $0 != "-" }, "settle")
    }

    func testRejectsOtherLedgersAndBadTransfers() {
        var state = ready(isOwner: true)
        let bad: [SharedItem] = [
            .settlement(record(ledger: UUID())),
            .settlement(record(amount: 0)),
            .settlement(record(amount: -5)),
        ]
        for item in bad {
            XCTAssertNil(state.receive(SharedEntry(item: item, editedAt: at(9), author: "乙", tag: nil)))
        }
        XCTAssertTrue(state.base.isEmpty)
    }

    // MARK: - 送和收

    func testSettlementReachesTheOther() throws {
        var a = ready(isOwner: true)
        var b = ready(isOwner: false)
        let one = SharedItem.settlement(record())
        let fresh = a.notice([.ledger(ledger), one], now: at(5))
        XCTAssertEqual(fresh.sorted(), [SharedItem.ledger(ledger).key, one.key].sorted())
        let got = b.receive(try arriving(a, one.key, from: "甲"))
        XCTAssertEqual(got, one, "乙要收到一樣的那一份")
        XCTAssertTrue(b.pending.isEmpty, "收到的不用再送回去")
        // 乙把收到的寫進手機之後再比一次，不會多出改動。
        XCTAssertTrue(b.notice([one], now: at(6)).isEmpty)
    }

    func testCancelReachesTheOther() throws {
        var a = ready(isOwner: true)
        var b = ready(isOwner: false)
        let made = record()
        _ = a.notice([.settlement(made)], now: at(5))
        let first = try arriving(a, SharedItem.settlement(made).key, from: "甲")
        _ = b.receive(first)
        XCTAssertFalse(a.sent(first.item.key, first))

        // 乙收回。
        let cancelled = SharedItem.settlement(made.cancelled(at: at(20)))
        XCTAssertEqual(b.notice([cancelled], now: at(20)), [cancelled.key])
        let back = a.receive(try arriving(b, cancelled.key, from: "乙"))
        XCTAssertEqual(back, cancelled, "甲那邊也要變成收回的")
        if case .settlement(let now)? = back { XCTAssertFalse(now.isActive) } else { XCTFail("要是結清") }
    }

    /// 收回之後，當初那一份又晚到一次：後改的算數，收回不會被蓋回去。
    func testLateOriginalDoesNotUndoTheCancel() throws {
        var a = ready(isOwner: true)
        let made = record()
        let stale = SharedEntry(item: .settlement(made), editedAt: at(5), author: "乙", tag: Data([1]))
        XCTAssertEqual(a.receive(stale), .settlement(made))
        let cancelled = SharedItem.settlement(made.cancelled(at: at(20)))
        XCTAssertEqual(a.notice([cancelled], now: at(20)), [cancelled.key])
        XCTAssertNil(a.receive(stale), "手機上已經是收回的，不用動")
        XCTAssertEqual(a.pending[cancelled.key]?.item, cancelled, "收回的還要送上去")
    }

    func testCancelledBeforeSendingIsNotSent() {
        var a = ready(isOwner: true)
        let gone = SharedItem.settlement(record().cancelled(at: at(6)))
        XCTAssertTrue(a.notice([gone], now: at(6)).isEmpty, "按了又馬上收回、沒送出去過的不用送")
        XCTAssertTrue(a.pending.isEmpty)
    }

    /// 第一次送、不知道什麼時候改的：照按的時間，收回過就照收回的時間。
    func testNaturalStampFollowsTheRecord() {
        var a = ready(isOwner: true)
        let made = record(7)
        _ = a.notice([.settlement(made)], now: nil)
        XCTAssertEqual(a.pending[SharedItem.settlement(made).key]?.editedAt, at(7))
    }

    // MARK: - 存檔、新舊版

    func testPayloadSurvivesSaving() throws {
        let payload = SharedPayload(editedAt: at(5.123456), item: .settlement(record().cancelled(at: at(9))))
        let back = try JSONDecoder().decode(SharedPayload.self, from: JSONEncoder().encode(payload))
        XCTAssertEqual(back, payload)
    }

    func testStateWithSettlementSurvivesSaving() throws {
        var a = ready(isOwner: true)
        let one = SharedItem.settlement(record())
        _ = a.notice([.ledger(ledger), one], now: at(5))
        let back = try JSONDecoder().decode(SharedLedgerState.self, from: JSONEncoder().encode(a))
        XCTAssertEqual(back.pending, a.pending)
        let rows = Dictionary(uniqueKeysWithValues: a.touched.map { ($0, a.row($0)) })
        XCTAssertEqual(SharedLedgerState(header: a.header, rows: rows).pending, a.pending)
    }

    /// 舊版 app 收到不認得的種類：整份解不出來（app 用 try? 接，會略過那一筆），不會解成別的東西。
    /// 這裡用一個現在也不認得的種類，確認這個保護還在；以後再加種類也靠它。
    func testUnknownKindFailsToDecodeInsteadOfBecomingSomethingElse() throws {
        let future = Data(#"{"editedAt":0,"item":{"somethingNew":{"_0":{"id":"x"}}}}"#.utf8)
        XCTAssertNil(try? JSONDecoder().decode(SharedPayload.self, from: future))
    }

    /// 送上雲端的樣子不能自己變：別的手機、之後的版本都照這個讀。
    func testWireShapeIsStable() throws {
        let data = try JSONEncoder().encode(SharedItem.settlement(record()))
        let object = try XCTUnwrap(JSONSerialization.jsonObject(with: data) as? [String: Any])
        XCTAssertEqual(Array(object.keys), ["settlement"])
        let inner = try XCTUnwrap((object["settlement"] as? [String: Any])?["_0"] as? [String: Any])
        XCTAssertEqual(inner["throughDay"] as? String, "2026-12-25")
        XCTAssertEqual(inner["settledBy"] as? String, "_甲")
        XCTAssertEqual((inner["total"] as? NSNumber)?.intValue, 405)
        XCTAssertNil(inner["deletedAt"], "沒收回的不寫這一欄")
    }
}
