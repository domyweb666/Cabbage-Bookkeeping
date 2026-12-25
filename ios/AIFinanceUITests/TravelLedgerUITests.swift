import XCTest

/// 旅行帳本的畫面測試（截圖 520 起）。資料放記憶體。
/// 啟動參數：`-fullVersion` 是買過的，沒帶會先到付費頁（假商店，不連 Apple）；
/// `-travelDemo` 多一本「東京五天」：日圓、1 日圓 = 0.21 台幣，三筆支出共 6,680 日圓（約 NT$1,403）。
/// helper 照別的測試檔抄（那邊是 private），改那邊不影響這裡。
final class TravelLedgerUITests: XCTestCase {
    private var app: XCUIApplication!

    override func setUp() {
        continueAfterFailure = false
        app = XCUIApplication()
        app.launchArguments = [
            "-memoryStore", "-slowToast", "-today", "2026-12-25", "-noAutoEntry",
            "-AppleLanguages", "(zh-Hant)", "-AppleLocale", "zh_TW",
        ]
    }

    private func shot(_ name: String) {
        Thread.sleep(forTimeInterval: 1)
        let attachment = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }

    private func any(_ id: String) -> XCUIElement {
        app.descendants(matching: .any)[id].firstMatch
    }

    private func wait(_ id: String, contains fragment: String, timeout: TimeInterval = 30) -> Bool {
        let predicate = NSPredicate(format: "label CONTAINS %@", fragment)
        let expectation = XCTNSPredicateExpectation(predicate: predicate, object: any(id))
        return XCTWaiter.wait(for: [expectation], timeout: timeout) == .completed
    }

    private func disappears(_ element: XCUIElement, timeout: TimeInterval = 30) -> Bool {
        let expectation = XCTNSPredicateExpectation(predicate: NSPredicate(format: "exists == false"), object: element)
        return XCTWaiter.wait(for: [expectation], timeout: timeout) == .completed
    }

    private var menuButton: XCUIElement { app.buttons["menuButton"] }

    /// 回到主畫面：推進去的頁按左上角的返回，一層一層退。
    private func backToHome() {
        for _ in 0..<5 {
            if menuButton.exists, menuButton.isHittable { return }
            let named = app.buttons["BackButton"].firstMatch
            let back = named.exists ? named : app.navigationBars.buttons.firstMatch
            guard back.exists else { break }
            back.tap()
            _ = menuButton.waitForExistence(timeout: 3)
        }
        XCTAssertTrue(menuButton.waitForExistence(timeout: 30), "要回到主畫面")
    }

    /// 打開 app，走到設定 › 帳本，停在帳本清單。
    private func openLedgers(_ extra: [String] = []) {
        app.launchArguments += extra
        app.launch()
        XCTAssertTrue(menuButton.waitForExistence(timeout: 60))
        let settings = app.buttons["menu_設定"]
        for _ in 0..<3 {
            menuButton.tap()
            if settings.waitForExistence(timeout: 5) { break }
        }
        // 選單滑出來要一點時間，慢的機器會按不到。
        for _ in 0..<20 where !settings.isHittable { Thread.sleep(forTimeInterval: 0.5) }
        settings.tapMenuRow()
        let row = app.buttons["ledgersRow"]
        XCTAssertTrue(row.waitForExistence(timeout: 30))
        row.tap()
        let add = app.buttons["travelAdd"]
        if !add.waitForExistence(timeout: 10), row.exists { row.tap() }
        XCTAssertTrue(add.waitForExistence(timeout: 30), "帳本清單最下面要有開旅行帳本")
    }

    /// 在帳本清單換到那一本，再回主畫面。
    private func switchTo(_ name: String) {
        let row = any("ledgerRow_\(name)")
        XCTAssertTrue(row.waitForExistence(timeout: 30))
        row.tap()
        backToHome()
    }

