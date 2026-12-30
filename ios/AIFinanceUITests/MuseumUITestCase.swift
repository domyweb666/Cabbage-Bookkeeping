import XCTest

/// 經營水族館畫面測試共用的小工具。Museum 開頭的兩個、TankThemeTests、RootTabsTests 都從這裡來，這個類別自己沒有測試。
/// 資料用 -museumDemo 的幾種樣子（start、mid、rich、veteran、upgrade），日子由假資料決定，所以不帶 -today。-museumStill 讓立體的館停住。
class MuseumUITestCase: XCTestCase {
    var app: XCUIApplication!

    /// 慢的機器很常見，等東西一律給這麼久。
    let patience: TimeInterval = 60

    override func setUp() {
        continueAfterFailure = false
        app = XCUIApplication()
    }

    // MARK: 打開

    /// 打開 app，等 landmark 出來。一打開就在館。同一個測試可以叫好幾次，每次都從頭開始。
    /// 開場的卡和舊玩家說明，畫面測試要帶 -museumIntro 才會出來（MuseumView.showsIntro），平常不出。
    /// 帶了的話它會蓋住館，底下可能讀不到，所以看到信上那顆按鈕也算打開了。
    /// pastIntro：帶了 -museumIntro 又要測館裡的東西，就把信（或說明）按掉再回來。沒帶 -museumIntro 時這個沒有作用。
    func launch(
        _ demo: String, extra: [String] = [], landmark: String = "museum-tickets", pastIntro: Bool = false
    ) {
        app.launchArguments = [
            "-memoryStore", "-noAutoEntry", "-museumStill",
            "-AppleLanguages", "(zh-Hant)", "-AppleLocale", "zh_TW",
            "-museumDemo", demo,
        ] + extra
        app.launch()
        let isOpen = poll(patience) { any(landmark).exists || introButton.exists }
        XCTAssertTrue(isOpen, "\(demo) 打開後要有 \(landmark)")
        if pastIntro, extra.contains("-museumIntro") { putLetterAway() }
    }

    /// 信上的「開始布置」或舊玩家說明的「知道了」。照字找，不管它的 id 叫什麼。
    var introButton: XCUIElement {
        app.buttons.matching(NSPredicate(format: "label IN %@", ["開始布置", "知道了"])).firstMatch
    }

    /// 有信或舊玩家說明就按掉，等館露出來。沒有就不動。信會晚一點才升起來，所以先等 seconds 秒。
    func putLetterAway(within seconds: TimeInterval = 20) {
        guard poll(seconds, { introButton.exists }) else { return }
        for _ in 0..<3 {
            if introButton.exists { introButton.tap() }
            if poll(20, { !introButton.exists }) { break }
        }
        XCTAssertFalse(introButton.exists, "按了之後信要收掉")
        XCTAssertTrue(any("museum-tickets").waitForExistence(timeout: patience), "信收掉之後要看得到館")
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

    // MARK: 手上的材料

    /// 館上面那一條，每種材料一格。
    private func materialID(_ material: String) -> String {
        let kinds = ["海藻": "food", "礁石": "ride", "珊瑚": "fun", "貝殼": "shop", "自選材料": "any"]
        guard let kind = kinds[material] else {
            XCTFail("沒有「\(material)」這種材料")
            return ""
        }
        return "museum-mat-\(kind)"
    }

    /// 到館裡讀手上有幾份。
    func held(_ material: String) throws -> Int {
        enterMuseum()
        return try readNumber(materialID(material))
    }

    func expectHeld(_ material: String, _ count: Int, _ why: String) {
        enterMuseum()
        expect(materialID(material), count, why)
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

    /// 慢慢往下捲到點得到為止。從這個高度拖，視窗只開一半時拖得到視窗裡面，帳本也不會拖到最下面的分頁列。
    @discardableResult
    func reach(_ element: XCUIElement, _ name: String) -> XCUIElement {
        // 只在最下面露出一條邊也算點得到，可是按下去會落空，再多捲一點；已經到底捲不動就算了。
        var extra = 2
        for _ in 0..<60 {
            if element.exists, element.isHittable {
                if extra == 0 || element.frame.maxY < app.frame.maxY - 40 { return element }
                extra -= 1
            }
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

    // 走哪條路在 Nav.swift。

    /// 回到帳本分頁。
    func backToHome() { app.goLedger() }

    /// 去某一頁（分析、設定、對帳…）。
    func openMenu(_ title: String) { app.open(title) }

    /// 到館。已經在館就不動。
    func enterMuseum() { app.goMuseum() }

    /// 點一個缸位，等視窗出來。
    func openSite(_ id: String, _ landmark: String) {
        tap(id, opens: landmark)
    }

    /// 換到第幾館（0 是淺海館），等那一館的缸位出來。那一館要已經開了。
    func goHall(_ index: Int) {
        let first = "museum-site-\(index * 6)"
        guard !any(first).exists else { return }
        // 開到四、五館時那一排要捲，遠的那一顆被「收藏」蓋住，直接點會點到收藏。一館一館走過去，隔壁那一顆都看得到。
        let now = (0..<5).first { any("museum-site-\($0 * 6)").exists } ?? index
        for next in stride(from: now, to: index, by: index > now ? 1 : -1).dropFirst() {
            tap("museum-hall-\(next)", opens: "museum-site-\(next * 6)")
        }
        tap("museum-hall-\(index)", opens: first)
    }

    /// 現在這一館裡一個空的缸（還沒修的缸位），回傳它的 id。
    func brokenSite() -> String { site("空的缸") }

    /// 點資源列上的材料，打開換材料的視窗。
    func openSwap() {
        tap("museum-mat-food", opens: "museum-swap-close")
    }

    /// 修缸的視窗已經開著：選一種。kind 是 food、ride、fun、shop。
    func pickTank(_ kind: String) {
        let id = "museum-build-\(kind)"
        // 剛剛往下捲去按「補」的話，缸的種類已經捲到標題後面，先捲回來。
        for _ in 0..<10 {
            let button = any(id)
            guard button.exists, !button.isHittable, button.frame.midY < app.frame.height * 0.55 else { break }
            let from = app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.62))
            let to = app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.8))
            from.press(forDuration: 0.05, thenDragTo: to, withVelocity: .slow, thenHoldForDuration: 0.1)
        }
        reach(id)
        tap(id) { any(id).isSelected }
    }

    /// 修缸的視窗已經開著：選一種、修下去，等視窗換成那一缸。材料要用自選材料補的話，先自己按「museum-build-fill」。
    func build(_ kind: String) {
        pickTank(kind)
        tap("museum-build-go", opens: "museum-tank-close")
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
        pickCategory(category)
    }

    /// 選分類。分類一頁兩排八格，排在後面的要往右翻頁才點得到。
    func pickCategory(_ name: String) {
        let cell = app.buttons["category_\(name)"]
        XCTAssertTrue(cell.waitForExistence(timeout: patience), "記一筆要有「\(name)」")
        let card = any("categoryPager")
        for _ in 0..<8 where card.exists && !cell.isHittable {
            let from = card.coordinate(withNormalizedOffset: CGVector(dx: 0.8, dy: 0.4))
            let to = card.coordinate(withNormalizedOffset: CGVector(dx: 0.2, dy: 0.4))
            from.press(forDuration: 0.05, thenDragTo: to, withVelocity: .slow, thenHoldForDuration: 0.1)
        }
        cell.tap()
    }

    /// 記下，等視窗收掉。留在原本那一頁。
    func saveEntry() {
        tapAway("entrySave")
    }

    /// 從設定頁打開對帳，填餘額、完成，停在結果。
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
