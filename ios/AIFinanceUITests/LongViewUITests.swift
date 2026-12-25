import XCTest

/// 長期趨勢和年度回顧，截圖從 380 起。
/// 示範資料是 DemoData.wholeYear（配今天 2027-01-05），數字跟 design/analysis-plus/index.html 一樣，截圖可以直接對。
/// 買了完整版（-fullVersion）從分析頁最下面的入口進去；沒買會先到付費頁（假商店，不連 Apple）。
final class LongViewUITests: XCTestCase {
    private var app: XCUIApplication!

    override func setUp() {
        continueAfterFailure = false
        app = XCUIApplication()
        app.launchArguments = [
            "-memoryStore", "-slowToast", "-noAutoEntry",
            "-AppleLanguages", "(zh-Hant)", "-AppleLocale", "zh_TW",
        ]
    }

    // MARK: - 小工具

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

    private func text(_ fragment: String) -> XCUIElement {
        app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS %@", fragment)).firstMatch
    }

    private func scrollTo(_ element: XCUIElement) {
        for _ in 0..<12 where !(element.exists && element.isHittable) { app.swipeUp(velocity: .slow) }
        XCTAssertTrue(element.exists && element.isHittable, "捲到底還是按不到")
    }

    private func launchWholeYear(_ extra: [String] = [], owned: Bool = true) {
        app.launchArguments += ["-demo", "wholeYear", "-today", "2027-01-05"] + extra
        if owned { app.launchArguments.append("-fullVersion") }
        app.launch()
    }

    /// 主畫面 → 分析。CI 偶爾吃掉第一下，還沒進去就再點。
    private func openAnalysis() {
        let button = app.buttons["analysisButton"]
        XCTAssertTrue(button.waitForExistence(timeout: 60))
        button.tap()
        if !any("analysisMode").waitForExistence(timeout: 10), button.exists, button.isHittable { button.tap() }
        XCTAssertTrue(any("analysisMode").waitForExistence(timeout: 30))
    }

    /// 分析頁最下面的入口。
    private func open(_ entry: String, showing id: String) {
        openAnalysis()
        let row = app.buttons[entry]
        scrollTo(row)
        row.tap()
        if !any(id).waitForExistence(timeout: 10), row.exists, row.isHittable { row.tap() }
        XCTAssertTrue(any(id).waitForExistence(timeout: 30))
    }

    private var largeText: [String] {
        ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityL"]
    }

    // MARK: - 入口

    /// 沒買先到付費頁；按「先不用」留在分析頁，買好就直接進剛才點的那一頁。
    func testNotOwnedSeesOfferThenContinues() {
        launchWholeYear(owned: false)
        open("trendEntry", showing: "fullBuy")
        XCTAssertFalse(text("開共用帳本要完整版。").exists, "不是從邀請來的，不講共用帳本那句")
        shot("391-入口-付費頁")
        app.buttons["fullClose"].tap()

        let entry = app.buttons["yearReviewEntry"]
        for _ in 0..<20 where !(entry.exists && entry.isHittable) { Thread.sleep(forTimeInterval: 0.5) }
        XCTAssertFalse(any("trendHeadline").exists, "沒買就不進去")
        XCTAssertTrue(entry.label.contains("2026 年的錢花在哪"))
        shot("392-入口-沒買")
        entry.tap()
        let buy = app.buttons["fullBuy"]
        XCTAssertTrue(buy.waitForExistence(timeout: 30))
        // 價格讀到之前按下去只是重讀，等按鈕寫出價格再按。
        for _ in 0..<40 where !buy.label.hasPrefix("購買") { Thread.sleep(forTimeInterval: 0.5) }
        buy.tap()
        XCTAssertTrue(any("yearHeadline").waitForExistence(timeout: 30), "買好要直接進年度回顧")
    }

