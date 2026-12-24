import XCTest

/// 帳戶餘額與每週對帳（白菜水族館第一段，多米 2026-12-20）：選單「對帳」彈出視窗，
/// 第一次記下餘額、之後對上或補一筆差額，結果留在視窗裡；設定頁的「水族館」開關。截圖編號 210 到 219。
/// 「咔」的震動和聲音畫面測試驗不到，這裡驗的是結果：數字對、補的那一筆在明細裡、珍珠一週一次。
/// helper 照 BudgetTests、FeelTests 抄（那邊是 private），改那邊不影響這裡。
///
/// 數字（今天固定 11/25，一開始沒有紀錄）：
/// - 第一次輸入 50,000：只記下，沒有差額。
/// - 記一筆飲食 340 之後，帳上算出來 49,660；輸入 49,660 就對上。
/// - 再輸入 49,000：少了 660，補一筆「其他」660，這個月支出變 1,000。
final class ReconcileTests: XCTestCase {
    private var app: XCUIApplication!

    override func setUp() {
        continueAfterFailure = false
        app = XCUIApplication()
        // 水族館在畫面測試預設不出現，要看珍珠和設定頁的開關帶 -aquarium。
        app.launchArguments = [
            "-oldAquarium",
            "-memoryStore", "-slowToast", "-today", "2026-11-25",
            "-AppleLanguages", "(zh-Hant)", "-AppleLocale", "zh_TW",
            "-noAutoEntry",
        ]
    }

    // MARK: - 小工具（照抄 BudgetTests、FeelTests）

