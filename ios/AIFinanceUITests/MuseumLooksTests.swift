import XCTest

/// 經營水族館的樣子，拍給人看（截圖從 410 起）。玩法對不對在 MuseumFlowTests，這裡只走到那一頁。
final class MuseumLooksTests: MuseumUITestCase {
    /// 等視窗升完、鏡頭停好再拍。只影響好不好看，不影響過不過。
    private func shot(_ name: String) {
        Thread.sleep(forTimeInterval: 2)
        let attachment = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }

    // MARK: - 主畫面、記一筆

    func testHomeAndEntry() {
        launch("start")
        shot("410-主畫面-剛開始")
        launch("mid")
        shot("411-主畫面-有門票可以收")
        openEntry()
        fillEntry("120", category: "飲食")
        XCTAssertTrue(any("museum-entry-gain").waitForExistence(timeout: patience))
        shot("412-記一筆-拿海藻")
        saveEntry()
        shot("413-主畫面-記完一筆")
    }

    // MARK: - 館

    func testHallsAndCollect() {
        launch("mid")
        enterMuseum()
        tap("museum-hall-0", opens: "museum-site-0")
        shot("414-館-淺海館")
        tap("museum-hall-1", opens: "museum-site-6")
        shot("415-館-珊瑚館")
        tapAway("museum-collect")
        // 門票飛完，缸位的標籤才會回來。
        _ = site("人氣")
        Thread.sleep(forTimeInterval: 2)
        shot("416-館-收門票後")
    }

    func testBuildAndTank() {
        launch("mid")
        enterMuseum()
        let tank = site("人氣")
        openSite(site("可以蓋一缸"), "museum-build-food")
        shot("417-蓋缸")
        tapAway("museum-build-close")
        openSite(tank, "museum-tank-close")
        shot("418-缸內-上面")
        reach("museum-upgrade")
        shot("419-缸內-整理這一缸")
    }

    func testOpenHall() {
        launch("rich")
        enterMuseum()
        collectIfDue()
        tap("museum-hall-2", opens: "museum-open")
        shot("420-開新館-可以開")
        tapAway("museum-open")
        _ = site("空的")
        shot("421-開新館-開好了")
    }

    func testLook() {
        launch("mid")
        enterMuseum()
        openSite(site("人氣"), "museum-tank-close")
        tap("museum-look-open", opens: "museum-look-back")
        shot("422-看魚")
        // 魚畫在立體畫面上，沒有識別碼，只能試幾個位置。都沒點到就少一張圖，不算錯。
        let spots = [(0.5, 0.5), (0.4, 0.45), (0.6, 0.55), (0.35, 0.55), (0.65, 0.45), (0.5, 0.58)]
        for (x, y) in spots {
            app.coordinate(withNormalizedOffset: CGVector(dx: x, dy: y)).tap()
            guard any("museum-look-name").waitForExistence(timeout: 5) else { continue }
            shot("423-看魚-點一條")
            break
        }
    }

    // MARK: - 造景

    func testDecor() {
        launch("rich")
        enterMuseum()
        // 招牌那一缸最大，放了沉船和兩個造景；進來就停在那一館。
        let star = site("今天的招牌")
        let first = site("人氣")
        shot("460-造景-館")
        openSite(star, "museum-decor-slots")
        reach("museum-decor-more")
        shot("461-造景-缸內")
        closeTank()

        // 第一缸還有位子，攤開來每一種都買得到。
        openSite(first, "museum-decor-slots")
        reach("museum-decor-more")
        tapAway("museum-decor-more")
        reach("museum-decor-G08")
        shot("462-造景-展開")
        closeTank()
        lookAtDecor(star)
        shot("463-造景-看魚")
    }

    func testDecorDark() {
        launch("rich", extra: ["-forceDark"])
        enterMuseum()
        let star = site("今天的招牌")
        shot("464-深色-造景-館")
        lookAtDecor(star)
        shot("465-深色-造景-看魚")
    }

    private func lookAtDecor(_ tank: String) {
        openSite(tank, "museum-tank-close")
        tap("museum-look-open", opens: "museum-look-back")
    }

    // MARK: - 圖鑑

    func testDex() {
        launch("mid")
        enterMuseum()
        tap("museum-dex", opens: "museum-dex-total")
        shot("424-圖鑑")
        reach("museum-dex-fish-D01")
        tap("museum-dex-fish-D01", opens: "museum-dex-name")
        shot("425-圖鑑-介紹卡")
        tapAway("museum-dex-close")
        tap("museum-dex-little", opens: "museum-dex-little-score")
        shot("426-圖鑑-記帳小魚")
    }

    // MARK: - 對帳、月結、改版說明

    func testReconcileResult() {
        launch("start")
        reconcile("50000")
        XCTAssertTrue(any("museum-reconcile-gain").waitForExistence(timeout: patience))
        shot("427-對帳結果")
    }

