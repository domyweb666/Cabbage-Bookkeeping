import XCTest
@testable import FinanceCore

private let epoch = Date(timeIntervalSince1970: 0)
private let tripID = UUID()

private func tx(_ amount: Int, _ day: String, _ category: String = "飲食", ledger: UUID? = nil) -> Txn {
    let c = Categories.named(category)
    return Txn(
        fields: TxnFields(type: c.kind, amount: amount, occurredOn: day, categoryId: c.id),
        createdAt: epoch, timeZone: "Asia/Taipei", ledgerId: ledger
    )
}

private func yen(_ rate: Int = 210_000) -> TravelMoney {
    TravelMoney(code: "JPY", rateMicros: rate)!
}

private func tripLedger(_ money: TravelMoney? = yen(), name: String = "東京") -> Ledger {
    Ledger(id: tripID, name: name, color: .blue, createdAt: epoch).withTravel(money)
}

/// 多幣別以前的 app 認得的帳本欄位。用來確認舊版讀到新資料不會壞。
private struct OldLedger: Codable {
    let id: UUID
    var name: String
    var color: LedgerColor
    let createdAt: Date
    var deletedAt: Date?
    let schemaVersion: Int
}

// MARK: - 換算

final class TravelMathTests: XCTestCase {
    /// 沒有小數的錢：1,000 日圓、匯率 0.21，是 210 元。
    func testWholeCurrency() {
        XCTAssertEqual(Travel.twd(1_000, rateMicros: 210_000), 210)
        XCTAssertEqual(Travel.twd(12_340, rateMicros: 210_000), 2_591, "2591.4 捨去")
        XCTAssertEqual(yen().twd(48_000), 10_080)
    }

    /// 四捨五入到元，剛好一半進位。
    func testRoundsHalfUp() {
        XCTAssertEqual(Travel.twd(5, rateMicros: 210_000), 1, "1.05")
        XCTAssertEqual(Travel.twd(50, rateMicros: 210_000), 11, "10.5 進位")
        XCTAssertEqual(Travel.twd(2, rateMicros: 210_000), 0, "0.42")
        XCTAssertEqual(Travel.twd(3, rateMicros: 210_000), 1, "0.63")
        XCTAssertEqual(Travel.twd(1, rateMicros: 500_000), 1, "0.5 進位")
        XCTAssertEqual(Travel.twd(1, rateMicros: 499_999), 0)
    }

    /// 匯率比 1 大的錢（美元、歐元）：匯率可以有小數，金額是整數。
    func testCurrencyWorthMoreThanOne() {
        XCTAssertEqual(Travel.twd(3, rateMicros: 32_500_000), 98, "97.5 進位")
        XCTAssertEqual(Travel.twd(120, rateMicros: 32_150_000), 3_858)
        XCTAssertEqual(Travel.twd(1, rateMicros: 34_800_000), 35, "34.8")
        XCTAssertEqual(Travel.twd(250, rateMicros: 920_000), 230, "泰銖 0.92")
    }

    /// 很小的匯率（越南盾 0.0013）。
    func testTinyRate() {
        XCTAssertEqual(Travel.twd(100_000, rateMicros: 1_300), 130)
        XCTAssertEqual(Travel.twd(1, rateMicros: 1_300), 0)
        XCTAssertEqual(Travel.twd(385, rateMicros: 1_300), 1, "0.5005 進位")
        XCTAssertEqual(Travel.twd(2_500_000, rateMicros: 1_250), 3_125)
    }

    /// 匯率改了，同一筆金額約合的台幣跟著變；整本的總額也是。
    func testChangingTheRateChangesTheTotal() throws {
        let rows = [tx(1_200, "2026-12-01", ledger: tripID), tx(480, "2026-12-02", "交通", ledger: tripID)]
        let before = Travel.spent(rows, money: yen())
        XCTAssertEqual(before.local, 1_680)
        XCTAssertEqual(before.twd, 353, "352.8")
        let changed = try XCTUnwrap(yen().rated(225_000))
        let after = Travel.spent(rows, money: changed)
        XCTAssertEqual(after.local, 1_680, "當地的金額不動")
        XCTAssertEqual(after.twd, 378)
        XCTAssertEqual(changed.code, "JPY")
    }

