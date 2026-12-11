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

    /// 側邊選單的「分析」。
    private func openAnalysis() {
        app.goTo("analysis")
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

    // MARK: - 三種圖

    /// 分析頁（多米 2026-12-10 收簡單）：最上面一句話，下面一張圖，圖可以切長條、圓餅、月曆。
    func testFourModes() {
        launch(demo: "steady")
        openAnalysis()

        // 最上面一張卡：花了多少、跟平常比。
        XCTAssertTrue(wait("comparisonText", contains: "平常到 25 號是"))
        XCTAssertTrue(wait("pageTitle", contains: "分析"), "頂列只寫小小的頁名")
        shot("70-分析-一句話")

        // 預設是長條（多米 2026-12-10 加回來）：一類一條，點一條進那一類。
        XCTAssertTrue(wait("barAnswer", contains: "NT$"))
        XCTAssertTrue(app.buttons["bar_飲食"].waitForExistence(timeout: 10))
        shot("77-看法-長條")
        let modes = app.segmentedControls["analysisMode"]
        XCTAssertTrue(modes.waitForExistence(timeout: 10))
        XCTAssertEqual(modes.buttons.count, 3, "看法只剩長條、月曆、圓餅")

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
