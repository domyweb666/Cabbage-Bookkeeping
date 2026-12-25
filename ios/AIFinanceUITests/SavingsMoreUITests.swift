import XCTest

/// 同時存好幾筆（完整版）和存到了送魚的畫面測試：資料放記憶體，截圖編號 470 到 479。
/// 啟動參數：`-fullVersion` 一打開就是買過的；`-aquarium` 才有水族館（才會送魚）。
/// helper 照 LedgersSavingsTests 抄（那邊是 private），改那邊不影響這裡。
final class SavingsMoreUITests: XCTestCase {
    private var app: XCUIApplication!

    private static let largeText = ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityL"]

    override func setUp() {
        continueAfterFailure = false
        app = XCUIApplication()
        app.launchArguments = [
            "-memoryStore", "-slowToast", "-today", "2026-11-25",
            "-AppleLanguages", "(zh-Hant)", "-AppleLocale", "zh_TW",
            // 開 app 不自動彈記一筆，從明細開始，要記帳就按底部那顆。
            "-noAutoEntry",
        ]
    }

    private func launch(_ extra: [String] = []) {
        app.launchArguments += extra
        app.launch()
    }

    private func shot(_ name: String) {
        let attachment = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }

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

    private var menuButton: XCUIElement { app.buttons["menuButton"] }

    /// 回到主畫面：推進去的頁按左上角的返回，一層一層退，最多五層。
    private func backToHome() {
        for _ in 0..<5 {
            if menuButton.exists, menuButton.isHittable { return }
            let named = app.buttons["BackButton"].firstMatch
            let back = named.exists ? named : app.navigationBars.buttons.firstMatch
            guard back.exists else { break }
            back.tap()
            _ = menuButton.waitForExistence(timeout: 3)
        }
        XCTAssertTrue(menuButton.waitForExistence(timeout: 30), "要回到主畫面")
    }

    /// 從左上選單打開存錢那一頁。
    private func openSavings() {
        backToHome()
        let item = app.buttons["menu_存錢"]
        for _ in 0..<3 {
            menuButton.tap()
            if item.waitForExistence(timeout: 5) { break }
        }
        XCTAssertTrue(item.waitForExistence(timeout: 10), "選單裡要有「存錢」")
        let menu = app.descendants(matching: .any)["sideMenu"].firstMatch
        for _ in 0..<4 where !item.isHittable && menu.exists { menu.swipeUp(velocity: .slow) }
        item.tapMenuRow()
        XCTAssertTrue(disappears(item), "點了選單要收起來")
    }

    /// 點一顆可能在畫面下面的按鈕：先捲到看得到。
    private func tapAfterScroll(_ id: String) {
        let button = app.buttons[id]
        XCTAssertTrue(button.waitForExistence(timeout: 30), "要有 \(id)")
        for _ in 0..<6 where !button.isHittable { app.swipeUp(velocity: .slow) }
        button.tap()
    }

    /// 開始存錢或再加一個的那一頁：填金額、按開始，等那一頁收起來。
    private func fillGoal(_ amount: String, shotName: String? = nil) {
        let field = app.textFields["savingsAmount"]
        XCTAssertTrue(field.waitForExistence(timeout: 30))
        field.tap()
        field.typeText(amount)
        XCTAssertTrue(wait("savingsPreview", contains: "就到"))
        if let shotName { shot(shotName) }
        app.buttons["savingsSave"].tap()
        XCTAssertTrue(disappears(field), "存好那一頁要收起來")
    }

    /// 從還沒開始存錢，開第一個。
    private func startFirstGoal(_ amount: String) {
        openSavings()
        let start = any("savingsStart")
        XCTAssertTrue(start.waitForExistence(timeout: 30))
        start.tap()
        fillGoal(amount)
        XCTAssertTrue(any("savingsCard").waitForExistence(timeout: 30))
    }

    /// 已經買了完整版：再加一個。
    private func addGoal(_ amount: String, becomes card: String, shotName: String? = nil) {
        tapAfterScroll("savingsAdd")
        fillGoal(amount, shotName: shotName)
        XCTAssertTrue(any(card).waitForExistence(timeout: 30), "多一張卡")
    }

    /// 點主畫面底部的「記一筆」記一筆收入，記下後視窗收起來、回到主畫面。
    private func recordIncome(_ keys: [String], category: String = "薪水") {
        backToHome()
        let add = app.buttons["entryButton"]
        XCTAssertTrue(add.waitForExistence(timeout: 30))
        add.tap()
        if !app.buttons["entrySave"].waitForExistence(timeout: 10), add.exists, add.isHittable { add.tap() }
        XCTAssertTrue(app.buttons["entrySave"].waitForExistence(timeout: 30))
        app.buttons["收入"].tap()
        let chip = app.buttons["category_\(category)"]
        XCTAssertTrue(chip.waitForExistence(timeout: 10))
        for key in keys { app.buttons["key_\(key)"].tap() }
        // 字很大時分類可能被擠到下面。
        for _ in 0..<4 where !chip.isHittable { app.swipeUp(velocity: .slow) }
        chip.tap()
        app.buttons["entrySave"].tap()
        XCTAssertTrue(disappears(app.buttons["entrySave"]), "記下之後記一筆收起來")
        XCTAssertTrue(wait("toastText", contains: "記好了"))
    }

