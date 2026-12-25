import XCTest

/// 今天還沒記帳時的飼料卡（多米 2026-12-22）。揭曉、換缸在 AquariumPlayedTests，那邊有昨天的飼料。
/// 截圖編號 249。不放示範資料，一筆帳都沒有。
final class AquariumNightTests: XCTestCase {
    private var app: XCUIApplication!

    override func setUp() {
        continueAfterFailure = false
        app = XCUIApplication()
        app.launchArguments = [
            "-oldAquarium",
            "-memoryStore", "-slowToast", "-today", "2026-11-25",
            "-AppleLanguages", "(zh-Hant)", "-AppleLocale", "zh_TW",
            "-noAutoEntry", "-aquarium",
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

    // MARK: - 這個檔自己的

    /// 今天沒花錢：按一下，今晚照樣有飼料。
    func testNoSpendingToday() {
        launch()
        openMenu("水族館")
        XCTAssertTrue(wait("aquariumFeed", contains: "今晚還沒有飼料"))
        XCTAssertFalse(any("waterNote").exists, "沒玩過舊水位的人不用看說明")
        settledShot("249-水族館-今晚還沒有飼料")
        app.buttons["nightNoSpending"].tap()
        XCTAssertTrue(wait("aquariumFeed", contains: "今晚的飼料放在"))
        XCTAssertTrue(disappears(app.buttons["nightNoSpending"]))
    }
}
