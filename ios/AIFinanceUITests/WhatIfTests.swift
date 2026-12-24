import XCTest

/// 「如果少花一點」：從分析頁「還能花」那張卡進去，按減號、關一項固定支出、把每月預算存下來。
/// 截圖編號 106 起。helper 照 AnalysisModesTests 抄（那邊是 private），改那邊不影響這裡。
///
/// 數字從 DemoData.planned 來（今天 11/25，前面三個完整的月份，FinanceCore 的 WhatIfTests 有對過）：
/// 第一類是居住，平常 9,000；每月固定支出照幾號排，第一項是停車月租 1,500；每月預算 36,000。
final class WhatIfTests: XCTestCase {
    private var app: XCUIApplication!

    override func setUp() {
        continueAfterFailure = false
        app = XCUIApplication()
        app.launchArguments = [
            "-memoryStore", "-slowToast", "-today", "2026-11-25",
            "-AppleLanguages", "(zh-Hant)", "-AppleLocale", "zh_TW",
            // 開 app 不自動彈記一筆，直接切到分析。
            "-noAutoEntry",
        ]
    }

    // MARK: - 小工具（照抄 AnalysisModesTests）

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

    /// 等數字滾完、視窗收好再拍。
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
        if label == "紀錄" { backToHome() } else { openMenu(label) }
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

    // MARK: - 這個檔自己的

    /// 名字開頭是這幾個字的第一個元件。分類叫什麼、固定支出叫什麼不寫死。
    private func first(_ query: XCUIElementQuery, startingWith prefix: String) -> XCUIElement {
        query.matching(NSPredicate(format: "identifier BEGINSWITH %@", prefix)).firstMatch
    }

    /// 到分析頁、切到「還能花」。
    private func openBudgetMode() {
        openAnalysis()
        choose("還能花")
        XCTAssertTrue(any("budgetHero").waitForExistence(timeout: 30))
    }

    /// 點「還能花」那張卡上的「如果少花一點」，等視窗出來。
    private func openWhatIf() {
        openBudgetMode()
        let entry = app.buttons["whatIfEntry"]
        XCTAssertTrue(entry.waitForExistence(timeout: 30))
        scrollTo(entry)
        // 那一列壓在螢幕最下面時，點下去可能點到底部的廣告或提示條（大字時遇過），
        // 所以先捲到螢幕上面三分之二再點。
        let limit = app.windows.firstMatch.frame.height * 0.66
        for _ in 0..<4 where entry.frame.maxY > limit { app.swipeUp(velocity: .slow) }
        entry.tap()
        // 第一下被吃掉、還停在分析頁，就再點一次。
        let save = app.buttons["whatIfSave"]
        if !save.waitForExistence(timeout: 10), entry.exists, entry.isHittable { entry.tap() }
        XCTAssertTrue(save.waitForExistence(timeout: 30))
        XCTAssertTrue(any("whatIfCut").waitForExistence(timeout: 30))
    }

    // MARK: - 主流程

    func testWhatIfFlow() {
        launch(demo: "planned")
        // 有完整的月份，卡片上有「如果少花一點」那一列（openWhatIf 裡面會確認），點開。
        openWhatIf()

        // 還沒調：少花是 0，按鈕不能按。
        XCTAssertTrue(wait("whatIfCut", contains: "NT$0"))
        XCTAssertFalse(app.buttons["whatIfSave"].isEnabled, "還沒少花，不能存")
        XCTAssertFalse(any("whatIfYear").exists)
        XCTAssertFalse(any("whatIfSavings").exists, "沒在存錢，沒有那一句")
        settledShot("106-如果少花一點-還沒調")

        // 第一類減兩下：每月少花 1,000，一年 12,000。
        let minus = first(app.buttons, startingWith: "whatIfMinus_")
        XCTAssertTrue(minus.waitForExistence(timeout: 30))
        XCTAssertFalse(first(app.buttons, startingWith: "whatIfPlus_").isEnabled, "還在平常的數字，不能再加")
        minus.tap()
        XCTAssertTrue(wait("whatIfCut", contains: "NT$500"))
        minus.tap()
        XCTAssertTrue(wait("whatIfCut", contains: "1,000"))
        XCTAssertTrue(wait("whatIfYear", contains: "12,000"))
        XCTAssertTrue(wait("whatIfSave", contains: "把每月預算改成 NT$35,000"))
        XCTAssertTrue(app.buttons["whatIfSave"].isEnabled)
        XCTAssertTrue(first(app.buttons, startingWith: "whatIfPlus_").isEnabled, "調過了，可以加回去")
        settledShot("107-如果少花一點-調過")

        // 關掉第一項固定支出（停車月租 1,500），金額跟著變。
        let toggle = first(app.switches, startingWith: "whatIfFixed_")
        scrollTo(toggle)
        toggle.tap()
        if !wait("whatIfCut", contains: "2,500", timeout: 5) {
            // 點在開關外框的正中間沒切到時，改點開關本體。
            toggle.coordinate(withNormalizedOffset: CGVector(dx: 0.8, dy: 0.5)).tap()
        }
        XCTAssertTrue(wait("whatIfCut", contains: "2,500"), "關掉一項固定支出，每月少花要加上它")
        XCTAssertTrue(wait("whatIfYear", contains: "30,000"))
        XCTAssertTrue(wait("whatIfSave", contains: "NT$33,500"))
        settledShot("108-如果少花一點-關固定支出")

        // 存成每月預算：視窗關掉，回到分析頁，底下出一則提示。
        app.buttons["whatIfSave"].tap()
        XCTAssertTrue(disappears(app.buttons["whatIfSave"], timeout: 30), "存好之後視窗要關掉")
        XCTAssertTrue(any("budgetHero").waitForExistence(timeout: 30), "關掉後回到分析頁")
        XCTAssertTrue(wait("toastText", contains: "每月預算改成 NT$33,500"))
        settledShot("109-如果少花一點-存成預算")
    }

    // MARK: - 紀錄不夠

    /// fresh 的紀錄都在這個月，沒有一個完整的月份，入口不出現。
    func testWhatIfHiddenWithoutHistory() {
        launch(demo: "fresh")
        openBudgetMode()
        XCTAssertTrue(app.buttons["budgetButton"].waitForExistence(timeout: 30), "訂每月預算那一列還在")
        XCTAssertFalse(app.buttons["whatIfEntry"].exists, "沒有完整的月份，不出現")
    }

    // MARK: - 深色、大字

    func testWhatIfInDark() {
        launch(demo: "planned", extra: ["-forceDark"])
        openWhatIf()
        let minus = first(app.buttons, startingWith: "whatIfMinus_")
        XCTAssertTrue(minus.waitForExistence(timeout: 30))
        minus.tap()
        XCTAssertTrue(wait("whatIfCut", contains: "NT$500"))
        settledShot("110-深色-如果少花一點")
    }

    func testWhatIfInLargeText() {
        launch(demo: "planned", extra: largeText)
        openWhatIf()
        let minus = first(app.buttons, startingWith: "whatIfMinus_")
        XCTAssertTrue(minus.waitForExistence(timeout: 30))
        scrollTo(minus)
        minus.tap()
        XCTAssertTrue(wait("whatIfCut", contains: "NT$500"))
        // 字很大時結果那幾行在可以捲的地方最上面，底部留按鈕。不往回捲：在最上面往下滑會把視窗滑掉。
        settledShot("111-大字-如果少花一點")
    }
}