    /// 打開開旅行帳本那一頁，填名字和匯率（幣別不動就是日圓）。停在還沒按「開這一本」。
    private func fillNewTrip(name: String, rate: String) {
        app.buttons["travelAdd"].tap()
        let field = app.textFields["travelName"]
        XCTAssertTrue(field.waitForExistence(timeout: 30))
        XCTAssertFalse(app.buttons["travelSave"].isEnabled, "還沒填不能開")
        field.tap()
        field.typeText(name)
        XCTAssertFalse(app.buttons["travelSave"].isEnabled, "沒填匯率不能開")
        let rateField = app.textFields["travelRate"]
        rateField.tap()
        rateField.typeText(rate)
    }

    /// 打開記一筆，按數字、選分類，停在還沒按記下。
    private func typeEntry(_ keys: [String], category: String) {
        backToHome()
        let add = app.buttons["entryButton"]
        XCTAssertTrue(add.waitForExistence(timeout: 30))
        add.tap()
        if !app.buttons["entrySave"].waitForExistence(timeout: 10), add.exists, add.isHittable { add.tap() }
        XCTAssertTrue(app.buttons["entrySave"].waitForExistence(timeout: 30))
        for key in keys { app.buttons["key_\(key)"].tap() }
        app.buttons["category_\(category)"].tap()
    }

    private func saveEntry() {
        app.buttons["entrySave"].tap()
        XCTAssertTrue(disappears(app.buttons["entrySave"]), "記下之後記一筆收起來")
        XCTAssertTrue(wait("toastText", contains: "記好了"))
    }

    // MARK: - 沒買

    /// 沒買：點開旅行帳本先到付費頁，上面寫為什麼；按先不用回帳本清單，沒有開。
    func testTravelLedgerNeedsFullVersion() {
        openLedgers()
        shot("520-帳本清單-開旅行帳本")
        app.buttons["travelAdd"].tap()
        let reason = any("fullReason")
        XCTAssertTrue(reason.waitForExistence(timeout: 30))
        XCTAssertEqual(reason.label, "開旅行帳本要完整版。")
        XCTAssertFalse(app.textFields["travelName"].exists)
        shot("521-旅行帳本-沒買先到付費頁")
        app.buttons["fullClose"].tap()
        XCTAssertTrue(app.buttons["travelAdd"].waitForExistence(timeout: 30))
        XCTAssertFalse(app.textFields["travelName"].exists, "沒買就不會開")
    }

    // MARK: - 開一本、記一筆