    /// 匯率是 0、負的、大到離譜，都不能用；硬拿來算是 0，不會當掉。
    func testBadRatesAreRejected() {
        XCTAssertNil(TravelMoney(code: "JPY", rateMicros: 0))
        XCTAssertNil(TravelMoney(code: "JPY", rateMicros: -210_000))
        XCTAssertNil(TravelMoney(code: "JPY", rateMicros: Travel.maxRate + 1))
        XCTAssertNotNil(TravelMoney(code: "JPY", rateMicros: Travel.maxRate))
        XCTAssertNotNil(TravelMoney(code: "JPY", rateMicros: 1))
        XCTAssertNil(yen().rated(0))
        XCTAssertNil(yen().rated(-1))
        XCTAssertEqual(Travel.twd(1_000, rateMicros: 0), 0)
        XCTAssertEqual(Travel.twd(1_000, rateMicros: -5), 0)
        XCTAssertEqual(Travel.twd(1_000, rateMicros: Int.min), 0)
        XCTAssertEqual(Travel.twd(1_000, rateMicros: Int.max), 0)
    }

    /// 超大的金額不溢位：放得下就照算，放不下停在最大的整數。
    func testHugeAmountsDoNotOverflow() {
        // 記帳畫面最多打九位數。
        XCTAssertEqual(Travel.twd(999_999_999, rateMicros: 210_000), 210_000_000, "209,999,999.79")
        XCTAssertEqual(Travel.twd(999_999_999, rateMicros: Travel.maxRate), 999_999_999_000_000)
        XCTAssertEqual(Travel.twd(1_000_000_000_000, rateMicros: 32_500_000), 32_500_000_000_000)
        XCTAssertEqual(Travel.twd(Int.max, rateMicros: Travel.maxRate), Int.max)
        XCTAssertEqual(Travel.twd(Int.max, rateMicros: 2_000_000), Int.max)
        XCTAssertEqual(Travel.twd(Int.max, rateMicros: 1_000_000), Int.max, "匯率 1：原數")
        XCTAssertEqual(Travel.twd(Int.max, rateMicros: 500_000), Int.max / 2 + 1, "一半，尾數 .5 進位")
        XCTAssertEqual(Travel.twd(Int.min, rateMicros: Travel.maxRate), -Int.max)
    }

    /// 負的金額（收入減支出是負的）照正的算完再加回負號。
    func testNegativeAmounts() {
        XCTAssertEqual(Travel.twd(-1_000, rateMicros: 210_000), -210)
        XCTAssertEqual(Travel.twd(-50, rateMicros: 210_000), -11)
        XCTAssertEqual(Travel.twd(0, rateMicros: 210_000), 0)
    }

    /// 整本的支出：只加還在的支出，收入和刪掉的不算。先加總再換算，不是每筆各自四捨五入。
    func testSpentCountsLiveExpensesOnly() {
        var gone = tx(9_999, "2026-12-01", ledger: tripID)
        gone.deletedAt = epoch
        let rows = [
            tx(2, "2026-12-01", ledger: tripID), tx(2, "2026-12-01", ledger: tripID), tx(2, "2026-12-02", ledger: tripID),
            tx(50_000, "2026-12-02", "薪水", ledger: tripID), gone,
        ]
        let spent = Travel.spent(rows, money: yen())
        XCTAssertEqual(spent.local, 6)
        XCTAssertEqual(spent.twd, 1, "6 × 0.21 = 1.26；每筆各自算會是 0")
        let plain = Travel.spent(rows, money: nil)
        XCTAssertEqual(plain.local, 6)
        XCTAssertEqual(plain.twd, 6, "一般的帳本兩個數字一樣")
    }
}

// MARK: - 匯率怎麼打、幣別

final class TravelInputTests: XCTestCase {
    func testParseRate() {
        XCTAssertEqual(Travel.parseRate("0.21"), 210_000)
        XCTAssertEqual(Travel.parseRate("32"), 32_000_000)
        XCTAssertEqual(Travel.parseRate("32.5"), 32_500_000)
        XCTAssertEqual(Travel.parseRate(".5"), 500_000)
        XCTAssertEqual(Travel.parseRate("4."), 4_000_000)
        XCTAssertEqual(Travel.parseRate(" 0.0013 "), 1_300)
        XCTAssertEqual(Travel.parseRate("０．２１"), 210_000, "全形")
        XCTAssertEqual(Travel.parseRate("0,21"), 210_000, "有些地區的數字鍵盤給逗號")
        XCTAssertEqual(Travel.parseRate("0.1234567"), 123_456, "小數第七位以後不看")
        XCTAssertEqual(Travel.parseRate("1000000"), Travel.maxRate)
    }

