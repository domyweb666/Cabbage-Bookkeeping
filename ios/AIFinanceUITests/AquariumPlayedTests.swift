import XCTest

/// 水族館玩了一個多月之後（-aquariumPlayed，資料在 FinanceCore 的 AquariumDemo.swift）：
/// 月結、孵化、買造景、對帳後的深度。這幾件事在剛開始的水族館走不到。截圖編號 265 到 274。
final class AquariumPlayedTests: XCTestCase {
    private var app: XCUIApplication!

    override func setUp() {
        continueAfterFailure = false
        app = XCUIApplication()
        app.launchArguments = [
            "-memoryStore", "-slowToast",
            "-AppleLanguages", "(zh-Hant)", "-AppleLocale", "zh_TW",
            "-noAutoEntry", "-demo", "byCategory", "-aquarium", "-aquariumPlayed",
        ]
    }

    // MARK: - 小工具（照抄 AquariumMonthTests）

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

    private func openAquarium() {
        openMenu("水族館")
        XCTAssertTrue(any("aquariumDex").waitForExistence(timeout: 30), "選單點水族館要進到水族館頁")
    }

    /// 水族館頁 → 圖鑑或造景。
    private func push(_ entry: String, until id: String) {
        let link = any(entry)
        XCTAssertTrue(link.waitForExistence(timeout: 30), "水族館頁要有入口 \(entry)")
        // 入口在地圖最上面的海面（2026-12-22 起）：前面往下捲過的話先捲回來。
        for _ in 0..<12 where !link.isHittable { app.swipeDown(velocity: .fast) }
        scrollTo(link)
        link.tap()
        if !any(id).waitForExistence(timeout: 10), link.exists, link.isHittable { link.tap() }
        XCTAssertTrue(any(id).waitForExistence(timeout: 30), "要進到那一頁")
    }

    // MARK: - 月結

    /// 月結：回顧每一缸、放回大海、拿 10 顆珍珠；卡片不見，留下來的訪客進訪客簿。
    func testCloseMonth() {
        launch(extra: ["-today", "2026-12-03"])
        openAquarium()
        let card = any("monthCloseCard")
        scrollTo(card)
        XCTAssertTrue(wait("monthCloseCard", contains: "11 月過完了"))
        settledShot("265-水族館-月結卡")
        card.tap()
        XCTAssertTrue(any("monthCloseTitle").waitForExistence(timeout: 30))
        XCTAssertTrue(any("monthTank_飲食").exists, "要列出飲食那一缸")
        XCTAssertTrue(any("monthCloseVisitor").exists, "要講上個月的訪客留下來沒有")
        settledShot("266-月結-回顧")

        app.buttons["monthCloseDone"].tap()
        XCTAssertTrue(any("monthCloseResultTitle").waitForExistence(timeout: 30))
        XCTAssertTrue(wait("monthClosePearls", contains: "10"))
        settledShot("267-月結-結果")
        app.buttons["monthCloseClose"].tap()
        XCTAssertTrue(disappears(any("monthCloseResultTitle"), timeout: 30))
        XCTAssertFalse(any("monthCloseCard").exists, "結過就不再出現")

        push("aquariumDex", until: "dexFeed")
        XCTAssertFalse(any("visitorBookEmpty").exists, "河豚留下來了，訪客簿不是空的")
    }

    // MARK: - 孵化、造景

    func testHatch() {
        launch(extra: ["-today", "2026-11-25"])
        openAquarium()
        push("aquariumDex", until: "dexFeed")
        let fish = any("fish_D03")
        scrollTo(fish)
        fish.tap()
        let hatch = app.buttons["fishHatch"]
        XCTAssertTrue(hatch.waitForExistence(timeout: 30), "蝴蝶魚遇到了、飼料也夠，要有孵化鈕")
        settledShot("268-圖鑑-可以孵化")
        hatch.tap()
        XCTAssertTrue(disappears(hatch), "孵好之後不再有孵化鈕")
        settledShot("269-圖鑑-孵出來")
    }

    func testBuyDecor() {
        launch(extra: ["-today", "2026-11-25"])
        openAquarium()
        push("aquariumDecor", until: "decorPearls")
        let stone = any("decor_G02")
        scrollTo(stone)
        stone.tap()
        // 確認鈕在系統的選單上，識別碼不一定帶得上去，找不到就用字找。
        let named = app.buttons["decorBuy"].firstMatch
        let buy = named.waitForExistence(timeout: 5) ? named : app.buttons["放進缸裡"].firstMatch
        XCTAssertTrue(buy.waitForExistence(timeout: 10), "買得起就要先問一次")
        settledShot("270-造景-確認")
        buy.tap()
        XCTAssertTrue(wait("decor_G02", contains: "放進缸裡了"))
        settledShot("271-造景-買好")
    }

    // MARK: - 深度

    /// 儲蓄深海打開了：對完帳的結果多一列「25% → 72%」。
    func testReconcileShowsDepth() {
        launch(extra: ["-today", "2026-11-25"])
        openMenu("對帳")
        let field = app.textFields["reconcileBalance"]
        XCTAssertTrue(field.waitForExistence(timeout: 30))
        field.tap()
        // 帳上算出來的餘額：一開始 20,000 加四個月的收入減支出 91,450。填別的數字會補一大筆差額，深度會倒退。
        field.typeText("111450")
        let done = app.buttons["reconcileDone"]
        XCTAssertTrue(done.waitForExistence(timeout: 10))
        done.tap()
        XCTAssertTrue(any("reconcileResultTitle").waitForExistence(timeout: 30))
        XCTAssertTrue(any("reconcileDepth").exists, "深海打開了，結果要寫深度")
        XCTAssertTrue(wait("reconcileDepth", contains: "從 25% 到 72%"), "這次對完比月初深")
        settledShot("272-對帳-深度")
    }

    /// 深海打開、缸裡有孵出來的魚和造景的水族館頁，深色。
    func testPlayedAquariumInDark() {
        launch(extra: ["-today", "2026-11-25", "-forceDark"])
        openAquarium()
        settledShot("273-深色-水族館-玩了一陣子")
        app.swipeUp(velocity: .slow)
        settledShot("274-深色-水族館-玩了一陣子-下半")
    }
}
