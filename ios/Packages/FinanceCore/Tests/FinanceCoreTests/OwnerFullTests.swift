import XCTest
@testable import FinanceCore

/// 舊版 app 認得的帳本：沒有「主人買了沒」那一欄。
private struct LedgerBeforeOwnerFull: Codable {
    let id: UUID
    let name: String
    let color: LedgerColor
    let createdAt: Date
    let deletedAt: Date?
    let schemaVersion: Int
}

/// 共用帳本上「主人買了完整版沒」那一欄（Ledger.ownerFull）：只有主人說了算，一起記的人靠它進分帳。
final class OwnerFullTests: XCTestCase {
    private let ledger = Ledger(name: "家用", color: .blue, createdAt: Date(timeIntervalSince1970: 1_000))
    private var key: String { "ledger-" + ledger.id.uuidString }

    private func at(_ seconds: Double) -> Date { Date(timeIntervalSince1970: 10_000 + seconds) }

    private func entry(_ ledger: Ledger, at seconds: Double, author: String?) -> SharedEntry {
        SharedEntry(item: .ledger(ledger), editedAt: at(seconds), author: author, tag: nil)
    }

    private func asLedger(_ item: SharedItem?) -> Ledger? {
        if case .ledger(let ledger)? = item { return ledger }
        return nil
    }

    // MARK: - 格式

    /// 沒共用過的帳本存出來跟以前一樣，沒有多欄位。
    func testPlainLedgerHasNoOwnerFullKey() throws {
        let json = try XCTUnwrap(JSONSerialization.jsonObject(with: JSONEncoder().encode(ledger)) as? [String: Any])
        XCTAssertNil(json["ownerFull"])
        XCTAssertNil(ledger.ownerFull)
    }

    func testOwnerFullRoundTrips() throws {
        for bought in [true, false] {
            let marked = ledger.withOwnerFull(bought)
            let json = try XCTUnwrap(JSONSerialization.jsonObject(with: JSONEncoder().encode(marked)) as? [String: Any])
            XCTAssertEqual(json["ownerFull"] as? Bool, bought, "欄位名不能改，見 docs/不能改的字串.md")
            let back = try JSONDecoder().decode(Ledger.self, from: JSONEncoder().encode(marked))
            XCTAssertEqual(back, marked)
            XCTAssertEqual(back.ownerFull, bought)
        }
        XCTAssertNotEqual(ledger.withOwnerFull(true), ledger.withOwnerFull(false), "不一樣才會同步出去")
        // 改名字、改顏色不會動到這一欄。
        XCTAssertEqual(ledger.withOwnerFull(true).renamed("新家", color: .green).ownerFull, true)
    }

    /// 以前存的帳本沒有這一欄，讀出來是 nil，當成沒買。
    func testOldLedgerJSONDecodesAsUnknown() throws {
        let old = LedgerBeforeOwnerFull(
            id: ledger.id, name: "家用", color: .blue, createdAt: ledger.createdAt, deletedAt: nil, schemaVersion: 1
        )
        let back = try JSONDecoder().decode(Ledger.self, from: JSONEncoder().encode(old))
        XCTAssertNil(back.ownerFull)
        XCTAssertEqual(back, ledger)
    }

    /// 舊版 app 讀到有這一欄的帳本：不認得的略過，其他照讀。
    func testOldAppSkipsOwnerFull() throws {
        let data = try JSONEncoder().encode(ledger.withOwnerFull(true))
        let old = try JSONDecoder().decode(LedgerBeforeOwnerFull.self, from: data)
        XCTAssertEqual(old.id, ledger.id)
        XCTAssertEqual(old.name, "家用")
    }

    // MARK: - 收進手機時聽誰的

    func testMemberTakesWhatArrivesAndKeepsItWhenTheFieldIsMissing() {
        let had = ledger.withOwnerFull(true)
        // 主人退款：照收到的。
        XCTAssertEqual(ledger.withOwnerFull(false).keepingOwnerFull(from: had, isOwner: false).ownerFull, false)
        // 舊版 app 改名字再送回來，那一欄不見了：留著上次知道的。
        let renamed = ledger.renamed("新家", color: .blue)
        let kept = renamed.keepingOwnerFull(from: had, isOwner: false)
        XCTAssertEqual(kept.ownerFull, true)
        XCTAssertEqual(kept.name, "新家")
        // 從沒收到過：nil，當成沒買。
        XCTAssertNil(ledger.keepingOwnerFull(from: nil, isOwner: false).ownerFull)
        XCTAssertNil(ledger.keepingOwnerFull(from: ledger, isOwner: false).ownerFull)
    }

