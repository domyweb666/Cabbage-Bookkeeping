import XCTest

/// 多帳本與存錢的畫面測試：資料放記憶體，截圖編號從 80 起。
/// helper 照主測試檔抄（那邊是 private），改那邊不影響這裡。
final class LedgersSavingsTests: XCTestCase {
    private var app: XCUIApplication!

    override func setUp() {
        continueAfterFailure = false
        app = XCUIApplication()
        app.launchArguments = [
            "-memoryStore", "-slowToast", "-today", "2026-11-25",
            "-AppleLanguages", "(zh-Hant)", "-AppleLocale", "zh_TW",
            // 開 app 不自動彈記一筆，從明細開始，要記帳就按底部那顆。
            "-noAutoEntry",
        ]
    }

    private func launch(demo: String? = nil, extra: [String] = []) {
        if let demo { app.launchArguments += ["-demo", demo] }
        app.launchArguments += extra
        app.launch()
    }

    private func shot(_ name: String) {
        let attachment = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }

    private func settledShot(_ name: String) {
        Thread.sleep(forTimeInterval: 1)
        shot(name)
    }

    private func row(_ fragments: String...) -> XCUIElement {
        let format = fragments.map { _ in "label CONTAINS %@" }.joined(separator: " AND ")
        return app.buttons.containing(NSPredicate(format: format, argumentArray: fragments)).firstMatch
    }

    private func any(_ id: String) -> XCUIElement {
        app.descendants(matching: .any)[id].firstMatch
    }

    private func wait(_ id: String, contains fragment: String, timeout: TimeInterval = 30) -> Bool {
        let predicate = NSPredicate(format: "label CONTAINS %@", fragment)
        let expectation = XCTNSPredicateExpectation(predicate: predicate, object: any(id))
        return XCTWaiter.wait(for: [expectation], timeout: timeout) == .completed
    }

    private func shows(_ fragment: String, timeout: TimeInterval = 30) -> Bool {
        app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS %@", fragment))
            .firstMatch.waitForExistence(timeout: timeout)
    }

    private func disappears(_ element: XCUIElement, timeout: TimeInterval = 30) -> Bool {
        let expectation = XCTNSPredicateExpectation(predicate: NSPredicate(format: "exists == false"), object: element)
        return XCTWaiter.wait(for: [expectation], timeout: timeout) == .completed
    }

    private func press(_ keys: String...) {
        for key in keys { app.buttons["key_\(key)"].tap() }
    }

    // 底部三格（2026-12-25）。沒帶 -aquarium 的從帳本開始，只有記一筆和帳本兩格。

    /// 分頁列的「帳本」。看得到、按得到就是停在根頁。
    private var menuButton: XCUIElement { app.ledgerTab }

    /// 回到帳本分頁：開著的視窗關掉、推進去的頁退回來。
    private func backToHome() {
        app.goLedger()
    }

    /// 去某一頁。走哪條路在 Nav.swift。
    private func openMenu(_ label: String) {
        app.open(label)
    }

    /// 以前點分頁列的一頁，現在：明細就是回主畫面，其他走各自的入口。
    private func showTab(_ label: String) {
        if label == "明細" { backToHome() } else { openMenu(label) }
    }

    /// 月份、總額卡、換帳本、存錢那一條在主畫面。
    private func showLedger() {
        backToHome()
    }

    /// 點主畫面底部的「記一筆」記一筆支出或收入，記下後視窗收起來、回到主畫面。
    private func record(_ keys: [String], category: String, income: Bool = false) {
        showLedger()
        let add = app.buttons["entryButton"]
        XCTAssertTrue(add.waitForExistence(timeout: 30))
        add.tap()
        if !app.buttons["entrySave"].waitForExistence(timeout: 10), add.exists, add.isHittable { add.tap() }
        XCTAssertTrue(app.buttons["entrySave"].waitForExistence(timeout: 30))
        if income {
            app.buttons["收入"].tap()
            XCTAssertTrue(app.buttons["category_\(category)"].waitForExistence(timeout: 10))
        }
        for key in keys { press(key) }
        app.buttons["category_\(category)"].tap()
        app.buttons["entrySave"].tap()
        XCTAssertTrue(disappears(app.buttons["entrySave"]), "記下之後記一筆收起來")
        XCTAssertTrue(wait("toastText", contains: "記好了"))
    }

    /// 點月份右邊那顆，等換帳本的視窗出來。CI 偶爾吃掉第一下，沒反應再點。
    private func openSwitcher() {
        let chip = app.buttons["ledgerChip"]
        XCTAssertTrue(chip.waitForExistence(timeout: 30))
        for _ in 0..<3 {
            if chip.exists, chip.isHittable { chip.tap() }
            if app.buttons["ledgerSwitchDone"].waitForExistence(timeout: 10) { return }
        }
        XCTFail("換帳本的視窗沒有出來")
    }

    private func openLedgers() {
        showTab("設定")
        let entry = app.buttons["ledgersRow"]
        XCTAssertTrue(entry.waitForExistence(timeout: 30))
        entry.tap()
        // CI 的模擬器忙的時候，剛換分頁的第一下會被吃掉，還停在設定頁就再點一次。
        let add = app.buttons["ledgerAdd"]
        if !add.waitForExistence(timeout: 10), entry.exists { entry.tap() }
        XCTAssertTrue(add.waitForExistence(timeout: 30))
    }

