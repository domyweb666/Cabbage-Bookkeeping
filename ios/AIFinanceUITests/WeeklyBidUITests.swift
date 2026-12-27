import XCTest

/// 每週喊價的畫面測試（截圖從 310 起）。用 -bidDemo 的七種樣子，日子由假資料決定，所以不帶 -today。
final class WeeklyBidUITests: XCTestCase {
    private var app: XCUIApplication!

    override func setUp() {
        continueAfterFailure = false
        app = XCUIApplication()
        app.launchArguments = [
            "-oldAquarium",
            "-memoryStore", "-slowToast", "-noAutoEntry",
            "-AppleLanguages", "(zh-Hant)", "-AppleLocale", "zh_TW",
        ]
    }

    // MARK: - 小工具

    private func launch(_ demo: String, extra: [String] = []) {
        app.launchArguments += ["-bidDemo", demo] + extra
        app.launch()
        XCTAssertTrue(app.ledgerTab.waitForExistence(timeout: 60))
    }

    /// 等視窗升完、數字滾完再拍。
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

    /// 每半秒看一次，到了就回 true。XCTNSPredicateExpectation 在 CI 上偶爾畫面已經對了還等到逾時（2026-12-27 兩輪各紅一條）。
    private func poll(_ timeout: TimeInterval, _ isDone: () -> Bool) -> Bool {
        let end = Date().addingTimeInterval(timeout)
        while Date() < end {
            if isDone() { return true }
            Thread.sleep(forTimeInterval: 0.5)
        }
        return isDone()
    }

    private func wait(_ id: String, contains fragment: String, timeout: TimeInterval = 30) -> Bool {
        poll(timeout) {
            let element = self.any(id)
            return element.exists && element.label.contains(fragment)
        }
    }

    private func disappears(_ element: XCUIElement, timeout: TimeInterval = 30) -> Bool {
        poll(timeout) { !element.exists }
    }

    private var largeText: [String] {
        ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityL"]
    }

    /// 點一下，等 landmark 出來。CI 的模擬器偶爾吃掉第一下，沒出來再點，最多三次。
    private func tap(_ id: String, opens landmark: String) {
        let button = any(id)
        XCTAssertTrue(button.waitForExistence(timeout: 30), "找不到 \(id)")
        for _ in 0..<3 {
            if button.exists, button.isHittable { button.tap() }
            if any(landmark).waitForExistence(timeout: 8) { return }
        }
        XCTFail("點了 \(id)，\(landmark) 沒有出來")
    }

    private func openAquarium() {
        app.open("水族館")
        XCTAssertTrue(any("aquariumEntry").waitForExistence(timeout: 30))
    }

    private func enter(_ keys: String) {
        for key in keys { app.buttons["key_\(key)"].tap() }
    }

    // MARK: - 喊價

    func testPlaceBid() {
        launch("canBid")
        XCTAssertTrue(wait("bidHomeRow", contains: "這週要守吃喝嗎"))
        XCTAssertTrue(any("bidHomeRow").label.contains("2,300"))
        shot("310-喊價-主畫面")

        tap("bidHomeRow", opens: "bidPlace")
        XCTAssertTrue(wait("bidUsual", contains: "上週花了 1,980"))
        XCTAssertTrue(any("bidLevel_medium").isSelected, "先選好中的")
        XCTAssertTrue(wait("bidPlace", contains: "喊 1,890"))
        shot("311-喊價視窗")

        any("bidLevel_large").tap()
        XCTAssertTrue(wait("bidPlace", contains: "喊 1,610"))
        any("bidPlace").tap()
        XCTAssertTrue(disappears(any("bidPlace")), "喊完視窗要收起來")
        XCTAssertTrue(wait("bidHomeRow", contains: "這週還能花 1,490"), "今天花了 120")
        shot("312-喊價-喊完的主畫面")
    }

