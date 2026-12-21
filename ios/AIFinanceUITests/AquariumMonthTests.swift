import XCTest

/// 每月訪客、訪客簿（白菜水族館第三段，多米 2026-12-20）：水族館頁上的訪客卡、圖鑑最下面的訪客簿。
/// 截圖編號 245 到 254（現在用到 249，後面留給月結和儲蓄深海）。
/// helper 照 AquariumDexTests、ReconcileTests 抄（那邊是 private），改那邊不影響這裡。
///
/// 資料：示範資料 byCategory，今天固定 12/3，水族館帶 -aquarium 才出現。
/// - 12 月輪到節制河豚。11 月花最多的是居住 9,000（1 號的房租），12 月到今天也是 9,000。
/// - 還沒對過帳，卡上提醒「這個月對一次帳才算數」；對完帳那句就不見。
/// - 水族館當天才開始，11 月沒有水族館，所以不會有月結卡。月結視窗要另外的啟動參數才測得到。
final class AquariumMonthTests: XCTestCase {
    private var app: XCUIApplication!

    override func setUp() {
        continueAfterFailure = false
        app = XCUIApplication()
        app.launchArguments = [
            "-memoryStore", "-slowToast", "-today", "2026-12-03",
            "-AppleLanguages", "(zh-Hant)", "-AppleLocale", "zh_TW",
            "-noAutoEntry", "-demo", "byCategory", "-aquarium",
        ]
    }

    // MARK: - 小工具（照抄 AquariumDexTests、ReconcileTests）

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

    private func scrollTo(_ element: XCUIElement) {
        for _ in 0..<12 where !(element.exists && element.isHittable) || isUnderBottomBar(element) {
            app.swipeUp(velocity: .slow)
        }
        XCTAssertTrue(element.exists, "捲到底還是找不到")
    }

    /// 水族館頁底部那排鈕會蓋住清單。卡片在鈕後面時 isHittable 也是 true，點下去會點到鈕，所以自己比位置。
    private func isUnderBottomBar(_ element: XCUIElement) -> Bool {
        let bar = app.buttons["aquariumEntry"]
        guard element.exists, bar.exists else { return false }
        return element.frame.maxY > bar.frame.minY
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

    /// 打開左上選單，點一項。CI 的模擬器偶爾吃掉第一下，選單沒出來就再點，最多三次。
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
        item.tap()
        XCTAssertTrue(disappears(item), "點了選單要收起來")
    }

    // MARK: - 這個檔自己的

    /// 選單「水族館」→ 捲到訪客卡。
    private func openVisitor() {
        openMenu("水族館")
        XCTAssertTrue(any("aquariumDex").waitForExistence(timeout: 30), "選單點水族館要進到水族館頁")
        let card = any("visitorCard")
        scrollTo(card)
        XCTAssertTrue(wait("visitorCard", contains: "這個月的訪客：節制河豚"))
        // 按得到不代表整張都在畫面裡，再往上推一點，截圖才看得到整張。
        app.swipeUp(velocity: .slow)
    }

    /// 選單「對帳」→ 輸入餘額、完成、按好收掉。
    private func reconcileOnce() {
        openMenu("對帳")
        let field = app.textFields["reconcileBalance"]
        XCTAssertTrue(field.waitForExistence(timeout: 30))
        field.tap()
        field.typeText("50000")
        let done = app.buttons["reconcileDone"]
        XCTAssertTrue(done.waitForExistence(timeout: 10))
        done.tap()
        XCTAssertTrue(any("reconcileResultTitle").waitForExistence(timeout: 30))
        XCTAssertFalse(any("reconcileDepth").exists, "儲蓄深海還沒打開，結果不寫深度")
        app.buttons["reconcileClose"].tap()
        XCTAssertTrue(disappears(any("reconcileResultTitle"), timeout: 30), "按好要收掉對帳視窗")
    }

    // MARK: - 訪客卡

    /// 訪客卡寫是誰、做到什麼會留下來、兩個月的數字；還沒對過帳會提醒，對完就不提醒了。
    func testVisitorCardAndReconcileNote() {
        launch()
        openVisitor()
        XCTAssertTrue(wait("visitorCard", contains: "這個月居住花得比上個月少"))
        XCTAssertTrue(wait("visitorCard", contains: "上個月居住花 9,000"))
        XCTAssertTrue(wait("visitorCard", contains: "這個月到今天 9,000"))
        XCTAssertTrue(wait("visitorCard", contains: "這個月對一次帳才算數"), "河豚要對過帳才算數")
        XCTAssertFalse(any("monthCloseCard").exists, "水族館今天才開始，上個月不用月結")
        settledShot("245-水族館-訪客卡")

        reconcileOnce()
        openVisitor()
        XCTAssertFalse(any("visitorCard").label.contains("對一次帳"), "對過帳就不用再提醒")
        settledShot("246-水族館-訪客卡-對過帳")
    }

    /// 圖鑑最下面的訪客簿：還沒有訪客留下來時寫一句。
    func testVisitorBookEmpty() {
        launch()
        openMenu("水族館")
        let entry = any("aquariumDex")
        XCTAssertTrue(entry.waitForExistence(timeout: 30))
        scrollTo(entry)
        entry.tap()
        if !any("dexFeed").waitForExistence(timeout: 10), entry.exists, entry.isHittable { entry.tap() }
        XCTAssertTrue(any("dexFeed").waitForExistence(timeout: 30), "點圖鑑要進到圖鑑頁")
        scrollTo(any("visitorBookEmpty"))
        XCTAssertTrue(wait("visitorBookEmpty", contains: "還沒有訪客留下來"))
        settledShot("247-圖鑑-訪客簿-空的")
    }

    // MARK: - 深色、大字

    func testVisitorInDark() {
        launch(extra: ["-forceDark"])
        openVisitor()
        settledShot("248-深色-訪客卡")
    }

    func testVisitorInLargeText() {
        launch(extra: largeText)
        openVisitor()
        settledShot("249-大字-訪客卡")
    }
}