    /// 買過的人開一本日圓帳本、記一筆：畫面上是日圓，下面寫約合台幣多少。換回「我的帳本」還是 NT$。
    func testOpenYenLedgerAndRecord() {
        openLedgers(["-fullVersion"])
        fillNewTrip(name: "東京", rate: "0.21")
        XCTAssertTrue(wait("travelRateExample", contains: "1,000 日圓約 210 元"), "舉例讓人確認有沒有填反")
        shot("522-開旅行帳本")
        XCTAssertTrue(app.buttons["travelSave"].isEnabled)
        app.buttons["travelSave"].tap()
        XCTAssertTrue(any("ledgerRow_東京").waitForExistence(timeout: 30), "開好會出現在清單上")
        XCTAssertTrue(wait("ledgerRow_東京", contains: "這個月 ¥0，約 NT$0"))

        typeEntry(["1", "2", "0", "0"], category: "飲食")
        XCTAssertTrue(wait("travelEntryAbout", contains: "約 NT$252"), "打金額的時候就看得到約合台幣多少")
        XCTAssertFalse(app.buttons["scanInvoice"].exists, "旅行帳本不能掃台灣發票：發票是台幣")
        shot("523-旅行帳本-記一筆")
        saveEntry()

        XCTAssertTrue(wait("monthTotal", contains: "¥1,200"), "總額用當地的錢")
        XCTAssertTrue(wait("travelMonthAbout", contains: "這個月約 NT$252"))
        XCTAssertTrue(wait("travelWhole", contains: "整本 ¥1,200，約 NT$252"))
        XCTAssertTrue(wait("travelRateButton", contains: "1 日圓 = 0.21 台幣"))
        shot("524-旅行帳本-主畫面")

        // 換回「我的帳本」：金額前面變回 NT$，旅行那一塊不見。
        app.buttons["ledgerChip"].tap()
        let main = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "我的帳本")).firstMatch
        XCTAssertTrue(main.waitForExistence(timeout: 30))
        shot("525-換帳本選單-兩種錢")
        main.tap()
        XCTAssertTrue(disappears(any("travelWhole")), "一般的帳本沒有約合台幣那一塊")
        typeEntry(["1", "8", "8"], category: "飲食")
        XCTAssertFalse(any("travelEntryAbout").exists, "一般的帳本記一筆沒有那一行")
        XCTAssertTrue(app.buttons["scanInvoice"].exists, "一般的帳本照常有掃發票")
        shot("539-一般帳本-記一筆有掃發票")
        saveEntry()
        XCTAssertTrue(wait("monthTotal", contains: "NT$188"))
    }

    // MARK: - 改匯率

    /// 改匯率：寫清楚整本的台幣金額會跟著重算；存了之後當地的金額不動，約合台幣的跟著變。
    func testChangingRateRecountsTWD() {
        openLedgers(["-fullVersion", "-travelDemo"])
        XCTAssertTrue(wait("ledgerRow_東京五天", contains: "這個月 ¥6,680，約 NT$1,403"))
        XCTAssertTrue(wait("ledgerRow_我的帳本", contains: "這個月 NT$0"))
        switchTo("東京五天")
        XCTAssertTrue(wait("travelWhole", contains: "整本 ¥6,680，約 NT$1,403"))

        app.buttons["travelRateButton"].tap()
        let warning = any("travelRateWarning")
        XCTAssertTrue(warning.waitForExistence(timeout: 30))
        XCTAssertTrue(warning.label.contains("整本的台幣金額會跟著重算"))
        let field = app.textFields["travelRate"]
        XCTAssertEqual(field.value as? String, "0.21", "打開是現在的匯率")
        shot("526-改匯率")
        // 點欄位的最右邊，游標在最後面，把原本的刪掉再打。
        field.coordinate(withNormalizedOffset: CGVector(dx: 0.95, dy: 0.5)).tap()
        field.typeText(String(repeating: XCUIKeyboardKey.delete.rawValue, count: 6))
        field.typeText("0.25")
        XCTAssertTrue(wait("travelRateExample", contains: "1,000 日圓約 250 元"))
        app.buttons["travelRateSave"].tap()

        XCTAssertTrue(wait("travelWhole", contains: "整本 ¥6,680，約 NT$1,670"), "當地的金額不動，台幣跟著重算")
        XCTAssertTrue(wait("travelRateButton", contains: "1 日圓 = 0.25 台幣"))
        XCTAssertTrue(wait("monthTotal", contains: "¥6,680"))
        shot("527-改匯率之後")
    }

    // MARK: - 退款之後

    /// 退款之後：已經開的旅行帳本照常能看、能記、能改匯率，只是不能再開新的。
    func testRevokedKeepsTravelLedgerButLocksNewOnes() {
        openLedgers(["-storeDemo", "revoked", "-travelDemo"])
        app.buttons["travelAdd"].tap()
        XCTAssertTrue(any("fullReason").waitForExistence(timeout: 30), "要開新的才會到付費頁")
        app.buttons["fullClose"].tap()
        XCTAssertTrue(app.buttons["travelAdd"].waitForExistence(timeout: 30))

        switchTo("東京五天")
        XCTAssertTrue(wait("travelWhole", contains: "整本 ¥6,680，約 NT$1,403"))
        typeEntry(["3", "0", "0"], category: "交通")
        XCTAssertTrue(wait("travelEntryAbout", contains: "約 NT$63"))
        saveEntry()
        XCTAssertTrue(wait("travelWhole", contains: "整本 ¥6,980，約 NT$1,466"))
        XCTAssertFalse(app.buttons["fullBuy"].exists, "已經開的照常能記")
        shot("528-退款後照常能記")
    }

    // MARK: - 有小數的錢

    /// 美元：第一版只記整數，記一筆還沒打數字時先講。
    func testDollarLedgerSaysWholeNumbersOnly() {
        openLedgers(["-fullVersion"])
        app.buttons["travelAdd"].tap()
        let name = app.textFields["travelName"]
        XCTAssertTrue(name.waitForExistence(timeout: 30))
        name.tap()
        name.typeText("紐約")
        // 幣別是系統選單：點開、選美元。
        let byID = any("travelCurrency")
        let picker = byID.exists
            ? byID : app.buttons.matching(NSPredicate(format: "label CONTAINS %@", "日圓 JPY")).firstMatch
        picker.tap()
        let dollar = app.buttons["美元 USD"]
        XCTAssertTrue(dollar.waitForExistence(timeout: 30))
        dollar.tap()
        let rate = app.textFields["travelRate"]
        rate.tap()
        rate.typeText("32.5")
        XCTAssertTrue(wait("travelRateExample", contains: "1,000 美元約 32,500 元"))
        shot("529-開旅行帳本-美元")
        app.buttons["travelSave"].tap()
        XCTAssertTrue(any("ledgerRow_紐約").waitForExistence(timeout: 30))

        typeEntry([], category: "飲食")
        XCTAssertTrue(wait("travelEntryAbout", contains: "只記整數"))
        shot("530-旅行帳本-美元只記整數")
        app.buttons["key_3"].tap()
        XCTAssertTrue(wait("travelEntryAbout", contains: "約 NT$98"), "3 美元是 97.5，四捨五入")
        saveEntry()
        XCTAssertTrue(wait("monthTotal", contains: "US$3"))
        XCTAssertTrue(wait("travelWhole", contains: "整本 US$3，約 NT$98"))
    }

    // MARK: - 深色、大字

    func testTravelLedgerInDark() {
        openLedgers(["-fullVersion", "-travelDemo", "-forceDark"])
        shot("531-帳本清單-深色")
        fillNewTrip(name: "首爾", rate: "0.023")
        shot("532-開旅行帳本-深色")
        app.buttons["travelCancel"].tap()
        // 填到一半按取消會先問，這裡直接放棄。
        let discard = app.buttons.matching(NSPredicate(format: "label CONTAINS %@", "放棄")).firstMatch
        if discard.waitForExistence(timeout: 3) { discard.tap() }
        switchTo("東京五天")
        XCTAssertTrue(wait("travelWhole", contains: "約 NT$1,403"))
        shot("533-旅行帳本-主畫面-深色")
        typeEntry(["5", "0", "0", "0"], category: "購物")
        XCTAssertTrue(wait("travelEntryAbout", contains: "約 NT$1,050"))
        shot("534-旅行帳本-記一筆-深色")
    }

    func testTravelLedgerInLargeText() {
        openLedgers([
            "-fullVersion", "-travelDemo",
            "-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityL",
        ])
        shot("535-帳本清單-大字")
        switchTo("東京五天")
        XCTAssertTrue(wait("travelWhole", contains: "約 NT$1,403"))
        shot("536-旅行帳本-主畫面-大字")
        let rate = app.buttons["travelRateButton"]
        for _ in 0..<4 where !rate.isHittable { app.swipeUp(velocity: .slow) }
        rate.tap()
        XCTAssertTrue(any("travelRateWarning").waitForExistence(timeout: 30))
        shot("537-改匯率-大字")
        app.buttons["travelRateCancel"].tap()
        typeEntry(["1", "2", "0", "0"], category: "飲食")
        XCTAssertTrue(wait("travelEntryAbout", contains: "約 NT$252"))
        shot("538-旅行帳本-記一筆-大字")
    }
}
