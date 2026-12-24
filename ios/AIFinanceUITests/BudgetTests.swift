import XCTest

/// 分類預算與明細頁總額卡的預算提醒（多米 2026-12-15）。截圖編號 140 起。
/// helper 照 WhatIfTests 抄（那邊是 private），改那邊不影響這裡。
///
/// 數字從 FinanceCore 的 DemoData 來，今天固定 11/25（CategoryBudgetTests 有對過）：
/// - steady：這個月花 23,090，預算 24,000，還能花 910。
/// - over：一樣的紀錄，預算 20,000，超過 3,090。
/// - byCategory：沒訂總預算，飲食 6,000（超過 670）、交通 6,000（還剩 550）、居住 9,000、購物 2,000，加起來 23,000，超過 90。
/// - fresh：這個月花 7,005，其中飲食 185、交通 5,150。
final class BudgetTests: XCTestCase {
    private var app: XCUIApplication!

    override func setUp() {
        continueAfterFailure = false
        app = XCUIApplication()
        app.launchArguments = [
            "-memoryStore", "-slowToast", "-today", "2026-11-25",
            "-AppleLanguages", "(zh-Hant)", "-AppleLocale", "zh_TW",
            // 開 app 不自動彈記一筆，直接看明細。
            "-noAutoEntry",
        ]
    }

    // MARK: - 小工具（照抄 WhatIfTests）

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

    private func showLedger() {
        showTab("紀錄")
        XCTAssertTrue(any("monthTotal").waitForExistence(timeout: 30))
    }

    /// 到分析頁（從左上選單進去）、切到「還能花」。
    private func openBudgetMode() {
        showTab("分析")
        XCTAssertTrue(any("analysisMode").waitForExistence(timeout: 30))
        let control = app.segmentedControls["analysisMode"]
        let button = control.waitForExistence(timeout: 30) ? control.buttons["還能花"] : app.buttons["還能花"].firstMatch
        XCTAssertTrue(button.waitForExistence(timeout: 30))
        button.tap()
        XCTAssertTrue(any("budgetHero").waitForExistence(timeout: 30))
    }

    /// 往下捲到看得到、按得到為止。
    private func scrollTo(_ element: XCUIElement) {
        for _ in 0..<8 where !(element.exists && element.isHittable) { app.swipeUp(velocity: .slow) }
        XCTAssertTrue(element.exists, "捲到底還是找不到")
    }

    /// 主畫面底部浮著記一筆。要點的東西壓在它附近時會點到記一筆，先捲到螢幕上面三分之二。
    private func lift(_ element: XCUIElement) {
        let limit = app.windows.firstMatch.frame.height * 0.66
        for _ in 0..<4 where element.frame.maxY > limit { app.swipeUp(velocity: .slow) }
    }

    private var largeText: [String] {
        ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityL"]
    }

    // MARK: - 這個檔自己的

    /// 預算視窗開著的記號：最上面那一句。
    private func sheetIsOpen() -> Bool {
        any("budgetHint").waitForExistence(timeout: 30)
    }