    func testMonthClose() {
        launch("rich")
        reach("museum-month")
        shot("428-主畫面-可以月結")
        tap("museum-month", opens: "monthCloseDone")
        shot("429-月結-回顧")
        tap("monthCloseDone", opens: "museum-month-gain")
        shot("430-月結-結果")
    }

    func testWelcome() {
        launch("upgrade", landmark: "museum-welcome-title")
        shot("431-改版說明")
    }

    // MARK: - 深色、大字

    func testDark() {
        shootMainPages(["-forceDark"], name: "深色", from: 440)
    }

    /// accessibility3。
    func testLargeText() {
        shootMainPages(
            ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXL"], name: "大字", from: 450
        )
    }

    /// 主畫面、記一筆、館、缸內、圖鑑。
    private func shootMainPages(_ extra: [String], name: String, from first: Int) {
        launch("mid", extra: extra)
        shot("\(first)-\(name)-主畫面")

        openEntry()
        let category = app.buttons["category_飲食"]
        XCTAssertTrue(category.waitForExistence(timeout: patience))
        category.tap()
        XCTAssertTrue(any("museum-entry-gain").waitForExistence(timeout: patience))
        shot("\(first + 1)-\(name)-記一筆")
        tapAway("entryCancel")

        reach("museum-card")
        shot("\(first + 2)-\(name)-主畫面-水族館卡片")
        enterMuseum()
        let tank = site("人氣")
        shot("\(first + 3)-\(name)-館")

        openSite(tank, "museum-tank-close")
        shot("\(first + 4)-\(name)-缸內-上面")
        reach("museum-upgrade")
        shot("\(first + 5)-\(name)-缸內-整理這一缸")
        closeTank()

        tap("museum-dex", opens: "museum-dex-total")
        shot("\(first + 6)-\(name)-圖鑑")
        reach("museum-dex-fish-D01")
        shot("\(first + 7)-\(name)-圖鑑-魚")
    }
}

// MARK: - 共用的小工具

/// 經營水族館畫面測試共用的小工具。MuseumFlowTests、MuseumLooksTests 都從這裡來，這個類別自己沒有測試。
/// 資料用 -museumDemo 的四種樣子，日子由假資料決定，所以不帶 -today。-museumStill 讓立體的館停住。
class MuseumUITestCase: XCTestCase {
    var app: XCUIApplication!

    /// 慢的機器很常見，等東西一律給這麼久。
    let patience: TimeInterval = 60

    override func setUp() {
        continueAfterFailure = false
        app = XCUIApplication()
    }

    // MARK: 打開

    /// 打開 app，等 landmark 出來。同一個測試可以叫好幾次，每次都從頭開始。
    func launch(_ demo: String, extra: [String] = [], landmark: String = "museum-card") {
        app.launchArguments = [
            "-memoryStore", "-noAutoEntry", "-museumStill",
            "-AppleLanguages", "(zh-Hant)", "-AppleLocale", "zh_TW",
            "-museumDemo", demo,
        ] + extra
        app.launch()
        XCTAssertTrue(any(landmark).waitForExistence(timeout: patience), "\(demo) 打開後要有 \(landmark)")
    }

    // MARK: 找

    func any(_ id: String) -> XCUIElement {
        app.descendants(matching: .any)[id].firstMatch
    }

    func text(_ fragment: String) -> XCUIElement {
        app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS %@", fragment)).firstMatch
    }

    /// 現在這一館裡，念出來有這幾個字的缸位，回傳它的 id。不寫死第幾缸，示範的走法改了也找得到。
    func site(_ words: String) -> String {
        let rule = NSPredicate(format: "identifier BEGINSWITH %@ AND label CONTAINS %@", "museum-site-", words)
        let found = app.descendants(matching: .any).matching(rule).firstMatch
        XCTAssertTrue(found.waitForExistence(timeout: patience), "這一館要有「\(words)」的缸位")
        return found.identifier
    }

    func label(_ id: String) -> String {
        let element = any(id)
        return element.exists ? element.label : ""
    }

    // MARK: 等

    func poll(_ timeout: TimeInterval, _ isDone: () -> Bool) -> Bool {
        let end = Date().addingTimeInterval(timeout)
        while Date() < end {
            if isDone() { return true }
            Thread.sleep(forTimeInterval: 0.5)
        }
        return isDone()
    }

    func wait(_ id: String, contains fragment: String) -> Bool {
        poll(patience) { label(id).contains(fragment) }
    }

    func disappears(_ id: String) -> Bool {
        poll(patience) { !any(id).exists }
    }

    // MARK: 數字

    /// 一句話裡的數字，照順序。「還差 1,046 張」是 1046。
    func numbers(in sentence: String) -> [Int] {
        sentence.split { !"0123456789,".contains($0) }
            .compactMap { Int($0.replacingOccurrences(of: ",", with: "")) }
    }

    /// 那個東西念出來的第一個數字。word 有給的話，從那幾個字後面開始找。
    func number(_ id: String, after word: String? = nil) -> Int? {
        let sentence = label(id)
        guard let word else { return numbers(in: sentence).first }
        guard let found = sentence.range(of: word) else { return nil }
        return numbers(in: String(sentence[found.upperBound...])).first
    }

