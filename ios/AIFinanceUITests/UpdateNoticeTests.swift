import XCTest

/// 更新提示（Packages/UpdateNotice）：有新版本的小視窗、更新後的新功能頁、設定頁的「產品更新」開關和測試區。
/// 畫面測試一律不連 App Store，提示用設定頁最下面的測試開關叫出來。截圖編號 190 起。
/// 判斷邏輯（每天查一次、同一版只提示一次、版本比較）在套件自己的單元測試。
/// helper 照 AIFinanceUITests 抄（那邊是 private），改那邊不影響這裡。
final class UpdateNoticeTests: XCTestCase {
    private var app: XCUIApplication!

    override func setUp() {
        continueAfterFailure = false
        app = XCUIApplication()
        // -updateNotice：把更新提示掛上去（畫面測試預設不掛，別的測試才不會被彈出來的視窗蓋到）。
        app.launchArguments = [
            "-memoryStore", "-slowToast", "-today", "2026-11-25",
            "-AppleLanguages", "(zh-Hant)", "-AppleLocale", "zh_TW",
            "-noAutoEntry", "-updateNotice",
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

    /// 等視窗升完再拍。
    private func settledShot(_ name: String) {
        Thread.sleep(forTimeInterval: 1)
        shot(name)
    }

    private func any(_ id: String) -> XCUIElement {
        app.descendants(matching: .any)[id].firstMatch
    }

    private func disappears(_ element: XCUIElement, timeout: TimeInterval = 30) -> Bool {
        let expectation = XCTNSPredicateExpectation(predicate: NSPredicate(format: "exists == false"), object: element)
        return XCTWaiter.wait(for: [expectation], timeout: timeout) == .completed
    }

    private var largeText: [String] {
        ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityL"]
    }

    /// 主畫面左上的選單按鈕。看得到、按得到就是停在主畫面。
    private var menuButton: XCUIElement { app.buttons["menuButton"] }

    /// 從左上選單進設定頁。CI 的模擬器偶爾吃掉第一下，選單沒出來就再點，最多三次。
    private func openSettings() {
        XCTAssertTrue(menuButton.waitForExistence(timeout: 30), "要停在主畫面")
        let item = app.buttons["menu_設定"]
        for _ in 0..<3 {
            menuButton.tap()
            if item.waitForExistence(timeout: 5) { break }
        }
        XCTAssertTrue(item.waitForExistence(timeout: 10), "選單裡要有「設定」")
        // 字很大時選單一頁放不下，下面幾項要捲上來才點得到。
        let menu = app.descendants(matching: .any)["sideMenu"].firstMatch
        for _ in 0..<4 where !item.isHittable && menu.exists { menu.swipeUp(velocity: .slow) }
        item.tapMenuRow()
        XCTAssertTrue(app.navigationBars["設定"].waitForExistence(timeout: 30), "從選單進得了設定")
    }

    /// 設定頁最下面測試區的一顆。在畫面外就往上捲到按得到。
    private func testTool(_ id: String) -> XCUIElement {
        let button = app.buttons[id]
        for _ in 0..<8 where !(button.exists && button.isHittable) { app.swipeUp() }
        XCTAssertTrue(button.exists && button.isHittable, "設定頁最下面要有 \(id)")
        return button
    }

    // MARK: - 更新後第一次打開

    /// 更新完第一次打開：開 app 照舊先是記一筆，新功能頁等記一筆收了才出現，看過就收掉。
    func testWhatsNewWaitsUntilEntryCloses() {
        app.launchArguments.removeAll { $0 == "-noAutoEntry" }
        launch(demo: "steady", extra: ["-lastOpenedVersion", "0.0.1"])
        XCTAssertTrue(app.buttons["entrySave"].waitForExistence(timeout: 30), "開 app 先是記一筆")
        // 記一筆開著，新功能頁不出來打斷。
        Thread.sleep(forTimeInterval: 4)
        XCTAssertFalse(any("whatsNewTitle").exists, "記一筆開著時不出現新功能頁")
        XCTAssertTrue(app.buttons["entrySave"].exists, "記一筆還開著")

        app.buttons["entryCancel"].tap()
        XCTAssertTrue(any("whatsNewTitle").waitForExistence(timeout: 30), "記一筆收了才出現新功能頁")
        XCTAssertTrue(any("whatsNewVersion").label.contains("記帳水族館"), "寫是哪個 app 的哪一版")
        XCTAssertTrue(any("whatsNewLine").exists, "至少有一條新功能")
        settledShot("190-新功能頁")

        app.buttons["whatsNewDone"].tap()
        XCTAssertTrue(disappears(any("whatsNewTitle")), "按知道了要收掉")
        XCTAssertTrue(menuButton.waitForExistence(timeout: 10), "收掉後回到主畫面")
        // 看過了，不會再跳一次。
        Thread.sleep(forTimeInterval: 3)
        XCTAssertFalse(any("whatsNewTitle").exists, "同一次打開不會再出現")
    }

    // MARK: - 設定頁的開關與測試區

    /// 「產品更新」開關預設開著；測試區叫得出「有新版本」和「新功能」，兩種關法都收得掉。
    func testSwitchAndSimulatedNotices() {
        launch(demo: "steady")
        // 剛打開、沒有上次版本的紀錄也沒被模擬：什麼都不跳。
        Thread.sleep(forTimeInterval: 3)
        XCTAssertFalse(any("whatsNewTitle").exists)
        XCTAssertFalse(any("updatePromptTitle").exists)

        openSettings()
        let toggle = app.switches["新版本提醒"].firstMatch
        XCTAssertTrue(toggle.waitForExistence(timeout: 30), "一般那一區要有「產品更新」")
        XCTAssertEqual(toggle.value as? String, "1", "預設開著")
        shot("191-設定-產品更新")

        testTool("updateSimulatePrompt").tap()
        XCTAssertTrue(any("updatePromptTitle").waitForExistence(timeout: 30), "要跳出有新版本")
        XCTAssertTrue(any("updatePromptMessage").label.contains("可以更新了"))
        XCTAssertTrue(app.buttons["updatePromptStore"].exists, "有前往 App Store")
        settledShot("192-有新版本")
        app.buttons["updatePromptLater"].tap()
        XCTAssertTrue(disappears(any("updatePromptTitle")), "按之後再說要收掉")

        testTool("updateSimulatePrompt").tap()
        XCTAssertTrue(any("updatePromptTitle").waitForExistence(timeout: 30))
        app.buttons["updatePromptClose"].tap()
        XCTAssertTrue(disappears(any("updatePromptTitle")), "按右上角的叉要收掉")

        testTool("updateSimulateWhatsNew").tap()
        XCTAssertTrue(any("whatsNewTitle").waitForExistence(timeout: 30), "要跳出新功能頁")
        settledShot("193-新功能頁-從測試區")
        app.buttons["whatsNewDone"].tap()
        XCTAssertTrue(disappears(any("whatsNewTitle")))

        testTool("updateClearRecords").tap()
        XCTAssertTrue(any("toastText").waitForExistence(timeout: 10), "清掉後有一句提示")
        shot("194-設定-更新提示測試區")
    }

    /// 深色、大字：兩個視窗的字都放得下、按鈕都按得到。
    func testNoticesInDarkLargeText() {
        launch(demo: "steady", extra: ["-forceDark"] + largeText)
        openSettings()

        testTool("updateSimulatePrompt").tap()
        XCTAssertTrue(any("updatePromptTitle").waitForExistence(timeout: 30))
        XCTAssertTrue(app.buttons["updatePromptStore"].isHittable, "大字時前往 App Store 按得到")
        settledShot("195-有新版本-深色大字")
        app.buttons["updatePromptClose"].tap()
        XCTAssertTrue(disappears(any("updatePromptTitle")))

        testTool("updateSimulateWhatsNew").tap()
        XCTAssertTrue(any("whatsNewTitle").waitForExistence(timeout: 30))
        XCTAssertTrue(app.buttons["whatsNewDone"].isHittable, "大字時知道了按得到")
        settledShot("196-新功能頁-深色大字")
        app.buttons["whatsNewDone"].tap()
        XCTAssertTrue(disappears(any("whatsNewTitle")))
    }
}
