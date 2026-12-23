import XCTest

/// 主畫面的小魚缸，和手感表「遊戲層開著」那一欄（白菜水族館，多米 2026-12-20）。截圖編號 255 到 262。
/// 動畫和震動畫面測試驗不到，這裡驗的是結果：動畫沒有擋到正事、該在的東西都在、數字都對。
/// 2026-12-23 魚缸換成 3D 轉盤，比以前高很多，明細往下推，要看某一筆先捲上來。換缸在 HomeTankRingTests。
/// 水族館關著時的手感在 FeelTests（不帶 -aquarium），兩邊各自一份。helper 照 FeelTests 抄。
///
/// 數字從 FinanceCore 的 DemoData 來，今天固定 11/25：
/// - byCategory：居住 9,000 剛好用完（水淺了）、飲食 6,000 花了 6,670（退潮了）、交通 6,000 花了 5,450（水淺了）、
///   購物 2,000 花了 800。沒訂總預算，加起來 23,000，這個月共花 23,090。
/// - steady：只訂了總預算 24,000，還能花 910，所以只有「這個月」一缸。
/// - fresh：一缸預算都沒訂。
final class AquariumFeelTests: XCTestCase {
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

    private func launch(demo: String, extra: [String] = ["-aquarium"]) {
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

    /// 魚缸很高，明細第一筆可能在提示條或「記一筆」後面，先往上捲到看得到。
    private func bringUp(_ element: XCUIElement) {
        for _ in 0..<6 where !element.exists || element.frame.maxY > bottomBarTop { app.swipeUp(velocity: .slow) }
    }

    /// 底部浮著的東西最上緣。提示條的字外面還有一圈底，多留一點。
    private var bottomBarTop: CGFloat {
        let toast = any("toastText")
        let top = app.buttons["entryButton"].frame.minY
        return (toast.exists ? min(top, toast.frame.minY) : top) - 24
    }

    /// 捲回最上面，總額卡和魚缸都看得到。
    private func backToTop() {
        let total = any("monthTotal")
        for _ in 0..<6 where !(total.exists && total.isHittable) { app.swipeDown(velocity: .fast) }
    }

    // MARK: - 魚游進來、游走

    /// 四缸都在；記一筆飲食，缸和那一列都在；左滑刪掉，那一列不見，缸還在。
    func testFishSwimsInAndAway() {
        launch(demo: "byCategory")
        XCTAssertTrue(any("homeTanks").waitForExistence(timeout: 30), "有訂分類預算，主畫面要有小魚缸")
        for name in ["居住", "飲食", "交通", "購物"] {
            XCTAssertTrue(wait("homeTanks", contains: name), "\(name)有訂預算，要有一缸")
        }
        XCTAssertTrue(wait("homeTanks", contains: "退潮了"))
        XCTAssertTrue(wait("monthTotal", contains: "本月支出 NT$23,090"))
        settledShot("255-主畫面小魚缸")

        openEntry()
        press("3", "7", "7")
        let food = app.buttons["category_飲食"]
        food.tap()
        XCTAssertTrue(food.isSelected, "點一下就選好")
        settledShot("256-記一筆-亮出缸的顏色")
        saveEntry()
        bringUp(row("飲食", "NT$377"))
        XCTAssertTrue(row("飲食", "NT$377").waitForExistence(timeout: 10), "剛記的那一筆要在清單裡")
        backToTop()
        XCTAssertTrue(wait("monthTotal", contains: "本月支出 NT$23,467"))
        XCTAssertTrue(any("homeTanks").exists, "記完小魚缸還在")
        XCTAssertTrue(app.buttons["undoButton"].firstMatch.waitForExistence(timeout: 10), "記下後照樣可以復原")
        settledShot("257-小魚缸-記下之後")

        let added = row("飲食", "NT$377")
        bringUp(added)
        added.swipeLeft()
        // 滑得不夠遠只會露出「刪除」，那就再點它；滑到底就直接刪了。
        let delete = app.buttons["刪除"].firstMatch
        if delete.waitForExistence(timeout: 3) { delete.tap() }
        XCTAssertTrue(wait("toastText", contains: "已刪除「飲食」"), "刪掉當下就有提示")
        XCTAssertTrue(disappears(row("飲食", "NT$377")), "那一列揉完要不見")
        backToTop()
        XCTAssertTrue(wait("monthTotal", contains: "本月支出 NT$23,090"))
        XCTAssertTrue(any("homeTanks").exists, "刪完小魚缸還在")
    }

    // MARK: - 那一缸退潮

    /// 購物還剩 1,200，記 1,300 就退潮了。
    func testTankTurnsOver() {
        launch(demo: "byCategory")
        XCTAssertTrue(wait("homeTanks", contains: "購物，預算剩 60%"))
        openEntry()
        press("1", "3", "00")
        app.buttons["category_購物"].tap()
        saveEntry()
        XCTAssertTrue(wait("homeTanks", contains: "購物，預算剩 0%，退潮了"))
        bringUp(row("購物", "NT$1,300"))
        XCTAssertTrue(row("購物", "NT$1,300").waitForExistence(timeout: 10))
        backToTop()
        settledShot("258-小魚缸-退潮了")
    }

    /// 只訂了總預算：一缸「這個月」。超出時總額卡照樣講超出多少。
    func testWholeMonthTank() {
        launch(demo: "steady")
        XCTAssertTrue(wait("homeTanks", contains: "這個月"))
        XCTAssertTrue(wait("homeTanks", contains: "水淺了"))
        openEntry()
        press("1", "00", "0")
        app.buttons["category_飲食"].tap()
        saveEntry()
        XCTAssertTrue(wait("monthTotal", contains: "超出 NT$90"))
        XCTAssertTrue(wait("homeTanks", contains: "退潮了"))
        XCTAssertTrue(app.buttons["homeBudgetEdit"].isHittable, "「改預算」照樣按得到")
        settledShot("259-小魚缸-只訂總預算")
    }

    // MARK: - 不該出現的時候

    func testNoTanksWithoutBudget() {
        launch(demo: "fresh")
        XCTAssertTrue(any("monthTotal").waitForExistence(timeout: 30))
        XCTAssertFalse(any("homeTanks").exists, "一缸預算都沒訂，不多一塊空的")
        settledShot("260-沒訂預算沒有小魚缸")
    }

    /// 水族館關著：沒有小魚缸，記一筆照舊。
    func testNoTanksWhenAquariumIsOff() {
        launch(demo: "byCategory", extra: [])
        XCTAssertTrue(wait("monthTotal", contains: "超出 NT$90"))
        XCTAssertFalse(any("homeTanks").exists, "沒帶 -aquarium 就沒有小魚缸")
        openEntry()
        press("3", "7", "7")
        app.buttons["category_飲食"].tap()
        saveEntry()
        XCTAssertTrue(row("飲食", "NT$377").waitForExistence(timeout: 10))
        XCTAssertFalse(any("homeTanks").exists)
    }

    // MARK: - 深色、大字

    func testTanksInDark() {
        launch(demo: "byCategory", extra: ["-aquarium", "-forceDark"])
        XCTAssertTrue(wait("homeTanks", contains: "飲食"))
        settledShot("261-深色-主畫面小魚缸")
    }

    /// 大字時魚缸左右滿版，沒有跑出畫面。
    func testTanksInLargeText() {
        launch(demo: "byCategory", extra: [
            "-aquarium", "-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityL",
        ])
        let strip = any("homeTanks")
        // 總額卡在大字時很高，魚缸可能要往下捲一點才看得到。
        for _ in 0..<4 where !(strip.exists && strip.isHittable) { app.swipeUp(velocity: .slow) }
        XCTAssertTrue(strip.waitForExistence(timeout: 30))
        let window = app.windows.firstMatch.frame
        XCTAssertGreaterThanOrEqual(strip.frame.minX, window.minX)
        XCTAssertLessThanOrEqual(strip.frame.maxX, window.maxX)
        settledShot("262-大字-主畫面小魚缸")
    }
}