    /// 點總額卡的上半張開預算視窗。整張卡的名字找不到時（外框沒進畫面樹），改點本月支出那一塊。
    private func openSheetFromCard() {
        let card = any("homeBudgetCard")
        let target = card.waitForExistence(timeout: 5) ? card : any("monthTotal")
        target.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.25)).tap()
        if !any("budgetHint").waitForExistence(timeout: 10) { any("monthTotal").tap() }
        XCTAssertTrue(sheetIsOpen(), "點總額卡要開預算視窗")
    }

    /// 在預算視窗某一類的格子填金額。
    private func fill(_ category: String, _ amount: String) {
        let field = app.textFields["budgetCategory_\(category)"]
        XCTAssertTrue(field.waitForExistence(timeout: 30))
        scrollTo(field)
        field.tap()
        field.typeText(amount)
    }

    /// 鍵盤上面的「完成」。CI 上偶爾找不到那一顆，找不到就不按，存預算那顆在導覽列一樣按得到。
    private func closeKeyboard() {
        let done = app.buttons["budgetKeyboardDone"]
        if done.waitForExistence(timeout: 5), done.isHittable { done.tap() }
    }

    private func saveSheet() {
        let save = app.buttons["budgetSave"]
        XCTAssertTrue(save.waitForExistence(timeout: 10))
        XCTAssertTrue(save.isEnabled, "有改過才能存")
        save.tap()
        XCTAssertTrue(disappears(any("budgetHint"), timeout: 30), "存好之後視窗要關掉")
    }

    // MARK: - 明細頁總額卡

    /// 有預算、還有剩：右邊是還能花多少，下面有預算金額和「改預算」。
    func testLedgerCardShowsWhatIsLeft() {
        launch(demo: "steady")
        showLedger()
        XCTAssertTrue(wait("monthTotal", contains: "這個月花了 NT$23,090"))
        XCTAssertTrue(wait("monthTotal", contains: "還能花 NT$910"))
        XCTAssertTrue(wait("monthTotal", contains: "預算 NT$24,000"))
        XCTAssertTrue(app.buttons["homeBudgetEdit"].waitForExistence(timeout: 10), "卡片上要有改預算")
        XCTAssertFalse(app.buttons["homeBudgetButton"].exists, "訂過了，不再出現訂預算")
        settledShot("140-明細-預算-還能花")
    }

    /// 超出：直接寫超出多少。點卡片開預算視窗，填兩類存起來，分析頁出現分類預算卡。
    func testOverBudgetThenCategoryBudgets() {
        launch(demo: "over")
        showLedger()
        XCTAssertTrue(wait("monthTotal", contains: "超過 NT$3,090"), "超出時要講超出多少，不是只寫預算")
        XCTAssertTrue(wait("monthTotal", contains: "預算 NT$20,000"))
        settledShot("141-明細-預算-超出")

        openSheetFromCard()
        XCTAssertFalse(app.buttons["budgetSave"].isEnabled, "還沒改，不能存")
        settledShot("142-預算視窗-從卡片打開")

        fill("飲食", "6000")
        fill("交通", "6000")
        settledShot("143-預算視窗-填兩類")
        closeKeyboard()
        saveSheet()

        // 整個月有訂 20,000，分類加起來比較少，明細頁照整個月的算，數字不變。
        XCTAssertTrue(wait("monthTotal", contains: "超過 NT$3,090"))

        openBudgetMode()
        let food = any("categoryBudget_飲食")
        scrollTo(food)
        XCTAssertTrue(wait("categoryBudget_飲食", contains: "超過 NT$670"))
        XCTAssertTrue(wait("categoryBudget_交通", contains: "還剩 NT$550"))
        XCTAssertTrue(app.buttons["categoryBudgetEdit"].exists, "看這個月時可以改預算")
        XCTAssertFalse(app.buttons["categoryBudgetHint"].exists, "訂了分類預算就不用再引導")
        settledShot("144-分析-分類預算卡")

        // 點一列進那一類的明細。
        lift(food)
        food.tap()
        XCTAssertTrue(any("categoryDetailHeader").waitForExistence(timeout: 30))
        app.navigationBars.buttons.firstMatch.tap()

        // 看上個月：這個月才訂的，上個月沒有這張卡。
        XCTAssertTrue(app.buttons["previousMonth"].waitForExistence(timeout: 30))
        scrollToTop()
        app.buttons["previousMonth"].tap()
        XCTAssertTrue(disappears(any("categoryBudget_飲食"), timeout: 30), "訂之前的月份沒有分類預算")
    }

    /// 回到最上面，月份那一排才按得到。
    private func scrollToTop() {
        let previous = app.buttons["previousMonth"]
        for _ in 0..<6 where !previous.isHittable { app.swipeDown(velocity: .slow) }
    }

    /// 只訂分類、不訂整個月：整個月用分類加起來，明細頁自己有還能花。之後可以整個不訂。
    func testOnlyCategoryBudgetsThenClear() {
        launch(demo: "fresh")
        showLedger()
        let entry = app.buttons["homeBudgetButton"]
        XCTAssertTrue(entry.waitForExistence(timeout: 30))
        entry.tap()
        XCTAssertTrue(sheetIsOpen())

        fill("飲食", "3000")
        fill("交通", "5000")
        XCTAssertTrue(wait("budgetMonthNote", contains: "沒寫的話，就用每一類加起來的 NT$8,000"))
        closeKeyboard()
        scrollTo(any("budgetMonthNote"))
        settledShot("145-預算視窗-只訂分類")
        saveSheet()

        // 8,000 − 這個月花的 7,005。
        XCTAssertTrue(wait("monthTotal", contains: "還能花 NT$995"))
        XCTAssertTrue(wait("monthTotal", contains: "預算 NT$8,000"))
        settledShot("146-明細-只訂分類")

        // 從「改預算」再打開，整個不訂：先問一次，清掉之後回到「訂每月預算」。
        let edit = app.buttons["homeBudgetEdit"]
        XCTAssertTrue(edit.waitForExistence(timeout: 30))
        edit.tap()
        XCTAssertTrue(sheetIsOpen())
        let clear = app.buttons["budgetClear"]
        scrollTo(clear)
        clear.tap()
        let confirm = app.buttons["全部清掉"]
        XCTAssertTrue(confirm.waitForExistence(timeout: 30), "不訂預算要先問一次")
        settledShot("147-預算視窗-不訂預算確認")
        confirm.tap()
        XCTAssertTrue(disappears(any("budgetHint"), timeout: 30))
        XCTAssertTrue(app.buttons["homeBudgetButton"].waitForExistence(timeout: 30), "清掉之後回到還沒訂的樣子")
    }

    /// 還沒訂分類預算：「還能花」那張卡最下面有一列引導，點了開預算視窗。
    func testHintWhenNoCategoryBudget() {
        launch(demo: "steady")
        openBudgetMode()
        let hint = app.buttons["categoryBudgetHint"]
        scrollTo(hint)
        XCTAssertFalse(any("categoryBudgetEdit").exists, "還沒訂就沒有分類預算卡")
        lift(hint)
        hint.tap()
        XCTAssertTrue(sheetIsOpen(), "引導那一列要開預算視窗")
    }

    // MARK: - 深色、大字

    func testBudgetInDark() {
        launch(demo: "byCategory", extra: ["-forceDark"])
        showLedger()
        XCTAssertTrue(wait("monthTotal", contains: "超過 NT$90"))
        settledShot("148-深色-明細-超出")
        openBudgetMode()
        scrollTo(any("categoryBudget_飲食"))
        XCTAssertTrue(wait("categoryBudget_飲食", contains: "超過 NT$670"))
        settledShot("149-深色-分析-分類預算卡")
    }

    func testBudgetInLargeText() {
        launch(demo: "byCategory", extra: largeText)
        showLedger()
        XCTAssertTrue(wait("monthTotal", contains: "超過 NT$90"))
        settledShot("150-大字-明細-超出")
        openSheetFromCard()
        settledShot("151-大字-預算視窗")
        // 填了東西就不能往下滑關掉，按取消離開。
        app.buttons["budgetCancel"].tap()
        XCTAssertTrue(disappears(any("budgetHint"), timeout: 30))
        openBudgetMode()
        scrollTo(any("categoryBudget_飲食"))
        settledShot("152-大字-分析-分類預算卡")
    }
}