    func testParseRateRejectsBadInput() {
        XCTAssertNil(Travel.parseRate(""))
        XCTAssertNil(Travel.parseRate("."))
        XCTAssertNil(Travel.parseRate("0"))
        XCTAssertNil(Travel.parseRate("0.0"))
        XCTAssertNil(Travel.parseRate("0.0000001"), "小到變成 0")
        XCTAssertNil(Travel.parseRate("-1"))
        XCTAssertNil(Travel.parseRate("1.2.3"))
        XCTAssertNil(Travel.parseRate("1,2.3"))
        XCTAssertNil(Travel.parseRate("abc"))
        XCTAssertNil(Travel.parseRate("0.21元"))
        XCTAssertNil(Travel.parseRate("1000001"), "太大")
        XCTAssertNil(Travel.parseRate("99999999"), "太多位")
    }

    func testRateTextRoundTrips() {
        XCTAssertEqual(Travel.rateText(210_000), "0.21")
        XCTAssertEqual(Travel.rateText(32_000_000), "32")
        XCTAssertEqual(Travel.rateText(32_500_000), "32.5")
        XCTAssertEqual(Travel.rateText(1_300), "0.0013")
        XCTAssertEqual(Travel.rateText(1), "0.000001")
        XCTAssertEqual(Travel.rateText(1_234_500_000), "1,234.5")
        for rate in [1, 1_300, 210_000, 920_000, 4_500_000, 32_150_000, Travel.maxRate] {
            let typed = Travel.rateText(rate).replacingOccurrences(of: ",", with: "")
            XCTAssertEqual(Travel.parseRate(typed), rate)
        }
    }

    func testCleanCode() {
        XCTAssertEqual(Travel.cleanCode("jpy"), "JPY")
        XCTAssertEqual(Travel.cleanCode(" chf "), "CHF")
        XCTAssertEqual(Travel.cleanCode("ＵＳＤ"), "USD")
        XCTAssertEqual(Travel.cleanCode("ｕｓｄ"), "USD")
        XCTAssertNil(Travel.cleanCode("TWD"), "台幣不用開旅行帳本")
        XCTAssertNil(Travel.cleanCode("ntd"))
        XCTAssertNil(Travel.cleanCode("US"))
        XCTAssertNil(Travel.cleanCode("USDT"))
        XCTAssertNil(Travel.cleanCode("U$D"))
        XCTAssertNil(Travel.cleanCode("日圓"))
        XCTAssertNil(Travel.cleanCode(""))
        XCTAssertNil(TravelMoney(code: "TWD", rateMicros: 1_000_000))
        XCTAssertEqual(TravelMoney(code: "jpy", rateMicros: 210_000)?.code, "JPY")
    }

    func testCurrencies() {
        XCTAssertEqual(Travel.common.map(\.code), [
            "JPY", "KRW", "USD", "EUR", "THB", "HKD", "CNY", "VND", "SGD", "GBP", "AUD", "MYR",
        ])
        XCTAssertEqual(Set(Travel.common.map(\.code)).count, Travel.common.count)
        for item in Travel.common {
            XCTAssertEqual(Travel.cleanCode(item.code), item.code)
            XCTAssertFalse(item.name.isEmpty)
            XCTAssertFalse(item.sign.isEmpty)
        }
        XCTAssertEqual(Travel.currency("JPY").name, "日圓")
        XCTAssertEqual(Travel.currency("JPY").sign, "¥")
        XCTAssertEqual(Travel.common.filter { !$0.hasCents }.map(\.code), ["JPY", "KRW", "VND"])
        let other = Travel.currency("CHF")
        XCTAssertEqual(other.name, "CHF")
        XCTAssertEqual(other.sign, "CHF ")
        XCTAssertTrue(other.hasCents)
    }
}

// MARK: - 金額前後的記號

final class TravelSignTests: XCTestCase {
    override func tearDown() {
        Travel.use(nil)
        super.tearDown()
    }

