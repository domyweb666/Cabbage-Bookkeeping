import XCTest

/// 手感（多米 2026-12-20，docs/handoff/gamified-changes.md「手感」一節）：點鈔鍵盤、分類糖果鍵、掉進今天、溫和的水位線、揉掉紙條。
/// 動畫和震動畫面測試驗不到，這裡驗的是結果：動畫沒有擋到正事、該在的東西都在、數字都對。截圖編號 200 起。
/// helper 照 SideMenuTests 抄（那邊是 private），改那邊不影響這裡。
final class FeelTests: XCTestCase {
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

    private func launch(demo: String? = nil) {
        if let demo { app.launchArguments += ["-demo", demo] }
        app.launch()
    }

    private func shot(_ name: String) {
        let attachment = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }

    /// 等動畫跑完再拍。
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

    /// 明細上的一列（整列是一個按鈕，標籤含標題、分類、金額）。
    private func row(_ fragments: String...) -> XCUIElement {
        let format = fragments.map { _ in "label CONTAINS %@" }.joined(separator: " AND ")
        return app.buttons.containing(NSPredicate(format: format, argumentArray: fragments)).firstMatch
    }

    /// 點主畫面底部的「記一筆」，等「記下」出現。CI 的模擬器偶爾吃掉第一下，沒出來就再點，最多三次。
    private func openEntry() {
        let add = app.buttons["entryButton"]
        XCTAssertTrue(add.waitForExistence(timeout: 30))
        for _ in 0..<3 {
            if add.exists, add.isHittable { add.tap() }
            if app.buttons["entrySave"].waitForExistence(timeout: 10) { break }
        }
        XCTAssertTrue(app.buttons["entrySave"].waitForExistence(timeout: 30))
    }

    private func press(_ keys: String...) {
        for key in keys { app.buttons["key_\(key)"].tap() }
    }

    /// 按「記下」：一步就存好，視窗收起來回到明細。
    private func saveEntry() {
        app.buttons["entrySave"].tap()
        XCTAssertTrue(disappears(app.buttons["entrySave"]), "記下之後記一筆要收起來，中間沒有別的步驟")
        XCTAssertTrue(app.buttons["monthTitle"].waitForExistence(timeout: 10), "收起來後回到明細")
    }

    // MARK: - 掉進今天、溫和的水位線

    /// steady：這個月花 23,090、預算 24,000、還能花 910。
    /// 記 60：今天多一列、還能花變 850。再記 1,000：變成超過 150，卡片、那條線下面的預算和「改預算」都還在。
    func testSavedEntryLandsAndBudgetTurnsOver() {
        launch(demo: "steady")
        XCTAssertTrue(wait("monthTotal", contains: "還能花 NT$910"))

        openEntry()
        press("6", "0")
        app.buttons["category_飲食"].tap()
        saveEntry()
        XCTAssertTrue(wait("toastText", contains: "記好了。飲食"))
        XCTAssertTrue(row("飲食", "NT$60").waitForExistence(timeout: 10), "剛記的那一筆要在今天的清單裡")
        XCTAssertTrue(wait("monthTotal", contains: "這個月花了 NT$23,150"))
        XCTAssertTrue(wait("monthTotal", contains: "還能花 NT$850"), "還能花要跟著少")
        XCTAssertTrue(app.buttons["undoButton"].firstMatch.waitForExistence(timeout: 10), "記下後照樣可以復原")
        settledShot("200-手感-掉進今天")

        openEntry()
        press("1", "00", "0")
        app.buttons["category_飲食"].tap()
        saveEntry()
        XCTAssertTrue(row("飲食", "NT$1,000").waitForExistence(timeout: 10))
        XCTAssertTrue(wait("monthTotal", contains: "超過 NT$150"), "超出時講超出多少")
        XCTAssertTrue(wait("monthTotal", contains: "預算 NT$24,000"))
        XCTAssertTrue(any("homeBudgetCard").exists, "超出時總額卡還在")
        XCTAssertTrue(app.buttons["homeBudgetEdit"].isHittable, "那條線下面的「改預算」照樣按得到")
        // 顏色要看截圖：數字和線是淡橘，不是紅的。
        settledShot("201-手感-超出轉淡橘")
    }

    // MARK: - 揉掉紙條

    /// fresh：這個月花 7,005，今天有便當 120。左滑刪掉：那一列不見、下面出現復原；按復原放回來。
    func testSwipeDeleteThenUndo() {
        launch(demo: "fresh")
        let lunch = row("便當", "NT$120")
        XCTAssertTrue(lunch.waitForExistence(timeout: 30))
        XCTAssertTrue(wait("monthTotal", contains: "NT$7,005"))

        lunch.swipeLeft()
        // 滑得不夠遠只會露出「刪除」，那就再點它；滑到底就直接刪了。
        let delete = app.buttons["刪除"].firstMatch
        if delete.waitForExistence(timeout: 3) { delete.tap() }
        XCTAssertTrue(wait("toastText", contains: "「便當」刪掉了"), "刪掉當下就有提示")
        XCTAssertTrue(wait("monthTotal", contains: "NT$6,885"), "總額當下就少")
        XCTAssertTrue(disappears(row("便當", "NT$120")), "那一列揉完要不見")
        XCTAssertTrue(row("外套", "NT$1,280").exists, "同一天的另一筆還在")
        XCTAssertTrue(app.buttons["undoButton"].firstMatch.waitForExistence(timeout: 10), "下面要有復原")
        settledShot("202-手感-揉掉後有復原")

        app.buttons["undoButton"].firstMatch.tap()
        XCTAssertTrue(row("便當", "NT$120").waitForExistence(timeout: 10), "復原後要回來")
        XCTAssertTrue(wait("monthTotal", contains: "NT$7,005"))
        XCTAssertTrue(row("便當", "NT$120").isHittable, "放回來的那一列照樣點得到")
    }

    // MARK: - 點鈔鍵盤、分類糖果鍵

    /// 連按八位數：金額對、沒有跑出畫面；退格、選分類、記下都還是一步。
    func testTypingAndPickingStayOneStep() {
        launch()
        openEntry()
        press("1", "2", "3", "4", "5", "6", "7", "8")
        XCTAssertTrue(wait("entryAmount", contains: "12,345,678"))
        let amount = any("entryAmount")
        let window = app.windows.firstMatch.frame
        XCTAssertGreaterThan(amount.frame.minX, window.minX, "位數按滿，金額左邊沒有跑出畫面")
        XCTAssertLessThan(amount.frame.maxX, window.maxX, "金額右邊沒有跑出畫面")
        settledShot("203-手感-金額按滿")

        press("back", "back", "back", "back", "back")
        XCTAssertEqual(amount.label, "123", "連按退格，一下刪一位")
        let food = app.buttons["category_飲食"]
        food.tap()
        XCTAssertTrue(food.isSelected, "點一下就選好")
        XCTAssertTrue(app.buttons["entrySave"].isEnabled)
        saveEntry()
        XCTAssertTrue(row("飲食", "NT$123").waitForExistence(timeout: 10))
        XCTAssertTrue(wait("monthTotal", contains: "NT$123"))
    }
}