    /// 過完的月份不到三個，沒有入口。
    func testNoEntryBeforeThreeMonths() {
        app.launchArguments += ["-demo", "fresh", "-today", "2026-11-25", "-fullVersion"]
        app.launch()
        openAnalysis()
        for _ in 0..<4 { app.swipeUp() }
        XCTAssertFalse(app.buttons["trendEntry"].exists)
        XCTAssertFalse(app.buttons["yearReviewEntry"].exists)
    }

    /// 滿三個月、不到六個月：趨勢先說還差幾個月。
    func testTrendSaysHowManyMonthsAreMissing() {
        app.launchArguments += ["-demo", "steady", "-today", "2026-11-25", "-fullVersion"]
        app.launch()
        open("trendEntry", showing: "trendNeeds")
        XCTAssertEqual(any("trendNeeds").label, "再記滿 3 個月就能比。")
        shot("393-長期趨勢-還不夠")
    }

    // MARK: - 長期趨勢

    func testTrend() {
        launchWholeYear()
        open("trendEntry", showing: "trendHeadline")
        XCTAssertEqual(any("trendHeadline").label, "最近三個月比前三個月多 NT$6,235。")
        XCTAssertTrue(text("差最多的是人情，多 NT$5,400。").exists)
        XCTAssertTrue(any("trendAll").label.contains("多 NT$6,235"))
        shot("380-長期趨勢")

        XCTAssertFalse(any("trendLine_居住").exists, "先列四類")
        let more = app.buttons["trendShowAll"]
        scrollTo(more)
        XCTAssertEqual(more.label, "看全部 11 類")
        more.tap()
        XCTAssertTrue(any("trendLine_居住").waitForExistence(timeout: 10))
        XCTAssertFalse(more.exists)
        shot("381-長期趨勢-全部")
    }

    func testTrendDark() {
        launchWholeYear(["-forceDark"])
        open("trendEntry", showing: "trendHeadline")
        shot("382-長期趨勢-深色")
    }

    func testTrendLargeText() {
        launchWholeYear(largeText)
        open("trendEntry", showing: "trendHeadline")
        shot("383-長期趨勢-大字")
        app.swipeUp(velocity: .slow)
        shot("384-長期趨勢-大字-往下")
    }

    // MARK: - 年度回顧

    func testYearReview() {
        launchWholeYear()
        open("yearReviewEntry", showing: "yearHeadline")
        XCTAssertEqual(any("yearTitle").label, "2026 年")
        XCTAssertEqual(any("yearHeadline").label, "2026 年花了 NT$352,593。")
        XCTAssertTrue(text("最多的是居住，再來是飲食。").exists)
        XCTAssertFalse(app.buttons["previousYear"].isEnabled, "2025 年記不到三個月")
        XCTAssertFalse(app.buttons["nextYear"].isEnabled)
        shot("385-年度回顧")

        let more = app.buttons["yearShowAll"]
        scrollTo(more)
        XCTAssertEqual(more.label, "看其餘 7 類，共 NT$53,805")
        more.tap()
        XCTAssertTrue(any("yearLine_醫療").waitForExistence(timeout: 10))

        let budget = app.buttons["yearBudget"]
        scrollTo(budget)
        XCTAssertTrue(any("yearRange").label.contains("花最少的是 1 月，NT$23,014"))
        shot("386-年度回顧-往下")
        budget.tap()
        XCTAssertTrue(any("budgetHint").waitForExistence(timeout: 30), "接到每月預算")
        shot("387-年度回顧-改預算")
    }

    func testYearReviewDark() {
        launchWholeYear(["-forceDark"])
        open("yearReviewEntry", showing: "yearHeadline")
        shot("388-年度回顧-深色")
    }

    func testYearReviewLargeText() {
        launchWholeYear(largeText)
        open("yearReviewEntry", showing: "yearHeadline")
        shot("389-年度回顧-大字")
        app.swipeUp(velocity: .slow)
        shot("390-年度回顧-大字-往下")
    }
}