    // MARK: - 免費：一個

    /// 沒買完整版只能有一個。點「再加一筆」出付費頁；按「先不用」回來什麼都沒多；買了就接著開新增那一頁。
    func testFreeHasOneGoalAndAddOpensOffer() {
        launch()
        startFirstGoal("30000")
        XCTAssertTrue(app.buttons["savingsAdd"].waitForExistence(timeout: 30))
        XCTAssertFalse(any("savingsOrder").exists, "只有一個不用說先後")
        shot("470-存錢頁-免費一個")

        tapAfterScroll("savingsAdd")
        XCTAssertTrue(wait("fullReason", contains: "同時存好幾筆錢要完整版"))
        XCTAssertFalse(app.textFields["savingsAmount"].exists, "沒買不會開新增那一頁")
        settledShot("471-再加一個-付費頁")
        app.buttons["fullClose"].tap()
        XCTAssertTrue(disappears(app.buttons["fullBuy"]))
        XCTAssertFalse(app.textFields["savingsAmount"].exists, "按先不用，什麼都不做")
        XCTAssertFalse(any("savingsCard-2").exists)

        tapAfterScroll("savingsAdd")
        let buy = app.buttons["fullBuy"]
        XCTAssertTrue(buy.waitForExistence(timeout: 30))
        for _ in 0..<40 where !buy.isEnabled { Thread.sleep(forTimeInterval: 0.5) }
        buy.tap()
        fillGoal("10000")
        XCTAssertTrue(any("savingsCard-2").waitForExistence(timeout: 30), "買好接著加第二個")
    }

    // MARK: - 完整版：好幾個

    /// 買了可以同時存三個。存下來的先算給上面的：35,000 先把第一個的 30,000 存滿，剩 5,000 給第二個。
    func testThreeGoalsFillInOrder() {
        launch(["-fullVersion"])
        startFirstGoal("30000")
        addGoal("10000", becomes: "savingsCard-2", shotName: "472-再加一個-新增頁")
        addGoal("5000", becomes: "savingsCard-3")
        XCTAssertTrue(any("savingsOrder").exists, "兩個以上要說錢先算給誰")
        XCTAssertFalse(app.buttons["fullBuy"].exists, "買了不會再出付費頁")

        recordIncome(["3", "5", "00", "0"])
        openSavings()
        XCTAssertTrue(wait("savingsHeadline", contains: "存到 NT$30,000 了"))
        XCTAssertTrue(wait("savingsHeadline-2", contains: "還差 NT$5,000"))
        XCTAssertTrue(wait("savingsHeadline-3", contains: "還差 NT$5,000"))
        shot("473-存錢頁-三個")
        app.swipeUp(velocity: .slow)
        settledShot("474-存錢頁-三個-下面")

        // 主畫面那一條、小工具看的都是第一個。
        backToHome()
        XCTAssertTrue(wait("savingsBar", contains: "存到 NT$30,000 了"))
    }

    func testGoalsInDark() {
        launch(["-fullVersion", "-forceDark"])
        startFirstGoal("30000")
        addGoal("10000", becomes: "savingsCard-2")
        addGoal("5000", becomes: "savingsCard-3")
        recordIncome(["3", "5", "00", "0"])
        openSavings()
        XCTAssertTrue(wait("savingsHeadline-2", contains: "還差 NT$5,000"))
        shot("475-深色-存錢頁-三個")
    }

    func testGoalsInLargeText() {
        launch(["-fullVersion"] + Self.largeText)
        startFirstGoal("30000")
        addGoal("10000", becomes: "savingsCard-2")
        addGoal("5000", becomes: "savingsCard-3")
        XCTAssertTrue(wait("savingsHeadline-2", contains: "記一筆收入就會開始算"))
        shot("476-大字-存錢頁-三個")
        app.swipeUp(velocity: .slow)
        settledShot("476b-大字-存錢頁-三個-下面")
    }

    // MARK: - 存到了送魚

    /// 存到了升起一張小卡。回傳前小卡還開著。
    private func reachGoalAndWaitForGift(_ extra: [String] = []) {
        launch(["-aquarium"] + extra)
        startFirstGoal("1000")
        recordIncome(["5", "00", "0"])
        XCTAssertTrue(wait("savingsGiftTitle", contains: "皇帶魚來了", timeout: 60), "第一次存到送皇帶魚")
        XCTAssertTrue(wait("savingsGiftNote", contains: "存到了，這條送你"))
    }

    /// 免費版也送。看過小卡之後，同一個目標再記收入不會再跳。
    func testReachedGoalGivesAFishOnce() {
        reachGoalAndWaitForGift()
        settledShot("477-存到了-送魚小卡")
        app.buttons["savingsGiftOK"].tap()
        XCTAssertTrue(disappears(any("savingsGiftCard")))

        recordIncome(["1", "00", "0"])
        Thread.sleep(forTimeInterval: 3)
        XCTAssertFalse(any("savingsGiftCard").exists, "同一個目標只送一次")
    }

    func testGiftCardInDark() {
        reachGoalAndWaitForGift(["-forceDark"])
        settledShot("478-深色-送魚小卡")
    }

    func testGiftCardInLargeText() {
        reachGoalAndWaitForGift(Self.largeText)
        settledShot("479-大字-送魚小卡")
    }
}
