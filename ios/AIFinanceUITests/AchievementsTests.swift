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

    private func disappears(_ element: XCUIElement, timeout: TimeInterval = 10) -> Bool {
        let expectation = XCTNSPredicateExpectation(predicate: NSPredicate(format: "exists == false"), object: element)
        return XCTWaiter.wait(for: [expectation], timeout: timeout) == .completed
    }

    private func scrollTo(_ element: XCUIElement) {
        for _ in 0..<6 where !(element.exists && element.isHittable) { app.swipeUp(velocity: .slow) }
        XCTAssertTrue(element.exists, "捲到底還是找不到")
    }

    /// 點系統原生分頁列的一頁，沒選中就再點，最多三次。
    private func showTab(_ label: String) {
        let tab = app.tabBars.buttons[label]
        XCTAssertTrue(tab.waitForExistence(timeout: 30))
        for _ in 0..<3 {
            tab.tap()
            if tab.isSelected { break }
            Thread.sleep(forTimeInterval: 1)
        }
    }

    /// 設定頁「成就」那一列。大字時可能在分頁列後面，先捲到按得到。
    private func achievementsRow() -> XCUIElement {
        showTab("設定")
        let row = app.buttons["achievementsRow"]
        XCTAssertTrue(row.waitForExistence(timeout: 30))
        scrollTo(row)
        return row
    }

    /// 從設定頁進成就頁。CI 的模擬器忙的時候第一下會被吃掉，還沒進去就再點一次。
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

    /// 用了四個月的人第一次打開有成就的版本：以前做到的一次全給，不滑橫幅，設定頁那一列有小紅點。
    func testAchievementsPageAndDetail() {
        launch(demo: "steady", extra: ["-achievementBanner"])
        XCTAssertFalse(app.buttons["achievementBanner"].waitForExistence(timeout: 3), "第一次算不滑橫幅")

        let row = achievementsRow()
        XCTAssertTrue(wait("achievementsRow", contains: "10／25"))
        XCTAssertTrue(wait("achievementsRow", contains: "有新拿到的"))
        shot("160-設定-成就那一列")

        row.tap()
        let summary = any("achievementsSummary")
        if !summary.waitForExistence(timeout: 10), row.exists { row.tap() }
        XCTAssertTrue(summary.waitForExistence(timeout: 30))
        XCTAssertTrue(wait("achievementsSummary", contains: "拿到 10 個"))
        settledShot("161-成就頁")

        // 下面三個都在最上面「記帳」那一區，先點完再往下捲。
        // 拿到的：名稱、條件、哪天拿到。
        openDetail("R03")
        XCTAssertTrue(wait("achievementName", contains: "一籃菜"))
        XCTAssertTrue(wait("achievementCondition", contains: "記了 100 筆"))
        XCTAssertTrue(wait("achievementStatus", contains: "2026/11/25 拿到"))
        settledShot("163-詳情-拿到的")
        closeDetail()

        // 累積到一半的：寫數到哪。
        openDetail("R04")
        XCTAssertTrue(wait("achievementName", contains: "一攤菜"))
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

        // 看過了，回設定頁小紅點收掉。
        app.navigationBars.buttons.firstMatch.tap()
        XCTAssertTrue(app.buttons["achievementsRow"].waitForExistence(timeout: 30))
        let cleared = NSPredicate(format: "NOT (label CONTAINS %@)", "有新拿到的")
        let expectation = XCTNSPredicateExpectation(predicate: cleared, object: app.buttons["achievementsRow"])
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
        shot("170-設定-成就那一列-大字")
        openAchievements()
        settledShot("171-成就頁-大字")
        openDetail("R04")
        settledShot("172-詳情-大字")
    }
}