    func testSignFollowsTheLedger() {
        XCTAssertEqual(Money.format(1_200), "NT$1,200")
        XCTAssertEqual(Money.worded(1_200), "1,200 元")
        Travel.use(yen())
        XCTAssertEqual(Money.format(1_200), "¥1,200")
        XCTAssertEqual(Money.worded(1_200), "1,200 日圓")
        XCTAssertEqual(Money.twd(252), "NT$252", "約合台幣的那個數字一定寫 NT$")
        Travel.use(TravelMoney(code: "CHF", rateMicros: 36_000_000))
        XCTAssertEqual(Money.format(80), "CHF 80")
        XCTAssertEqual(Money.worded(80), "80 CHF")
        Travel.use(nil)
        XCTAssertEqual(Money.format(1_200), "NT$1,200")
        XCTAssertEqual(Money.worded(1_200), "1,200 元")
    }

    /// 固定支出的提醒是每一本都會發，不看現在開著哪一本：沒講是哪一種錢就是台幣。
    func testReminderDoesNotFollowTheCurrentLedger() {
        Travel.use(yen())
        XCTAssertEqual(FixedReminderPlan.body(lead: .oneDay, title: "Netflix", amount: 390), "明天扣 Netflix NT$390")
        XCTAssertEqual(FixedReminderPlan.body(lead: .threeDays, title: "網卡", money: "¥3,000"), "3 天後扣 網卡 ¥3,000")
    }

    /// 小工具的快照帶著記號；以前存的沒有這一欄，讀得開，照舊是台幣。
    func testWidgetSnapshotCarriesTheSign() throws {
        let plain = WidgetSnapshot(today: "2026-12-25", transactions: [], budgets: [], fixed: [])
        let plainData = try JSONEncoder().encode(plain)
        XCTAssertFalse(String(decoding: plainData, as: UTF8.self).contains("sign"), "一般的帳本存檔不多這一欄")
        XCTAssertNil(try JSONDecoder().decode(WidgetSnapshot.self, from: plainData).sign)

        let trip = WidgetSnapshot(today: "2026-12-25", transactions: [], budgets: [], fixed: [], sign: "¥")
        let back = try JSONDecoder().decode(WidgetSnapshot.self, from: JSONEncoder().encode(trip))
        XCTAssertEqual(back.sign, "¥")
        XCTAssertEqual(back, trip)
        XCTAssertNotEqual(plain, trip, "換到旅行帳本，小工具要重畫")
        XCTAssertEqual(back.schemaVersion, WidgetSnapshot.currentSchema, "舊的小工具讀得到，版本不用加")
    }
}

// MARK: - 帳本的格式、同步、匯出

final class TravelLedgerTests: XCTestCase {
    /// 一般的帳本存出來跟以前一模一樣，沒有多欄位。
    func testPlainLedgerEncodesAsBefore() throws {
        let plain = Ledger(id: tripID, name: "旅行", color: .blue, createdAt: epoch)
        let json = try XCTUnwrap(JSONSerialization.jsonObject(with: JSONEncoder().encode(plain)) as? [String: Any])
        XCTAssertEqual(Set(json.keys), ["id", "name", "color", "createdAt", "schemaVersion"])
        XCTAssertNil(plain.travel)
        XCTAssertFalse(plain.isTravel)
        XCTAssertEqual(plain.schemaVersion, Ledger.currentSchema)
        XCTAssertNil(Ledger.main.travel)
    }

    /// 以前存的帳本沒有幣別那一欄，讀出來是一般的帳本。
    func testOldLedgerJSONDecodes() throws {
        let old = OldLedger(id: tripID, name: "旅行", color: .olive, createdAt: epoch, deletedAt: nil, schemaVersion: 1)
        let ledger = try JSONDecoder().decode(Ledger.self, from: JSONEncoder().encode(old))
        XCTAssertNil(ledger.travel)
        XCTAssertEqual(ledger.name, "旅行")
        XCTAssertEqual(ledger.color, .olive)
        XCTAssertEqual(ledger, Ledger(id: tripID, name: "旅行", color: .olive, createdAt: epoch))
    }

    func testTravelLedgerRoundTrips() throws {
        let ledger = tripLedger()
        let back = try JSONDecoder().decode(Ledger.self, from: JSONEncoder().encode(ledger))
        XCTAssertEqual(back, ledger)
        XCTAssertEqual(back.travel?.code, "JPY")
        XCTAssertEqual(back.travel?.rateMicros, 210_000)
        XCTAssertTrue(back.isTravel)
        // 改名字、改顏色不會動到幣別。
        XCTAssertEqual(back.renamed("大阪", color: .green).travel, yen())
        XCTAssertNotEqual(ledger, tripLedger(yen(225_000)), "匯率不一樣就是不一樣，才會同步出去")
    }