    func readNumber(_ id: String, after word: String? = nil) throws -> Int {
        XCTAssertTrue(any(id).waitForExistence(timeout: patience), "找不到 \(id)")
        return try XCTUnwrap(number(id, after: word), "\(id) 念的是「\(label(id))」，讀不到數字")
    }

    func expect(_ id: String, after word: String? = nil, _ count: Int, _ why: String) {
        let isRight = poll(patience) { number(id, after: word) == count }
        XCTAssertTrue(isRight, "\(why)：要是 \(count)，現在念「\(label(id))」")
    }

    // MARK: 點

    /// 點到 isDone 為止。CI 的模擬器偶爾吃掉第一下，沒反應再點，最多三次。
    func tap(_ id: String, until isDone: () -> Bool) {
        XCTAssertTrue(any(id).waitForExistence(timeout: patience), "找不到 \(id)")
        for _ in 0..<3 {
            let button = any(id)
            if button.exists { button.tapMenuRow() }
            if poll(20, isDone) { return }
        }
        XCTFail("點了 \(id) 沒有反應")
    }

    func tap(_ id: String, opens landmark: String) {
        tap(id) { any(landmark).exists }
    }

    func tapAway(_ id: String) {
        tap(id) { !any(id).exists }
    }

    /// 慢慢往下捲到點得到為止。從這個高度拖，視窗只開一半時拖得到視窗裡面，主畫面也不會拖到最下面的「記一筆」。
    @discardableResult
    func reach(_ element: XCUIElement, _ name: String) -> XCUIElement {
        for _ in 0..<60 {
            if element.exists, element.isHittable { return element }
            let from = app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.74))
            let to = app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.54))
            from.press(forDuration: 0.05, thenDragTo: to, withVelocity: .slow, thenHoldForDuration: 0.1)
        }
        XCTAssertTrue(element.exists && element.isHittable, "捲到底還是找不到 \(name)")
        return element
    }

    @discardableResult
    func reach(_ id: String) -> XCUIElement { reach(any(id), id) }

    // MARK: 走到哪一頁

    var menuButton: XCUIElement { app.buttons["menuButton"] }

    /// 回主畫面。館自己有返回，其他頁用導覽列的。
    func backToHome() {
        for _ in 0..<5 {
            if menuButton.exists, menuButton.isHittable { return }
            let back = any("museum-back")
            let bar = app.backButton
            if back.exists {
                back.tapMenuRow()
            } else if bar.exists {
                bar.tap()
            }
            _ = menuButton.waitForExistence(timeout: 10)
        }
        XCTAssertTrue(menuButton.waitForExistence(timeout: patience), "要回到主畫面")
    }

    func showMenu() {
        backToHome()
        tap("menuButton", opens: "menu_設定")
    }

    func openMenu(_ title: String) {
        showMenu()
        let id = "menu_\(title)"
        XCTAssertTrue(any(id).waitForExistence(timeout: patience), "選單裡要有「\(title)」")
        tapAway(id)
    }

    /// 從主畫面的卡片進館。
    func enterMuseum() {
        reach("museum-card")
        tap("museum-card", opens: "museum-tickets")
    }

    /// 點一個缸位，等視窗出來。
    func openSite(_ id: String, _ landmark: String) {
        tap(id, opens: landmark)
    }

    /// 收掉缸內的視窗。視窗開著時讀不到上面的門票和材料。
    func closeTank() {
        tapAway("museum-tank-close")
        XCTAssertTrue(any("museum-tickets").waitForExistence(timeout: patience))
    }

    /// 有門票等著收就收掉。
    func collectIfDue() {
        if any("museum-collect").exists { tapAway("museum-collect") }
    }

    // MARK: 記一筆、對帳

    func openEntry() {
        tap("entryButton", opens: "entrySave")
    }

    /// 記一筆的視窗已經開著：打金額、選分類。
    func fillEntry(_ keys: String, category: String) {
        for key in keys { app.buttons["key_\(key)"].tap() }
        app.buttons["category_\(category)"].tap()
    }

    func saveEntry() {
        tapAway("entrySave")
        XCTAssertTrue(menuButton.waitForExistence(timeout: patience), "記好要回到主畫面")
    }

    /// 從選單打開對帳，填餘額、完成，停在結果。
    func reconcile(_ balance: String) {
        openMenu("對帳")
        let field = app.textFields["reconcileBalance"]
        XCTAssertTrue(field.waitForExistence(timeout: patience))
        field.tap()
        field.typeText(balance)
        tap("reconcileDone", opens: "reconcileResultTitle")
    }
}

extension XCUIApplication {
    /// 系統的返回鍵。摺疊機放在右邊那一條，不在導覽列裡，所以先照名字找。
    var backButton: XCUIElement {
        let named = buttons["BackButton"].firstMatch
        return named.exists ? named : navigationBars.buttons.firstMatch
    }
}