    /// 在帳本清單新增一本，建好會換過去。
    private func addLedger(_ name: String, shotName: String? = nil) {
        app.buttons["ledgerAdd"].tap()
        let field = app.textFields["ledgerName"]
        XCTAssertTrue(field.waitForExistence(timeout: 30))
        XCTAssertFalse(app.buttons["ledgerSave"].isEnabled, "沒有名字不能建")
        field.tap()
        field.typeText(name)
        if let shotName { settledShot(shotName) }
        app.buttons["ledgerSave"].tap()
        XCTAssertTrue(any("ledgerRow_\(name)").waitForExistence(timeout: 30))
    }

    // MARK: - 多帳本

    /// 新增第二本、換過去、記的只在那本；換回來看不到。
    func testSecondLedgerKeepsItsOwnRecords() {
        launch()
        record(["1", "8", "8"], category: "飲食")
        XCTAssertTrue(row("飲食", "NT$188").waitForExistence(timeout: 30))
        XCTAssertTrue(wait("ledgerChip", contains: "我的帳本"), "只有一本時也在，寫現在是哪一本")
        XCTAssertFalse(any("savingsBar").exists, "沒在存錢時沒有那一條")

        openLedgers()
        XCTAssertTrue(any("ledgerRow_我的帳本").waitForExistence(timeout: 30))
        shot("80-帳本清單-一本")
        addLedger("旅行", shotName: "81-新增帳本")
        XCTAssertTrue(any("ledgerRow_我的帳本").exists)
        shot("82-帳本清單-兩本")

        showLedger()
        XCTAssertTrue(app.buttons["ledgerChip"].waitForExistence(timeout: 30))
        XCTAssertTrue(wait("ledgerChip", contains: "旅行"))
        XCTAssertTrue(shows("還沒有紀錄"), "新的一本是空的")
        XCTAssertFalse(row("飲食", "NT$188").exists)
        shot("83-新帳本-空的")

        record(["5", "00"], category: "交通")
        XCTAssertTrue(row("交通", "NT$500").waitForExistence(timeout: 30))
        XCTAssertTrue(wait("monthTotal", contains: "NT$500"))
        XCTAssertFalse(row("飲食", "NT$188").exists, "別本的紀錄不出現")

        openSwitcher()
        let main = any("ledgerRow_我的帳本")
        XCTAssertTrue(main.waitForExistence(timeout: 10))
        settledShot("84-換帳本")
        main.tap()
        XCTAssertTrue(disappears(app.buttons["ledgerSwitchDone"]), "點一本就收起來")
        XCTAssertTrue(wait("ledgerChip", contains: "我的帳本"))
        XCTAssertTrue(row("飲食", "NT$188").waitForExistence(timeout: 30))
        XCTAssertTrue(wait("monthTotal", contains: "NT$188"))
        XCTAssertTrue(disappears(row("交通", "NT$500")), "換回來看不到旅行那本的")
    }

    // MARK: - 存錢

    /// 從帳本開始存錢；還沒有收入時說怎麼開始算；記一筆收入後明細頁那一條跟著變。
    func testSavingsGoalFollowsIncome() {
        launch()
        backToHome()
        XCTAssertTrue(any("savingsEntry").waitForExistence(timeout: 30), "還沒開始存，帳本上要有入口")
        app.open("存錢")
        let start = any("savingsStart")
        XCTAssertTrue(start.waitForExistence(timeout: 30))
        start.tap()

        let amount = app.textFields["savingsAmount"]
        XCTAssertTrue(amount.waitForExistence(timeout: 30))
        XCTAssertFalse(app.buttons["savingsSave"].isEnabled, "沒有金額不能開始")
        amount.tap()
        amount.typeText("30000")
        XCTAssertTrue(wait("savingsPreview", contains: "就到"))
        shot("85-開始存錢")
        app.buttons["savingsSave"].tap()
        XCTAssertTrue(wait("savingsHeadline", contains: "記一筆收入就會開始算"))
        shot("86-存錢頁-還沒有收入")

        showLedger()
        XCTAssertTrue(wait("savingsBar", contains: "記一筆收入就會開始算"))

        record(["5", "00", "0"], category: "薪水", income: true)
        XCTAssertTrue(wait("savingsBar", contains: "還差 NT$25,000"), "記了收入，那一條跟著變")
        shot("87-記帳頁-存錢那一條")

        any("savingsBar").tap()
        XCTAssertTrue(wait("savingsHeadline", contains: "還差 NT$25,000"))
        XCTAssertTrue(any("savingsPlan").exists)
        shot("88-存錢頁")
        app.buttons["savingsDone"].tap()
        XCTAssertTrue(disappears(app.buttons["savingsDone"], timeout: 30))
        XCTAssertTrue(any("savingsBar").waitForExistence(timeout: 30), "存錢頁關掉回到明細")
    }

    // MARK: - 深色、大字

    func testLedgerMenuInDark() {
        launch(demo: "steady", extra: ["-forceDark"])
        openLedgers()
        addLedger("工作室")
        shot("89-深色-帳本清單")
        showLedger()
        openSwitcher()
        XCTAssertTrue(any("ledgerRow_我的帳本").waitForExistence(timeout: 10))
        settledShot("90-深色-換帳本")
    }

    func testLedgersInLargeText() {
        launch(demo: "steady", extra: ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityL"])
        openLedgers()
        addLedger("旅行")
        shot("91-大字-帳本清單")
        showLedger()
        XCTAssertTrue(app.buttons["ledgerChip"].waitForExistence(timeout: 30))
        shot("92-大字-記帳頁換帳本")
    }
}