    func testCancelKeepsAsking() {
        launch("canBid")
        tap("bidHomeRow", opens: "bidCancel")
        any("bidCancel").tap()
        XCTAssertTrue(disappears(any("bidPlace")))
        XCTAssertTrue(wait("bidHomeRow", contains: "這週要守吃喝嗎"))
    }

    // MARK: - 進行中

    /// 選到喊的那一組才有那一行，打了金額先算好；記下之後主畫面跟著變。
    func testEntryShowsWhatIsLeft() {
        launch("running")
        XCTAssertTrue(wait("bidHomeRow", contains: "吃喝這週還能花 640"))
        shot("313-喊價-平日主畫面")

        tap("entryButton", opens: "category_飲食")
        app.buttons["category_交通"].tap()
        XCTAssertFalse(any("entryBidLine").exists, "交通不是喊的那一組")
        app.buttons["category_飲食"].tap()
        XCTAssertTrue(wait("entryBidLine", contains: "這週還能花 640"))
        enter("190")
        XCTAssertTrue(wait("entryBidLine", contains: "記下後這週還能花 450"))
        shot("314-記一筆-喊價那一行")
        app.buttons["entrySave"].tap()
        XCTAssertTrue(wait("bidHomeRow", contains: "吃喝這週還能花 450"))
    }

    func testRunningTank() {
        launch("running")
        tap("bidHomeRow", opens: "bidTank")
        XCTAssertTrue(wait("bidTank", contains: "這週的缸，吃喝"))
        XCTAssertTrue(any("bidTank").label.contains("還能花 640"))
        XCTAssertFalse(any("bidTankAction").exists, "平日沒有事要做")
        shot("315-水族館-這週的缸")
    }

    // MARK: - 改喊

    func testChangeBid() {
        launch("canChange")
        XCTAssertTrue(wait("bidHomeRow", contains: "要改喊嗎"))
        shot("316-改喊-主畫面")
        tap("bidHomeRow", opens: "bidPlace")
        XCTAssertTrue(wait("bidUsual", contains: "已經花了 800"))
        XCTAssertTrue(wait("bidPlace", contains: "照原本的"))
        shot("317-改喊視窗")
        any("bidLevel_large").tap()
        XCTAssertTrue(wait("bidPlace", contains: "改喊 1,610"))
        any("bidPlace").tap()
        XCTAssertTrue(disappears(any("bidPlace")))
        XCTAssertTrue(wait("bidHomeRow", contains: "吃喝這週還能花 810"))
    }

    /// 按了照原本的，那一行換回還能花，不再問。
    func testKeepBidStopsAsking() {
        launch("canChange")
        tap("bidHomeRow", opens: "bidPlace")
        XCTAssertTrue(wait("bidPlace", contains: "照原本的"))
        any("bidPlace").tap()
        XCTAssertTrue(disappears(any("bidPlace")))
        XCTAssertTrue(wait("bidHomeRow", contains: "吃喝這週還能花 1,090"))
    }

    // MARK: - 揭曉

    /// 守住：石斑魚留下來，接著喊新的一週。
    func testRevealKeptThenBidAgain() {
        launch("waitingKept")
        XCTAssertTrue(wait("bidHomeRow", contains: "上週的魚留下來了嗎"))
        shot("318-揭曉-主畫面")
        tap("bidHomeRow", opens: "bidRevealResult")
        XCTAssertTrue(wait("bidRevealResult", contains: "石斑魚留下來了"))
        XCTAssertTrue(any("bidRevealResult").label.contains("還剩 70"))
        XCTAssertTrue(any("bidRevealLater").exists)
        shot("319-揭曉-守住")
        any("bidRevealAgain").tap()
        XCTAssertTrue(any("bidPlace").waitForExistence(timeout: 30), "接著開喊價視窗")
        shot("320-揭曉-接著喊")
    }

