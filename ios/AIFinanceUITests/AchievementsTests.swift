import XCTest

/// 成就的畫面測試：資料放記憶體，截圖編號從 160 起。
/// helper 照主測試檔抄（那邊是 private），改那邊不影響這裡。
/// 示範資料 steady、今天 11/25 會拿到 10 個（FinanceCore 的 AchievementsTests.testSteadyDemo 先算過）。
final class AchievementsTests: XCTestCase {
    private var app: XCUIApplication!

    override func setUp() {
        continueAfterFailure = false
        app = XCUIApplication()
        app.launchArguments = [
            "-memoryStore", "-slowToast", "-today", "2026-11-25",
            "-AppleLanguages", "(zh-Hant)", "-AppleLocale", "zh_TW",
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

    private func scrollTo(_ element: XCUIElement) {
        for _ in 0..<6 where !(element.exists && element.isHittable) { app.swipeUp(velocity: .slow) }
        XCTAssertTrue(element.exists, "捲到底還是找不到")
    }

    // 主畫面 B（2026-12-15）：沒有分頁列。主畫面就是明細，左上選單、右上分析、底部記一筆。

    /// 主畫面左上的選單按鈕。看得到、按得到就是停在主畫面。
    private var menuButton: XCUIElement { app.buttons["menuButton"] }

    /// 回到主畫面：推進去的頁按左上角的返回，一層一層退，最多五層。
    private func backToHome() {
        for _ in 0..<5 {
            if menuButton.exists, menuButton.isHittable { return }
            let named = app.navigationBars.buttons["BackButton"]
            let back = named.exists ? named : app.navigationBars.buttons.firstMatch
            guard back.exists else { break }
            back.tap()
            _ = menuButton.waitForExistence(timeout: 3)
        }
        XCTAssertTrue(menuButton.waitForExistence(timeout: 30), "要回到主畫面")
    }

    /// 打開左上選單，點一項（明細、分析、預算、成就、固定支出、常用分類、存錢、設定）。
    /// CI 的模擬器偶爾吃掉第一下，選單沒出來就再點，最多三次。
    private func openMenu(_ label: String) {
        backToHome()
        let item = app.buttons["menu_\(label)"]
        for _ in 0..<3 {
            menuButton.tap()
            if item.waitForExistence(timeout: 5) { break }
        }
        XCTAssertTrue(item.waitForExistence(timeout: 10), "選單裡要有「\(label)」")
        // 字很大時選單一頁放不下，下面幾項要捲上來才點得到。
        let menu = app.descendants(matching: .any)["sideMenu"].firstMatch
        for _ in 0..<4 where !item.isHittable && menu.exists { menu.swipeUp(velocity: .slow) }
        item.tapMenuRow()
        XCTAssertTrue(disappears(item), "點了選單要收起來")
    }

    /// 以前點分頁列的一頁，現在：明細就是回主畫面，其他從左上選單進去。
    private func showTab(_ label: String) {
        if label == "明細" { backToHome() } else { openMenu(label) }
    }

    /// 選單裡「成就」那一列（設定頁那列 2026-12-22 拿掉了）。選單還沒開就先打開；大字時可能在畫面外，先捲到按得到。
    private func achievementsRow() -> XCUIElement {
        let row = app.buttons["menu_成就"]
        if !row.exists {
            backToHome()
            for _ in 0..<3 {
                menuButton.tap()
                if row.waitForExistence(timeout: 5) { break }
            }
        }
        XCTAssertTrue(row.waitForExistence(timeout: 30))
        let menu = any("sideMenu")
        for _ in 0..<4 where !row.isHittable && menu.exists { menu.swipeUp(velocity: .slow) }
        return row
    }

    /// 從選單進成就頁。CI 的模擬器忙的時候第一下會被吃掉，還沒進去就再點一次。
    private func openAchievements() {
        let row = achievementsRow()
        row.tap()
        let summary = any("achievementsSummary")
        if !summary.waitForExistence(timeout: 10), row.exists { row.tap() }
        XCTAssertTrue(summary.waitForExistence(timeout: 30))
    }

    /// 點成就頁的一格，等詳情出來。
    private func openDetail(_ id: String) {
        let cell = app.buttons["achievement_\(id)"]
        scrollTo(cell)
        cell.tap()
        XCTAssertTrue(any("achievementStatus").waitForExistence(timeout: 30))
    }

    private func closeDetail() {
        app.buttons["achievementClose"].tap()
        XCTAssertTrue(disappears(any("achievementStatus")), "按關閉要收起詳情")
    }

    // MARK: - 成就頁、詳情

    /// 用了四個月的人第一次打開有成就的版本：以前做到的一次全給，不滑橫幅，選單那一列有小紅點。
    func testAchievementsPageAndDetail() {
        launch(demo: "steady", extra: ["-achievementBanner"])
        XCTAssertFalse(app.buttons["achievementBanner"].waitForExistence(timeout: 3), "第一次算不滑橫幅")

        let row = achievementsRow()
        XCTAssertTrue(wait("menu_成就", contains: "10／25"))
        XCTAssertTrue(wait("menu_成就", contains: "有新拿到的"))
        shot("160-選單-成就那一列")

        row.tap()
        let summary = any("achievementsSummary")
        if !summary.waitForExistence(timeout: 10), row.exists { row.tap() }
        XCTAssertTrue(summary.waitForExistence(timeout: 30))
        XCTAssertTrue(wait("achievementsSummary", contains: "拿到 10 個"))
        settledShot("161-成就頁")

        // 下面三個都在最上面「記帳」那一區，先點完再往下捲。
        // 拿到的：名稱、條件、哪天拿到。
        openDetail("R03")
        XCTAssertTrue(wait("achievementName", contains: "一大缸"))
        XCTAssertTrue(wait("achievementCondition", contains: "記了 100 筆"))
        XCTAssertTrue(wait("achievementStatus", contains: "2026/11/25 拿到"))
        settledShot("163-詳情-拿到的")
        closeDetail()

        // 累積到一半的：寫數到哪。
        openDetail("R04")
        XCTAssertTrue(wait("achievementName", contains: "一間館"))
        XCTAssertTrue(wait("achievementStatus", contains: "244／500 筆"))
        settledShot("164-詳情-進行中")
        closeDetail()

        // 秘密的：沒拿到時不說名稱和條件。
        openDetail("R08")
        XCTAssertTrue(wait("achievementName", contains: "？？？"))
        XCTAssertTrue(wait("achievementStatus", contains: "還沒拿到"))
        settledShot("165-詳情-秘密")
        closeDetail()

        app.swipeUp(velocity: .slow)
        settledShot("162-成就頁-下半")

        // 看過了，回主畫面再打開選單，小紅點收掉。
        app.navigationBars.buttons.firstMatch.tap()
        let again = achievementsRow()
        let cleared = NSPredicate(format: "NOT (label CONTAINS %@)", "有新拿到的")
        let expectation = XCTNSPredicateExpectation(predicate: cleared, object: again)
        XCTAssertEqual(XCTWaiter.wait(for: [expectation], timeout: 10), .completed, "看過之後小紅點要收掉")
    }

    // MARK: - 橫幅

    /// 新增第二本帳拿到「另起一本」：橫幅等新增帳本的視窗收了才滑下來，點了進成就頁。
    func testBannerShowsAfterSheetCloses() {
        launch(extra: ["-achievementBanner"])
        showTab("設定")
        let ledgers = app.buttons["ledgersRow"]
        XCTAssertTrue(ledgers.waitForExistence(timeout: 30))
        ledgers.tap()
        let add = app.buttons["ledgerAdd"]
        if !add.waitForExistence(timeout: 10), ledgers.exists { ledgers.tap() }
        XCTAssertTrue(add.waitForExistence(timeout: 30))
        add.tap()
        let field = app.textFields["ledgerName"]
        XCTAssertTrue(field.waitForExistence(timeout: 30))
        field.tap()
        field.typeText("旅行")
        app.buttons["ledgerSave"].tap()

        let banner = app.buttons["achievementBanner"]
        XCTAssertTrue(banner.waitForExistence(timeout: 30), "視窗收了之後橫幅要出來")
        XCTAssertTrue(wait("achievementBanner", contains: "另起一本"))
        XCTAssertFalse(app.textFields["ledgerName"].exists, "橫幅出來時新增帳本的視窗已經收了")
        settledShot("166-橫幅")

        banner.tap()
        XCTAssertTrue(any("achievementsSummary").waitForExistence(timeout: 30), "點橫幅進成就頁")
        XCTAssertTrue(wait("achievementsSummary", contains: "拿到 1 個"))
        settledShot("167-點橫幅進成就頁")
        app.buttons["achievementsDone"].tap()
        XCTAssertTrue(disappears(any("achievementsSummary")))
    }

    // MARK: - 深色、大字

    func testAchievementsInDark() {
        launch(demo: "steady", extra: ["-forceDark"])
        openAchievements()
        settledShot("168-成就頁-深色")
        openDetail("D04")
        settledShot("169-詳情-深色")
    }

    func testAchievementsInLargeText() {
        launch(demo: "steady", extra: ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityL"])
        _ = achievementsRow()
        shot("170-選單-成就那一列-大字")
        openAchievements()
        settledShot("171-成就頁-大字")
        openDetail("R04")
        settledShot("172-詳情-大字")
    }
}