    func testOwnerKeepsOwnValueWhateverComesBack() {
        let mine = ledger.withOwnerFull(false)
        // 成員送回來寫成買了：不算，留自己的。名字照收。
        let back = ledger.withOwnerFull(true).renamed("新家", color: .blue).keepingOwnerFull(from: mine, isOwner: true)
        XCTAssertEqual(back.ownerFull, false)
        XCTAssertEqual(back.name, "新家")
        // 送回來的沒有這一欄也一樣。
        XCTAssertEqual(ledger.keepingOwnerFull(from: ledger.withOwnerFull(true), isOwner: true).ownerFull, true)
        // 重裝過、手機上還沒有：先用雲端上自己以前寫的。
        XCTAssertEqual(ledger.withOwnerFull(true).keepingOwnerFull(from: nil, isOwner: true).ownerFull, true)
    }

    // MARK: - 兩邊都改了

    /// 成員改了名字還沒送出去，主人退款的那一份先到：名字用成員的，買了沒用主人的，送回去的也是主人的值。
    func testMemberEditDoesNotOverwriteOwnersValue() {
        var member = SharedLedgerState(ledgerId: ledger.id, isOwner: false, zoneOwner: "甲", isReady: false)
        _ = member.receive(entry(ledger.withOwnerFull(true), at: 0, author: "甲"))
        let first = member.finishFirstFetch(local: [])
        XCTAssertEqual(asLedger(first.first)?.ownerFull, true)

        let renamed = ledger.withOwnerFull(true).renamed("新家", color: .blue)
        XCTAssertEqual(member.notice([.ledger(renamed)], now: at(20)), [key])

        let merged = asLedger(member.receive(entry(ledger.withOwnerFull(false), at: 10, author: "甲")))
        XCTAssertEqual(merged?.name, "新家", "成員後改的名字留著")
        XCTAssertEqual(merged?.ownerFull, false, "買了沒照主人送來的")
        XCTAssertEqual(asLedger(member.pending[key]?.item)?.ownerFull, false, "送回去的不會把主人的值蓋掉")
        XCTAssertEqual(asLedger(member.pending[key]?.item)?.name, "新家")
    }

    /// 主人剛退款還沒送出去，成員後改的那一份（還寫著買了）先到：名字用成員的，買了沒還是主人自己的，而且會再送一次。
    func testOwnersValueSurvivesALaterMemberEdit() {
        var owner = SharedLedgerState(ledgerId: ledger.id, isOwner: true, zoneOwner: "甲", isReady: true)
        let bought = ledger.withOwnerFull(true)
        XCTAssertEqual(owner.notice([.ledger(bought)], now: at(0)), [key])
        XCTAssertFalse(owner.sent(key, entry(bought, at: 0, author: nil)))

        XCTAssertEqual(owner.notice([.ledger(ledger.withOwnerFull(false))], now: at(5)), [key])
        let fromMember = bought.renamed("新家", color: .blue)
        let merged = asLedger(owner.receive(entry(fromMember, at: 30, author: "乙")))
        XCTAssertEqual(merged?.name, "新家")
        XCTAssertEqual(merged?.ownerFull, false)
        XCTAssertEqual(asLedger(owner.pending[key]?.item)?.ownerFull, false, "主人的值還排著要送")
    }

    /// 沒有這一欄的帳本照原本的規則合，後改的算數。
    func testLedgersWithoutTheFieldMergeAsBefore() {
        var member = SharedLedgerState(ledgerId: ledger.id, isOwner: false, zoneOwner: "甲", isReady: false)
        _ = member.receive(entry(ledger, at: 0, author: "甲"))
        _ = member.finishFirstFetch(local: [])
        _ = member.notice([.ledger(ledger.renamed("我改的", color: .blue))], now: at(5))
        let merged = asLedger(member.receive(entry(ledger.renamed("主人改的", color: .blue), at: 10, author: "甲")))
        XCTAssertEqual(merged?.name, "主人改的")
        XCTAssertNil(merged?.ownerFull)
        XCTAssertNil(member.pending[key])
    }
}
