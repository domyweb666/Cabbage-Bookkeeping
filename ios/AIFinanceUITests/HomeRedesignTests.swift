import XCTest

/// 多米 2026-12-10 的白菜記帳改版：主畫面、側邊選單、記帳時的預算提醒、查某天新增、分類預算、成就。
/// 截圖編號 120 起。
final class HomeRedesignTests: XCTestCase {
    private var app: XCUIApplication!

    override func setUp() {
        continueAfterFailure = false
        app = XCUIApplication()
        // 跟主測試檔一樣固定今天是 11 月 25 日，數字每次都一樣。
        app.launchArguments = [
            "-memoryStore", "-slowToast", "-today", "2026-11-25",
            "-AppleLanguages", "(zh-Hant)", "-AppleLocale", "zh_TW",
            "-noAutoEntry",
        ]
    }

    // MARK: - 小工具

    private func launch(demo: String, extra: [String] = []) {
        app.launchArguments += ["-demo", demo]
        app.launchArguments += extra
        app.launch()
    }

    private func shot(_ name: String) {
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

    private func press(_ keys: String...) {
        for key in keys { app.buttons["key_\(key)"].tap() }
    }

    private func scrollTo(_ element: XCUIElement) {
        for _ in 0..<6 where !(element.exists && element.isHittable) { app.swipeUp(velocity: .slow) }
        XCTAssertTrue(element.exists, "捲到底還是找不到")
    }

    // MARK: - 主畫面

    /// 主畫面：上面這個月花多少、還能花，一句提醒；最下面一顆大的記一筆。
    func testHomeShowsReminderAndEntryButton() {
        launch(demo: "steady")
        XCTAssertTrue(wait("monthTotal", contains: "還能花"))
        XCTAssertTrue(any("homeReminder").waitForExistence(timeout: 10), "訂了預算就有一句提醒")
        XCTAssertTrue(app.buttons["homeEntry"].exists)
        shot("120-主畫面")
    }

    // MARK: - 記一筆

    /// 記一筆打金額的時候，金額下面直接講記完還能花多少（多米 2026-12-10）。
    func testEntryShowsBudgetAfterSaving() {
        launch(demo: "steady")
        app.openEntryFromHome()
        XCTAssertFalse(app.buttons["entryOneOff"].exists, "一次性拿掉了")
        press("1", "0", "0")
        app.buttons["category_飲食"].tap()
        XCTAssertTrue(wait("entryBudgetHint", contains: "記完"), "金額下面要講記完還能花或超出多少")
        let note = any("entryNote")
        XCTAssertTrue(note.exists)
        XCTAssertLessThan(note.frame.maxY, app.buttons["category_飲食"].frame.minY, "買了什麼在分類格上面、金額下面")
        let date = any("entryDate")
        let continuous = any("entryContinuous")
        if date.exists, continuous.exists {
            XCTAssertEqual(date.frame.midY, continuous.frame.midY, accuracy: 30, "連續記帳跟日期同一排")
        }
        shot("121-記一筆-記完還能花")
        app.buttons["entryCancel"].tap()
    }

    // MARK: - 查某一天

    /// 查某一天的時候，下面一顆「記在這一天」，記一筆的日期就是那天。
    func testDayLookupAddsOnThatDay() {
        launch(demo: "steady")
        let title = app.buttons["monthTitle"]
        XCTAssertTrue(title.waitForExistence(timeout: 30))
        title.tap()
        let add = app.buttons["dayLookupAdd"]
        XCTAssertTrue(add.waitForExistence(timeout: 30), "查某一天下面要有記在這一天")
        shot("122-查某一天-記在這一天")
        add.tap()
        XCTAssertTrue(app.buttons["entrySave"].waitForExistence(timeout: 30))
        app.buttons["entryCancel"].tap()
    }

    // MARK: - 分類預算

    /// 預算頁加一個分類預算，主畫面也看得到那一類還剩多少。
    func testCategoryBudgetFromBudgetPage() {
        launch(demo: "steady")
        app.goTo("budget")
        XCTAssertTrue(wait("pageTitle", contains: "預算"))
        let add = app.buttons["addCategoryBudget"]
        scrollTo(add)
        add.tap()
        let food = app.buttons["pickBudget_飲食"]
        XCTAssertTrue(food.waitForExistence(timeout: 30))
        food.tap()
        let field = app.textFields["budgetAmount"]
        XCTAssertTrue(field.waitForExistence(timeout: 30))
        field.tap()
        field.typeText("8000")
        app.buttons["budgetSave"].tap()
        let line = any("categoryBudget_飲食")
        XCTAssertTrue(line.waitForExistence(timeout: 30), "存好之後預算頁多一列飲食")
        shot("123-預算頁-分類預算")

        app.goTo("home")
        XCTAssertTrue(any("categoryBudget_飲食").waitForExistence(timeout: 30), "主畫面也有那一類")
        shot("124-主畫面-分類預算")
    }

    // MARK: - 成就

    /// 第一次記帳：記下之後視窗收起來，才從上面跳出「第一筆」的小卡；畫面不能卡住。
    func testFirstRecordShowsAchievementAfterTheSheetCloses() {
        app.launchArguments += ["-achievements"]
        app.launch()
        app.openEntryFromHome()
        app.buttons["key_5"].tap()
        app.buttons["key_0"].tap()
        app.buttons["category_飲食"].tap()
        app.buttons["entrySave"].tap()
        let gone = XCTNSPredicateExpectation(
            predicate: NSPredicate(format: "exists == false"), object: app.buttons["entrySave"]
        )
        XCTAssertEqual(XCTWaiter.wait(for: [gone], timeout: 15), .completed, "記下之後視窗要收起來")
        XCTAssertTrue(any("achievementBanner").waitForExistence(timeout: 10), "視窗收好之後跳出成就小卡")
        XCTAssertTrue(wait("achievementBanner", contains: "第一筆"))
        shot("126-成就小卡")
        XCTAssertTrue(app.buttons["homeEntry"].waitForExistence(timeout: 10), "跳小卡時主畫面照常可以用")
    }

    func testAchievementsPage() {
        launch(demo: "steady")
        app.goTo("achievements")
        XCTAssertTrue(wait("pageTitle", contains: "成就"))
        XCTAssertTrue(any("achievementSummary").waitForExistence(timeout: 30))
        XCTAssertTrue(any("achievement_first").exists, "第一筆一定有")
        shot("125-成就")
    }
}