    private func launch(extra: [String] = []) {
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

    private var largeText: [String] {
        ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityL"]
    }

    /// 明細上的一列（整列是一個按鈕，標籤含標題、分類、金額）。
    private func row(_ fragments: String...) -> XCUIElement {
        let format = fragments.map { _ in "label CONTAINS %@" }.joined(separator: " AND ")
        return app.buttons.containing(NSPredicate(format: format, argumentArray: fragments)).firstMatch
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

    /// 打開左上選單，點一項。detail 有給的話，先看那一列右邊的小字對不對。
    /// CI 的模擬器偶爾吃掉第一下，選單沒出來就再點，最多三次。
    private func openMenu(_ label: String, detail: String? = nil) {
        backToHome()
        let item = app.buttons["menu_\(label)"]
        for _ in 0..<3 {
            menuButton.tap()
            if item.waitForExistence(timeout: 5) { break }
        }
        XCTAssertTrue(item.waitForExistence(timeout: 10), "選單裡要有「\(label)」")
        if let detail {
            XCTAssertTrue(item.label.contains(detail), "「\(label)」右邊要寫「\(detail)」，現在是「\(item.label)」")
        }
        // 字很大時選單一頁放不下，下面幾項要捲上來才點得到。
        let menu = app.descendants(matching: .any)["sideMenu"].firstMatch
        for _ in 0..<4 where !item.isHittable && menu.exists { menu.swipeUp(velocity: .slow) }
        item.tapMenuRow()
        XCTAssertTrue(disappears(item), "點了選單要收起來")
    }

    /// 點主畫面底部的「記一筆」，等「記下」出現。沒出來就再點，最多三次。
    private func openEntry() {
        let add = app.buttons["entryButton"]
        XCTAssertTrue(add.waitForExistence(timeout: 30))
        for _ in 0..<3 {
            if add.exists, add.isHittable { add.tap() }
            if app.buttons["entrySave"].waitForExistence(timeout: 10) { break }
        }
        XCTAssertTrue(app.buttons["entrySave"].waitForExistence(timeout: 30))
    }

    /// 記一筆支出：按數字鍵、選分類、記下，等視窗收起來。
    private func record(_ keys: [String], category: String) {
        openEntry()
        for key in keys { app.buttons["key_\(key)"].tap() }
        app.buttons["category_\(category)"].tap()
        app.buttons["entrySave"].tap()
        XCTAssertTrue(disappears(app.buttons["entrySave"]), "記下之後記一筆要收起來")
        XCTAssertTrue(app.buttons["monthTitle"].waitForExistence(timeout: 10), "收起來後回到明細")
    }

    // MARK: - 這個檔自己的

    /// 從選單打開對帳視窗。detail：選單「對帳」右邊應該寫什麼（還沒對過不寫，就不用給）。
    private func openReconcile(detail: String? = nil) {
        openMenu("錢對不對", detail: detail)
        XCTAssertTrue(any("reconcileIntro").waitForExistence(timeout: 30), "選單點對帳要彈出對帳視窗")
    }

    /// 在餘額那一格打數字。
    private func typeBalance(_ amount: String) {
        let field = app.textFields["reconcileBalance"]
        XCTAssertTrue(field.waitForExistence(timeout: 30))
        field.tap()
        field.typeText(amount)
    }

    /// 鍵盤上面的「完成」。CI 上偶爾找不到那一顆，找不到就不按，主要按鈕浮在鍵盤上面一樣按得到。
    private func closeKeyboard() {
        let done = app.buttons["reconcileKeyboardDone"]
        if done.waitForExistence(timeout: 5), done.isHittable { done.tap() }
    }

    /// 按最下面的主要按鈕，等結果畫面出來。
    private func finish() {
        let done = app.buttons["reconcileDone"]
        XCTAssertTrue(done.waitForExistence(timeout: 10))
        XCTAssertTrue(done.isEnabled, "輸入了餘額就能按")
        done.tap()
        XCTAssertTrue(any("reconcileResultTitle").waitForExistence(timeout: 30), "完成後視窗留著，換成結果")
    }

    /// 結果畫面按「好」，視窗收掉回到主畫面。
    private func closeResult() {
        let close = app.buttons["reconcileClose"]
        XCTAssertTrue(close.waitForExistence(timeout: 10))
        close.tap()
        XCTAssertTrue(disappears(any("reconcileResultTitle"), timeout: 30), "按好要收掉對帳視窗")
        XCTAssertTrue(menuButton.waitForExistence(timeout: 30), "收掉後回到主畫面")
    }

    /// 第一次對帳：輸入 50,000 記下、收掉。後面要比差額的測試先做這一步。
    private func reconcileFirst() {
        openReconcile()
        typeBalance("50000")
        finish()
        XCTAssertTrue(wait("reconcileResultTitle", contains: "記下了"))
        closeResult()
    }

    // MARK: - 主流程

    /// 第一次只記下餘額；記一筆 340 之後輸入 49,660 對上；再輸入 49,000 少了 660，補一筆「其他」。
    func testFirstThenMatchedThenMissing() {
        launch()
        XCTAssertTrue(menuButton.waitForExistence(timeout: 30))

        // 第一次：沒有帳上的數字可以比，按鈕是「記下這個數字」。
        openReconcile()
        XCTAssertFalse(any("reconcileExpected").exists, "第一次沒有帳上的數字可以比")
        XCTAssertFalse(app.buttons["reconcileDone"].isEnabled, "還沒輸入不能記")
        XCTAssertTrue(wait("reconcileDone", contains: "記下這個數字"))
        typeBalance("50000")
        XCTAssertFalse(any("reconcileDifference").exists, "第一次沒有差額")
        settledShot("210-對帳-第一次")
        finish()
        XCTAssertTrue(wait("reconcileResultTitle", contains: "記下了"))
        XCTAssertTrue(wait("reconcileResultBalance", contains: "NT$50,000"))
        XCTAssertTrue(wait("reconcileResultNote", contains: "下次打開，就能看錢對不對"))
        XCTAssertFalse(any("reconcilePearls").exists, "水族館沒出現，不給珍珠")
        settledShot("211-對帳-第一次-記下了")
        closeResult()

        // 記一筆支出 340：帳上算出來變 49,660，輸入一樣的數字就對上。
        record(["3", "4", "0"], category: "飲食")
        XCTAssertTrue(row("飲食", "NT$340").waitForExistence(timeout: 10))
        openReconcile(detail: "這週對過了")
        XCTAssertTrue(wait("reconcileExpected", contains: "NT$49,660"), "上次的餘額減掉剛記的 340")
        typeBalance("49660")
        XCTAssertTrue(wait("reconcileDifference", contains: "對上了"))
        XCTAssertTrue(wait("reconcileDone", contains: "對好了"))
        XCTAssertFalse(app.buttons["reconcileRemember"].exists, "對上了就沒有補記那張卡")
        settledShot("212-對帳-對上")
        finish()
        XCTAssertTrue(wait("reconcileResultTitle", contains: "對上了"))
        XCTAssertTrue(wait("reconcileResultBalance", contains: "NT$49,660"))
        XCTAssertFalse(any("reconcileResultNote").exists, "本來就對上，不用多一句")
        closeResult()
        XCTAssertFalse(row("對錢時補的").exists, "對上了不會多記一筆")

        // 少了 660：講少了多少，可以補一筆「其他」。
        openReconcile()
        typeBalance("49000")
        XCTAssertTrue(wait("reconcileDifference", contains: "少了 NT$660"))
        XCTAssertTrue(wait("reconcileGapTitle", contains: "660"))
        XCTAssertTrue(wait("reconcileDone", contains: "補一筆「其他」，對好了"))
        closeKeyboard()
        XCTAssertTrue(app.buttons["reconcileRemember"].waitForExistence(timeout: 10), "少了的時候可以自己補記")
        // 顏色要看截圖：少了多少是淡橘，不是紅的。
        settledShot("213-對帳-少了")
        finish()
        XCTAssertTrue(wait("reconcileResultTitle", contains: "對上了"))
        XCTAssertTrue(wait("reconcileResultBalance", contains: "NT$49,000"))
        XCTAssertTrue(wait("reconcileResultNote", contains: "NT$660"), "講補了哪一筆")
        settledShot("214-對帳-補一筆後對上")
        closeResult()

        // 明細多一筆「其他」660，備註是「對帳差額」；這個月支出 340 + 660。
        XCTAssertTrue(row("對錢時補的", "其他", "NT$660").waitForExistence(timeout: 30), "補的那一筆要在明細裡")
        XCTAssertTrue(wait("monthTotal", contains: "NT$1,000"))
        settledShot("215-明細-對帳差額那一筆")

        // 水族館沒出現時，設定頁沒有那一列開關。
        openMenu("設定")
        XCTAssertTrue(app.buttons["ledgersRow"].waitForExistence(timeout: 30))
        XCTAssertTrue(app.switches["按了會震動"].firstMatch.waitForExistence(timeout: 10))
        XCTAssertFalse(app.switches["settings_aquarium"].exists, "畫面測試預設沒有水族館開關")
        XCTAssertFalse(app.switches["水族館"].exists)
    }

    /// 「我想起來了，自己補記」：對帳視窗收掉，接著打開記一筆；沒有補差額那一筆。
    func testRememberOpensEntry() {
        launch()
        reconcileFirst()
        openReconcile()
        typeBalance("49000")
        XCTAssertTrue(wait("reconcileDifference", contains: "少了 NT$1,000"))
        closeKeyboard()
        let remember = app.buttons["reconcileRemember"]
        XCTAssertTrue(remember.waitForExistence(timeout: 10))
        for _ in 0..<4 where !remember.isHittable { app.swipeUp(velocity: .slow) }
        remember.tap()
        XCTAssertTrue(app.buttons["entrySave"].waitForExistence(timeout: 30), "對帳收掉之後要打開記一筆")
        XCTAssertFalse(any("reconcileIntro").exists, "對帳視窗已經收掉")
        app.buttons["entryCancel"].tap()
        XCTAssertTrue(disappears(app.buttons["entrySave"]), "按取消要關掉記一筆")
        XCTAssertTrue(menuButton.waitForExistence(timeout: 30))
        XCTAssertFalse(row("對錢時補的").exists, "自己補記就不會自動補一筆")
    }

    // MARK: - 水族館開著

    /// 水族館開著：對帳完成多一列珍珠 +5；同一週再對一次照樣能對，只是不再給。
    func testPearlsOncePerWeek() {
        launch(extra: ["-aquarium"])
        openReconcile()
        typeBalance("50000")
        finish()
        XCTAssertTrue(any("reconcilePearls").waitForExistence(timeout: 10), "水族館開著，這週第一次對帳有珍珠")
        XCTAssertTrue(wait("reconcilePearls", contains: "珍珠"))
        XCTAssertTrue(wait("reconcilePearls", contains: "5"))
        settledShot("218-對帳-珍珠")
        closeResult()

        openReconcile(detail: "這週對過了")
        typeBalance("50000")
        XCTAssertTrue(wait("reconcileDifference", contains: "對上了"))
        finish()
        XCTAssertTrue(wait("reconcileResultTitle", contains: "對上了"))
        XCTAssertFalse(any("reconcilePearls").exists, "同一週對第二次不再給珍珠")
        closeResult()
    }

    /// 設定頁「一般」有水族館開關，預設開著；關掉之後對帳照樣能用，只是沒有珍珠。
    func testAquariumSwitchInSettings() {
        launch(extra: ["-aquarium"])
        openMenu("設定")
        XCTAssertTrue(app.buttons["ledgersRow"].waitForExistence(timeout: 30))
        let byID = app.switches["settings_aquarium"].firstMatch
        let toggle = byID.waitForExistence(timeout: 10) ? byID : app.switches["水族館"].firstMatch
        XCTAssertTrue(toggle.waitForExistence(timeout: 30), "一般那一區要有「水族館」")
        for _ in 0..<4 where !toggle.isHittable { app.swipeUp(velocity: .slow) }
        XCTAssertEqual(toggle.value as? String, "1", "預設開著")
        settledShot("219-設定-水族館")

        toggle.tap()
        if toggle.value as? String != "0" {
            // 點在開關外框的正中間沒切到時，改點開關本體。
            toggle.coordinate(withNormalizedOffset: CGVector(dx: 0.9, dy: 0.5)).tap()
        }
        XCTAssertEqual(toggle.value as? String, "0", "點一下就關掉")

        openReconcile()
        typeBalance("50000")
        finish()
        XCTAssertTrue(wait("reconcileResultTitle", contains: "記下了"), "水族館關掉，對帳照樣能用")
        XCTAssertFalse(any("reconcilePearls").exists, "水族館關掉就不給珍珠")
        closeResult()
    }

    // MARK: - 深色、大字

    /// 走到「少了」那一步：第一次記 50,000，再輸入 49,000。
    private func reachMissing() {
        reconcileFirst()
        openReconcile()
        typeBalance("49000")
        XCTAssertTrue(wait("reconcileDifference", contains: "少了 NT$1,000"))
        closeKeyboard()
    }

    func testReconcileInDark() {
        launch(extra: ["-forceDark"])
        reachMissing()
        settledShot("216-深色-對帳-少了")
        finish()
        XCTAssertTrue(wait("reconcileResultTitle", contains: "對上了"))
        closeResult()
        XCTAssertTrue(row("對錢時補的", "其他", "NT$1,000").waitForExistence(timeout: 30))
    }

    func testReconcileInLargeText() {
        launch(extra: largeText)
        reachMissing()
        settledShot("217-大字-對帳-少了")
        XCTAssertTrue(app.buttons["reconcileDone"].isHittable, "大字時主要按鈕按得到")
        finish()
        XCTAssertTrue(wait("reconcileResultTitle", contains: "對上了"))
        XCTAssertTrue(app.buttons["reconcileClose"].isHittable, "大字時「好」按得到")
        closeResult()
    }
}
