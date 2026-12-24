import XCTest

/// 分析頁四種看法：一句話、還能花、月曆、圓餅。各截一張，月曆和圓餅再截大字。
/// 截圖編號 70 起（features-1126 分給分析頁的號碼）。
final class AnalysisModesTests: XCTestCase {
    private var app: XCUIApplication!

    override func setUp() {
        continueAfterFailure = false
        app = XCUIApplication()
        // 跟主測試檔一樣固定今天是 11 月 25 日，數字每次都一樣。
        app.launchArguments = [
            "-memoryStore", "-slowToast", "-today", "2026-11-25",
            "-AppleLanguages", "(zh-Hant)", "-AppleLocale", "zh_TW",
            // 開 app 不自動彈記一筆，直接切到分析。
            "-noAutoEntry",
        ]
    }

    // MARK: - 小工具（照抄主測試檔）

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

    private func disappears(_ element: XCUIElement, timeout: TimeInterval = 30) -> Bool {
        let expectation = XCTNSPredicateExpectation(predicate: NSPredicate(format: "exists == false"), object: element)
        return XCTWaiter.wait(for: [expectation], timeout: timeout) == .completed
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

    /// 主畫面右上的「分析」直接推進分析頁。CI 偶爾吃掉第一下，還沒進去就再點。
    private func openAnalysis() {
        backToHome()
        let button = app.buttons["analysisButton"]
        XCTAssertTrue(button.waitForExistence(timeout: 30))
        button.tap()
        if !any("analysisMode").waitForExistence(timeout: 10), button.exists, button.isHittable { button.tap() }
        XCTAssertTrue(any("analysisTotal").waitForExistence(timeout: 30))
    }

    /// 標題下面那一排。
    private func choose(_ title: String) {
        // 找不到那一排的名字時，退回用字找按鈕。
        let control = app.segmentedControls["analysisMode"]
        let button = control.waitForExistence(timeout: 30) ? control.buttons[title] : app.buttons[title].firstMatch
        XCTAssertTrue(button.waitForExistence(timeout: 30))
        button.tap()
    }

    /// 往下捲到看得到、按得到為止。
    private func scrollTo(_ element: XCUIElement) {
        for _ in 0..<6 where !(element.exists && element.isHittable) { app.swipeUp(velocity: .slow) }
        XCTAssertTrue(element.exists, "捲到底還是找不到")
    }

    private var largeText: [String] {
        ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityL"]
    }

    // MARK: - 四種看法

    func testFourModes() {
        launch(demo: "steady")
        openAnalysis()

        // 預設是一句話：最上面一句結論，下面是平常範圍。
        XCTAssertTrue(wait("comparisonText", contains: "平常到 25 號是"))
        shot("70-看法-一句話")

        choose("還能花")
        XCTAssertTrue(any("budgetHero").waitForExistence(timeout: 30))
        XCTAssertTrue(any("budgetDays").waitForExistence(timeout: 10))
        XCTAssertTrue(any("dailyAnswer").waitForExistence(timeout: 10))
        shot("71-看法-還能花")

        choose("月曆")
        XCTAssertTrue(wait("calendarAnswer", contains: "最多的一天是"))
        shot("72-看法-月曆")

        // 點一天看那天的紀錄。
        let day = app.buttons["calendarDay_20"]
        scrollTo(day)
        day.tap()
        XCTAssertTrue(app.buttons["daySheetDone"].waitForExistence(timeout: 30))
        shot("76-看法-月曆-點一天")
        app.buttons["daySheetDone"].tap()

        choose("圓餅")
        XCTAssertTrue(wait("pieAnswer", contains: "NT$"))
        shot("73-看法-圓餅")

        // 點一列進那一類的明細。
        let food = app.buttons["slice_飲食"]
        scrollTo(food)
        food.tap()
        XCTAssertTrue(any("categoryDetailHeader").waitForExistence(timeout: 30))
        app.navigationBars.buttons.firstMatch.tap()

        // 切月份之後看法不變。
        app.buttons["previousMonth"].tap()
        XCTAssertTrue(any("pieAnswer").waitForExistence(timeout: 30))
    }

    // MARK: - 大字

    func testCalendarLargeText() {
        launch(demo: "steady", extra: largeText)
        openAnalysis()
        choose("月曆")
        XCTAssertTrue(any("calendarAnswer").waitForExistence(timeout: 30))
        shot("74-看法-月曆-大字")
    }

    func testPieLargeText() {
        launch(demo: "steady", extra: largeText)
        openAnalysis()
        choose("圓餅")
        XCTAssertTrue(any("pieAnswer").waitForExistence(timeout: 30))
        shot("75-看法-圓餅-大字")
    }
}