    /// 舊版 app 讀到旅行帳本：不認得的那一欄略過，其他照讀，不會壞。
    func testOldAppReadsTravelLedgerAsPlain() throws {
        let old = try JSONDecoder().decode(OldLedger.self, from: JSONEncoder().encode(tripLedger()))
        XCTAssertEqual(old.id, tripID)
        XCTAssertEqual(old.name, "東京")
        XCTAssertEqual(old.schemaVersion, 1)
    }

    /// 存檔壞掉（匯率變成 0）讀得開，但不能用，不會拿來換算。
    func testBrokenRateIsNotUsed() throws {
        var json = try XCTUnwrap(JSONSerialization.jsonObject(with: JSONEncoder().encode(tripLedger())) as? [String: Any])
        json["travel"] = ["code": "JPY", "rateMicros": 0]
        let broken = try JSONDecoder().decode(Ledger.self, from: JSONSerialization.data(withJSONObject: json))
        XCTAssertEqual(broken.travel?.isValid, false)
        XCTAssertEqual(broken.travel?.twd(1_000), 0)
        XCTAssertTrue(Travel.table([broken]).isEmpty)
        XCTAssertFalse(SharedItem.ledger(broken).fits(tripID), "別人傳來壞掉的匯率不收")
        XCTAssertTrue(SharedItem.ledger(tripLedger()).fits(tripID))
        XCTAssertTrue(SharedItem.ledger(Ledger(id: tripID, name: "旅行", color: .blue, createdAt: epoch)).fits(tripID))

        json["travel"] = ["code": "jpy!", "rateMicros": 210_000]
        let badCode = try JSONDecoder().decode(Ledger.self, from: JSONSerialization.data(withJSONObject: json))
        XCTAssertEqual(badCode.travel?.isValid, false)
    }

    func testTable() {
        let plain = Ledger(name: "家用", color: .green, createdAt: epoch)
        let table = Travel.table([.main, plain, tripLedger()])
        XCTAssertEqual(table, [tripID: yen()])
    }

    // MARK: 同步

    private func entry(_ state: SharedLedgerState, _ key: String) throws -> SharedEntry {
        let waiting = try XCTUnwrap(state.pending[key])
        return SharedEntry(item: waiting.item, editedAt: waiting.editedAt, author: nil, tag: nil)
    }

    /// 一起出國：幣別和匯率跟著帳本送給對方；一邊改匯率，另一邊收得到。
    func testRateSyncsWithTheLedger() throws {
        var a = SharedLedgerState(ledgerId: tripID, isOwner: true, zoneOwner: "a", isReady: true)
        var b = SharedLedgerState(ledgerId: tripID, isOwner: false, zoneOwner: "a", isReady: true)
        let key = SharedItem.ledger(tripLedger()).key
        let now = Date(timeIntervalSince1970: 1_000)

        XCTAssertEqual(a.notice([.ledger(tripLedger())], now: now), [key])
        let first = try entry(a, key)
        _ = a.sent(key, first)
        XCTAssertEqual(b.receive(first), .ledger(tripLedger()))

        // 回國後 A 把匯率改成實際換到的。
        let changed = tripLedger(yen(225_000))
        XCTAssertEqual(a.notice([.ledger(changed)], now: now.addingTimeInterval(60)), [key])
        let second = try entry(a, key)
        _ = a.sent(key, second)
        guard case .ledger(let got)? = b.receive(second) else { return XCTFail("B 要收到新的匯率") }
        XCTAssertEqual(got.travel?.rateMicros, 225_000)
        XCTAssertEqual(got.travel?.code, "JPY")
        // 沒有再改，就沒有東西要送。
        XCTAssertEqual(a.notice([.ledger(changed)], now: now.addingTimeInterval(120)), [])
        XCTAssertEqual(b.notice([.ledger(got)], now: now.addingTimeInterval(120)), [])
    }