    /// 沒守住：魚游走，第一次有寄居蟹。
    func testRevealMissed() {
        launch("waitingMissed")
        tap("bidHomeRow", opens: "bidRevealResult")
        XCTAssertTrue(wait("bidRevealResult", contains: "牠游走了"))
        XCTAssertTrue(any("bidRevealResult").label.contains("差 80"))
        XCTAssertTrue(any("bidRevealResult").label.contains("寄居蟹搬進來了"))
        shot("321-揭曉-沒守住")
        any("bidRevealLater").tap()
        XCTAssertTrue(disappears(any("bidRevealResult")))
        XCTAssertTrue(wait("bidHomeRow", contains: "這週要守"), "揭曉完可以喊新的一週")
    }

    func testRevealTooFewRecords() {
        launch("tooFew")
        tap("bidHomeRow", opens: "bidRevealResult")
        XCTAssertTrue(wait("bidRevealResult", contains: "牠還在外面游"))
        shot("322-揭曉-記得不多")
    }

    /// 從水族館頁揭曉：守住的魚住進這週的缸，圖鑑記一次。
    func testRevealInAquariumAndDex() {
        launch("waitingKept")
        openAquarium()
        shot("323-水族館-等揭曉")
        tap("bidTankAction", opens: "bidRevealResult")
        XCTAssertTrue(wait("bidRevealResult", contains: "石斑魚留下來了"))
        any("bidRevealLater").tap()
        XCTAssertTrue(disappears(any("bidRevealResult")))
        shot("324-水族館-守住的魚住下來")

        tap("aquariumDex", opens: "dexTotal")
        let grouper = any("bidDex_B02")
        for _ in 0..<20 where !(grouper.exists && grouper.isHittable) { app.swipeUp(velocity: .slow) }
        XCTAssertTrue(wait("bidDex_B02", contains: "石斑魚，來過 1 次"))
        XCTAssertTrue(any("bidDex_B01").label.contains("還沒來過"))
        app.swipeUp(velocity: .slow)
        shot("325-圖鑑-喊價來的魚")
    }

    // MARK: - 資料不夠、關掉水族館

    func testNotEnoughWeeks() {
        launch("unavailable")
        XCTAssertFalse(any("bidHomeRow").waitForExistence(timeout: 5), "資料不夠，主畫面不佔位子")
        openAquarium()
        XCTAssertTrue(wait("bidWeeksShort", contains: "再記 2 週就能喊價"))
        shot("326-水族館-再記兩週")
    }

    // MARK: - 深色、大字

    func testDark() {
        launch("canChange", extra: ["-forceDark"])
        tap("bidHomeRow", opens: "bidPlace")
        shot("327-深色-改喊視窗")
        any("bidCancel").tap()
        XCTAssertTrue(disappears(any("bidPlace")))
        shot("328-深色-主畫面")
        openAquarium()
        shot("329-深色-這週的缸")
    }

    func testDarkReveal() {
        launch("waitingMissed", extra: ["-forceDark"])
        tap("bidHomeRow", opens: "bidRevealResult")
        shot("330-深色-沒守住")
    }

    func testLargeText() {
        launch("canBid", extra: largeText)
        shot("331-大字-主畫面")
        tap("bidHomeRow", opens: "bidUsual")
        shot("332-大字-喊價視窗")
        let place = any("bidPlace")
        for _ in 0..<4 where !(place.exists && place.isHittable) { app.swipeUp(velocity: .slow) }
        XCTAssertTrue(place.isHittable, "大字時主按鈕要捲得到")
        place.tap()
        XCTAssertTrue(disappears(place))
        tap("entryButton", opens: "category_飲食")
        app.buttons["category_飲食"].tap()
        XCTAssertTrue(any("entryBidLine").waitForExistence(timeout: 30))
        shot("333-大字-記一筆那一行")
    }

    func testLargeTextReveal() {
        launch("waitingMissed", extra: largeText)
        tap("bidHomeRow", opens: "bidRevealResult")
        shot("334-大字-沒守住")
    }
}
