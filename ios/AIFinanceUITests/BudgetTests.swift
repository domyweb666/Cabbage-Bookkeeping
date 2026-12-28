import XCTest

/// 分類預算與明細頁總額卡的預算提醒（多米 2026-12-15）。截圖編號 140 起。
/// helper 照 WhatIfTests 抄（那邊是 private），改那邊不影響這裡。
///
/// 數字從 FinanceCore 的 DemoData 來，今天固定 11/25（CategoryBudgetTests 有對過）：
/// - steady：這個月花 23,090，預算 24,000，還能花 910。
/// - over：一樣的紀錄，預算 20,000，超出 3,090。
/// - byCategory：沒訂總預算，飲食 6,000（超出 670）、交通 6,000（還剩 550）、居住 9,000、購物 2,000，加起來 23,000，超出 90。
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

    // 底部三格（2026-12-25）。沒帶 -aquarium 的從帳本開始，只有記一筆和帳本兩格。

    /// 分頁列的「帳本」。看得到、按得到就是停在根頁。
    private var menuButton: XCUIElement { app.ledgerTab }

    /// 回到帳本分頁：開著的視窗關掉、推進去的頁退回來。
    private func backToHome() {
        app.goLedger()
    }

    /// 去某一頁。走哪條路在 Nav.swift。
    private func openMenu(_ label: String) {
        app.open(label)
    }

    /// 以前點分頁列的一頁，現在：明細就是回主畫面，其他走各自的入口。
    private func showTab(_ label: String) {
        if label == "明細" { backToHome() } else { openMenu(label) }
    }

    private func showLedger() {
        showTab("明細")
        XCTAssertTrue(any("monthTotal").waitForExistence(timeout: 30))
    }

    /// 到分析頁（從帳本右上進去）、切到「還能花」。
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
        // 整下往上滑會捲過頭，東西跑到上面標題列底下反而按不到。算好距離只拖那一段，放手前停一下不讓它滑。
        let height = app.windows.firstMatch.frame.height
        for _ in 0..<3 where element.exists && element.frame.maxY > height * 0.66 {
            let distance = (element.frame.midY - height * 0.4) / height
            let start = app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.55))
            let end = app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.55 - min(distance, 0.4)))
            start.press(forDuration: 0.1, thenDragTo: end, withVelocity: .slow, thenHoldForDuration: 0.4)
        }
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
        XCTAssertTrue(wait("monthTotal", contains: "本月支出 NT$23,090"))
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
        XCTAssertTrue(wait("monthTotal", contains: "超出 NT$3,090"), "超出時要講超出多少，不是只寫預算")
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
        XCTAssertTrue(wait("monthTotal", contains: "超出 NT$3,090"))

        openBudgetMode()
        let food = any("categoryBudget_飲食")
        scrollTo(food)
        XCTAssertTrue(wait("categoryBudget_飲食", contains: "超出 NT$670"))
        XCTAssertTrue(wait("categoryBudget_交通", contains: "還剩 NT$550"))
        XCTAssertTrue(app.buttons["categoryBudgetEdit"].exists, "看這個月時可以改預算")
        XCTAssertFalse(app.buttons["categoryBudgetHint"].exists, "訂了分類預算就不用再引導")
        settledShot("144-分析-分類預算卡")

        // 點一列進那一類的明細。
        lift(food)
        // 剛捲完的第一下偶爾只是停住捲動，沒進去就再點。真的壞掉三次都會失敗。
        for _ in 0..<3 {
            if food.exists, food.isHittable { food.tap() }
            if any("categoryDetailHeader").waitForExistence(timeout: 10) { break }
        }
        XCTAssertTrue(any("categoryDetailHeader").exists, "點分類預算要進那一類的明細")
        app.backButton.tap()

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
        XCTAssertTrue(wait("budgetMonthNote", contains: "沒填就用分類加起來的 NT$8,000"))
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
        let confirm = app.buttons["都清掉"]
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
        XCTAssertTrue(wait("monthTotal", contains: "超出 NT$90"))
        settledShot("148-深色-明細-超出")
        openBudgetMode()
        scrollTo(any("categoryBudget_飲食"))
        XCTAssertTrue(wait("categoryBudget_飲食", contains: "超出 NT$670"))
        settledShot("149-深色-分析-分類預算卡")
    }

    func testBudgetInLargeText() {
        launch(demo: "byCategory", extra: largeText)
        showLedger()
        XCTAssertTrue(wait("monthTotal", contains: "超出 NT$90"))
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
