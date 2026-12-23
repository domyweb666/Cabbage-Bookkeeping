import XCTest

/// 水族館玩了一個多月之後（-aquariumPlayed，資料在 FinanceCore 的 AquariumDemo.swift）：
/// 月結、早上揭曉、換缸放飼料、買造景、對帳後的深度。這幾件事在剛開始的水族館走不到。截圖編號 265 到 274。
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
        app.pullOutFromStatus(element)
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
        item.tapMenuRow()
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

    /// 月結：回顧每一缸、放回大海、拿 10 顆珍珠；卡片不見。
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
        settledShot("266-月結-回顧")

        app.buttons["monthCloseDone"].tap()
        XCTAssertTrue(any("monthCloseResultTitle").waitForExistence(timeout: 30))
        XCTAssertTrue(wait("monthClosePearls", contains: "10"))
        settledShot("267-月結-結果")
        app.buttons["monthCloseClose"].tap()
        XCTAssertTrue(disappears(any("monthCloseResultTitle"), timeout: 30))
        XCTAssertFalse(any("monthCloseCard").exists, "結過就不再出現")
    }

    // MARK: - 早上揭曉、放飼料

    /// 昨天有飼料：選單、主畫面、水族館頁都說昨晚有魚來過；看了是誰，圖鑑就多一種；看完那張卡換成今晚的飼料。
    func testRevealNight() {
        launch(extra: ["-today", "2026-11-25"])
        XCTAssertTrue(wait("homeTanks", contains: "昨晚有魚來過"))
        settledShot("250-主畫面-昨晚有魚來過")
        openAquarium()
        XCTAssertTrue(any("waterNote").waitForExistence(timeout: 10), "舊玩法玩過的人要看到水位換方向的說明")
        settledShot("251-水族館-水位說明與昨晚")
        scrollTo(app.buttons["waterNoteClose"])
        app.buttons["waterNoteClose"].tap()
        XCTAssertTrue(disappears(any("waterNote")), "按知道了就收掉")
        settledShot("252-水族館-昨晚有魚來過")

        scrollTo(app.buttons["nightReveal"])
        app.buttons["nightReveal"].tap()
        XCTAssertTrue(any("revealName").waitForExistence(timeout: 30), "要看得到是誰")
        XCTAssertTrue(wait("revealTimes", contains: "第一次來"), "挑還沒來過的先來")
        let name = any("revealName").label
        settledShot("253-揭曉")
        app.buttons["revealClose"].tap()
        XCTAssertTrue(disappears(any("revealTitle")))
        XCTAssertTrue(wait("aquariumFeed", contains: "今晚的飼料放在"), "看完換成今晚的飼料")
        settledShot("268-水族館-今晚的飼料")

        push("aquariumDex", until: "dexTotal")
        XCTAssertTrue(wait("dexTotal", contains: "見過 4／21 種"))
        let row = app.buttons.containing(NSPredicate(format: "label CONTAINS %@", "\(name)，來過 1 次")).firstMatch
        scrollTo(row)
        settledShot("269-圖鑑-玩了一陣子")
        row.tap()
        XCTAssertTrue(wait("fishTimes", contains: "來過 1 次"))
        XCTAssertTrue(wait("fishUntilHome", contains: "再來 4 次就住下來"))
        settledShot("254-圖鑑-詳情-來過")
    }

    /// 今晚的飼料換一缸放。
    func testChooseTank() {
        launch(extra: ["-today", "2026-11-25"])
        openAquarium()
        scrollTo(app.buttons["waterNoteClose"])
        app.buttons["waterNoteClose"].tap()
        scrollTo(app.buttons["nightReveal"])
        app.buttons["nightReveal"].tap()
        XCTAssertTrue(any("revealName").waitForExistence(timeout: 30))
        app.buttons["revealClose"].tap()
        let feed = any("aquariumFeed")
        XCTAssertTrue(feed.waitForExistence(timeout: 30))
        scrollTo(feed)
        feed.tap()
        let traffic = app.buttons["交通缸，水剩 9%"].firstMatch
        XCTAssertTrue(traffic.waitForExistence(timeout: 10), "清單寫每一缸的水剩多少")
        XCTAssertTrue(app.buttons["儲蓄深海"].firstMatch.exists, "打開了的深海也能放")
        settledShot("245-選今晚放哪一缸")
        traffic.tap()
        XCTAssertTrue(wait("aquariumFeed", contains: "交通缸"))
    }

    /// 揭曉那一頁：深色、大字。
    func testRevealInDark() {
        launch(extra: ["-today", "2026-11-25", "-forceDark"])
        openAquarium()
        scrollTo(app.buttons["waterNoteClose"])
        app.buttons["waterNoteClose"].tap()
        scrollTo(app.buttons["nightReveal"])
        app.buttons["nightReveal"].tap()
        XCTAssertTrue(any("revealName").waitForExistence(timeout: 30))
        settledShot("246-深色-揭曉")
    }

    func testRevealInLargeText() {
        launch(extra: ["-today", "2026-11-25"] + largeText)
        openAquarium()
        settledShot("247-大字-水族館-水位說明")
        scrollTo(app.buttons["waterNoteClose"])
        app.buttons["waterNoteClose"].tap()
        let look = app.buttons["nightReveal"]
        scrollTo(look)
        look.tap()
        XCTAssertTrue(any("revealName").waitForExistence(timeout: 30))
        settledShot("248-大字-揭曉")
        XCTAssertTrue(app.buttons["revealClose"].isHittable, "大字時按得到好")
    }

    // MARK: - 造景

    func testBuyDecor() {
        launch(extra: ["-today", "2026-11-25"])
        openAquarium()
        push("aquariumDecor", until: "decorPearls")
        let stone = any("decor_G02")
        scrollTo(stone)
        stone.tap()
        // 確認鈕在系統的選單上，一缸一顆，用字找。
        let buy = app.buttons["放進飲食缸"].firstMatch
        XCTAssertTrue(buy.waitForExistence(timeout: 10), "買得起就要問放哪一缸")
        settledShot("270-造景-確認")
        buy.tap()
        XCTAssertTrue(wait("decor_G02", contains: "在飲食缸"))
        settledShot("271-造景-買好")

        // 買過的點了可以換一缸。
        stone.tap()
        let move = app.buttons["放進購物缸"].firstMatch
        XCTAssertTrue(move.waitForExistence(timeout: 10), "買過的可以換缸")
        move.tap()
        XCTAssertTrue(wait("decor_G02", contains: "在購物缸"))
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

    /// 深海打開、缸裡有住下來的魚和造景的水族館頁，深色。
    func testPlayedAquariumInDark() {
        launch(extra: ["-today", "2026-11-25", "-forceDark"])
        openAquarium()
        settledShot("273-深色-水族館-玩了一陣子")
        app.swipeUp(velocity: .slow)
        settledShot("274-深色-水族館-玩了一陣子-下半")
    }
}