    /// 舊版 app 不認得幣別：它改名字再送回來時那一欄不見了。手機上的幣別要留著，名字用它改的，然後補送回去。
    func testOldAppRenameDoesNotStripTheCurrency() throws {
        var a = SharedLedgerState(ledgerId: tripID, isOwner: true, zoneOwner: "a", isReady: true)
        let mine = tripLedger()
        let key = SharedItem.ledger(mine).key
        let now = Date(timeIntervalSince1970: 1_000)
        _ = a.notice([.ledger(mine)], now: now)
        _ = a.sent(key, try entry(a, key))

        // 舊版讀進來、改名字、送回來。
        var old = try JSONDecoder().decode(OldLedger.self, from: JSONEncoder().encode(mine))
        old.name = "東京大阪"
        let stripped = try JSONDecoder().decode(Ledger.self, from: JSONEncoder().encode(old))
        XCTAssertNil(stripped.travel)
        let arrived = SharedEntry(
            item: .ledger(stripped), editedAt: now.addingTimeInterval(60), author: "b", tag: nil
        )
        guard case .ledger(let received)? = a.receive(arrived) else { return XCTFail("A 要收到改過的名字") }
        let kept = received.keepingTravel(from: mine)
        XCTAssertEqual(kept.name, "東京大阪")
        XCTAssertEqual(kept.travel, yen(), "幣別和匯率留著")
        // 手機上的跟雲端那一份不一樣了，下一輪會補送回去。
        XCTAssertEqual(a.notice([.ledger(kept)], now: now.addingTimeInterval(120)), [key])
        guard case .ledger(let resent) = try entry(a, key).item else { return XCTFail("補送的要是帳本") }
        XCTAssertEqual(resent.travel, yen())
    }

    func testKeepingTravel() {
        let mine = tripLedger()
        // 對方改了匯率：用對方的。
        let theirs = tripLedger(yen(225_000))
        XCTAssertEqual(theirs.keepingTravel(from: mine).travel?.rateMicros, 225_000)
        // 手機上本來就是一般的帳本：還是一般的。
        let plain = Ledger(id: tripID, name: "旅行", color: .blue, createdAt: epoch)
        XCTAssertNil(plain.keepingTravel(from: plain).travel)
        XCTAssertNil(plain.keepingTravel(from: nil).travel)
        // 第一次收到（手機上還沒有這一本）：照收到的。
        XCTAssertEqual(mine.keepingTravel(from: nil), mine)
    }

    // MARK: 匯出

    /// 匯出多兩欄放最後：幣別、台幣金額。前面的欄位位置不動。
    func testCSVAddsCurrencyAndTWDAtTheEnd() {
        XCTAssertEqual(
            Array(CSVExport.header.prefix(11)),
            ["日期", "類型", "金額", "分類", "備註", "一次性", "記錄時間", "時區", "帳本", "編號", "來源"]
        )
        XCTAssertEqual(Array(CSVExport.header.suffix(2)), ["幣別", "台幣金額"])

        let home = tx(188, "2026-12-01")
        let away = tx(1_200, "2026-12-02", ledger: tripID)
        let csv = CSVExport.make(transactions: [home, away], book: CategoryBook(), ledgers: [tripLedger()])
        let lines = csv.components(separatedBy: "\r\n")
        XCTAssertTrue(lines[0].hasSuffix(",時區,帳本,編號,來源,幣別,台幣金額"))
        let first = lines[1].components(separatedBy: ",")
        let second = lines[2].components(separatedBy: ",")
        XCTAssertEqual(first.count, 13)
        XCTAssertEqual(second.count, 13)
        XCTAssertEqual(first[2], "188")
        XCTAssertEqual(first[8], "我的帳本")
        XCTAssertEqual(Array(first.suffix(2)), ["TWD", "188"])
        XCTAssertEqual(second[2], "1200", "金額那一欄是當地的錢，跟畫面上一樣")
        XCTAssertEqual(second[8], "東京")
        XCTAssertEqual(second[9], away.id.uuidString)
        XCTAssertEqual(Array(second.suffix(2)), ["JPY", "252"])
    }

    /// 沒給帳本（或帳本刪掉找不到）：當台幣，兩個金額一樣。
    func testCSVWithoutLedgersIsAllTWD() {
        let csv = CSVExport.make(transactions: [tx(1_200, "2026-12-02", ledger: tripID)], book: CategoryBook())
        let row = csv.components(separatedBy: "\r\n")[1].components(separatedBy: ",")
        XCTAssertEqual(Array(row.suffix(2)), ["TWD", "1200"])
    }
}
