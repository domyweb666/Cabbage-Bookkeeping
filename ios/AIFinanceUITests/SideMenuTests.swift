import XCTest

/// 主畫面 B（多米 2026-12-15）：沒有分頁列，主畫面就是明細，左上選單、右上分析、底部記一筆。
/// 這個檔驗左上選單：打開的樣子、每一項點了到對的頁、點暗幕收起來。截圖編號 173 起。
/// helper 照 AIFinanceUITests 抄（那邊是 private），改那邊不影響這裡。
final class SideMenuTests: XCTestCase {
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

    /// 等選單滑完、頁面推完再拍。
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

    private var largeText: [String] {
        ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityL"]
    }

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

    /// 打開左上選單，等「明細」那一列出來。CI 的模擬器偶爾吃掉第一下，沒出來就再點，最多三次。
    private func openMenu() {
        backToHome()
        let first = app.buttons["menu_紀錄"]
        for _ in 0..<3 {
            menuButton.tap()
            if first.waitForExistence(timeout: 5) { break }
        }
        XCTAssertTrue(first.waitForExistence(timeout: 10), "點左上要打開選單")
    }

    /// 打開選單點一項，選單要收起來。
    private func pick(_ label: String) {
        openMenu()
        let item = app.buttons["menu_\(label)"]
        XCTAssertTrue(item.waitForExistence(timeout: 10), "選單裡要有「\(label)」")
        // 字很大時選單一頁放不下，下面幾項要捲上來才點得到。
        let menu = app.descendants(matching: .any)["sideMenu"].firstMatch
        for _ in 0..<4 where !item.isHittable && menu.exists { menu.swipeUp(velocity: .slow) }
        item.tapMenuRow()
        XCTAssertTrue(disappears(item), "點了選單要收起來")
    }

    // MARK: - 每一項都到得了

    func testMenuReachesEveryPage() {
        launch(demo: "steady")
        XCTAssertTrue(app.buttons["選單"].waitForExistence(timeout: 30), "左上選單念得出「選單」")
        XCTAssertTrue(app.buttons["分析"].exists, "右上分析念得出「分析」")

        openMenu()
        for label in ["分析", "預算", "成就", "固定要付的錢", "常用分類", "存錢", "設定"] {
            XCTAssertTrue(app.buttons["menu_\(label)"].exists, "選單裡要有「\(label)」")
        }
        XCTAssertTrue(wait("menu_成就", contains: "／"), "成就右邊寫拿到幾個")
        let budget = app.buttons["menu_預算"].label
        XCTAssertTrue(budget.contains("還能花") || budget.contains("超過"), "有訂預算時，預算右邊寫還能花或超出多少")
        let spent = app.staticTexts.matching(NSPredicate(format: "label CONTAINS %@", "月花了")).firstMatch
        XCTAssertTrue(spent.exists, "選單最上面寫這個月花了多少")
        settledShot("173-選單-打開")

        // 明細就是主畫面：選單收起來而已。
        app.buttons["menu_紀錄"].tapMenuRow()
        XCTAssertTrue(disappears(app.buttons["menu_紀錄"]), "點明細選單要收起來")
        XCTAssertTrue(app.buttons["monthTitle"].waitForExistence(timeout: 10))
        XCTAssertTrue(menuButton.isHittable, "還在主畫面")

        pick("分析")
        XCTAssertTrue(any("analysisMode").waitForExistence(timeout: 30), "選單點分析要到分析頁")
        XCTAssertTrue(app.navigationBars["分析"].exists, "分析頁的導覽列寫「分析」")
        settledShot("174-選單-分析")
        backToHome()

        pick("預算")
        XCTAssertTrue(any("budgetHint").waitForExistence(timeout: 30), "選單點預算要彈出預算視窗")
        settledShot("175-選單-預算")
        app.buttons["budgetCancel"].tap()
        XCTAssertTrue(disappears(any("budgetHint")), "按取消要關掉預算視窗")

        pick("成就")
        XCTAssertTrue(any("achievementsSummary").waitForExistence(timeout: 30), "選單點成就要到成就頁")
        settledShot("176-選單-成就")
        backToHome()

        pick("固定要付的錢")
        XCTAssertTrue(app.buttons["fixedAdd"].waitForExistence(timeout: 30), "選單點固定支出要到固定支出頁")
        settledShot("177-選單-固定支出")
        backToHome()

        pick("常用分類")
        XCTAssertTrue(app.navigationBars["常用分類"].waitForExistence(timeout: 30), "選單點常用分類要到常用分類頁")
        settledShot("178-選單-常用分類")
        backToHome()

        pick("存錢")
        XCTAssertTrue(app.navigationBars["存錢"].waitForExistence(timeout: 30), "選單點存錢要到存錢頁")
        settledShot("179-選單-存錢")
        backToHome()

        pick("設定")
        XCTAssertTrue(app.buttons["ledgersRow"].waitForExistence(timeout: 30), "選單點設定要到設定頁")
        XCTAssertTrue(app.navigationBars["設定"].exists, "設定頁的導覽列寫「設定」")
        settledShot("180-選單-設定")
        backToHome()

        // 右上的分析直接推進去。
        app.buttons["analysisButton"].tap()
        XCTAssertTrue(any("analysisMode").waitForExistence(timeout: 30), "右上分析要到分析頁")
        backToHome()
    }

    /// 點右邊露出來的暗幕，選單收起來，停在主畫面。
    func testScrimClosesMenu() {
        launch(demo: "steady")
        openMenu()
        // 讀屏念不念 XCUITest 驗不到（iOS 26 的 XCUITest 不吃 accessibilityHidden），真機用 VoiceOver 確認。
        // 這裡驗暗幕蓋住後面：主畫面的記一筆按不到。
        let entry = app.buttons["entryButton"]
        XCTAssertFalse(entry.exists && entry.isHittable, "選單開著，後面的記一筆按不到")
        app.coordinate(withNormalizedOffset: CGVector(dx: 0.95, dy: 0.5)).tap()
        XCTAssertTrue(disappears(app.buttons["menu_紀錄"]), "點暗幕要收起選單")
        XCTAssertTrue(menuButton.waitForExistence(timeout: 10))
        XCTAssertTrue(menuButton.isHittable, "收起來後停在主畫面")
    }

    // MARK: - 深色、大字

    func testMenuInDark() {
        launch(demo: "steady", extra: ["-forceDark"])
        XCTAssertTrue(any("monthTotal").waitForExistence(timeout: 30))
        settledShot("181-深色-主畫面")
        openMenu()
        settledShot("182-深色-選單")
    }

    func testMenuInLargeText() {
        launch(demo: "steady", extra: largeText)
        XCTAssertTrue(any("monthTotal").waitForExistence(timeout: 30))
        settledShot("183-大字-主畫面")
        openMenu()
        settledShot("184-大字-選單")
        // 字很大時選單放不下，捲得到最下面的設定。
        let settings = app.buttons["menu_設定"]
        for _ in 0..<4 where !(settings.exists && settings.isHittable) {
            app.buttons["menu_紀錄"].swipeUp(velocity: .slow)
        }
        XCTAssertTrue(settings.isHittable, "大字時也點得到設定")
        settledShot("185-大字-選單-捲到底")
        settings.tap()
        XCTAssertTrue(app.buttons["ledgersRow"].waitForExistence(timeout: 30))
    }
}
