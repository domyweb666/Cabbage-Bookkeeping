import XCTest

/// 手錶記帳，手機這一邊：手錶送來的帳有沒有記進帳本、同一筆送兩次是不是只記一次。
/// 用 `-watchDemo` 假裝手錶送來三包（120 送了兩次、另外一筆 35），走的是真的收件和記帳那條路，只是不經過藍牙。
/// 手錶上的畫面、真的藍牙傳送，要有錶才驗得到。截圖從 560 起。
final class WatchEntryUITests: XCTestCase {
    private var app: XCUIApplication!

    override func setUp() {
        continueAfterFailure = false
        app = XCUIApplication()
        // 不固定今天：手錶的帳照「按下去的時間」算哪一天，示範的三包是現在送的，要落在這個月才看得到總額。
        app.launchArguments = [
            "-memoryStore", "-slowToast", "-noAutoEntry", "-watchDemo",
            "-AppleLanguages", "(zh-Hant)", "-AppleLocale", "zh_TW",
        ]
    }

    private func shot(_ name: String) {
        Thread.sleep(forTimeInterval: 1)
        let attachment = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }

    private func any(_ id: String) -> XCUIElement {
        app.descendants(matching: .any)[id].firstMatch
    }

    private func wait(_ id: String, contains fragment: String, timeout: TimeInterval = 30) -> Bool {
        let predicate = NSPredicate(format: "label CONTAINS %@", fragment)
        let expectation = XCTNSPredicateExpectation(predicate: predicate, object: any(id))
        return XCTWaiter.wait(for: [expectation], timeout: timeout) == .completed
    }

    /// 120 只算一次，加上 35，這個月支出是 155。記了兩次的話會是 275。
    func testWatchEntriesAreRecordedOnce() {
        app.launch()
        XCTAssertTrue(any("monthTotal").waitForExistence(timeout: 60))
        XCTAssertTrue(wait("monthTotal", contains: "NT$155"), "手錶送來的兩筆要記進帳本，重送的那一包不能再記一次")
        shot("560-手錶送來的帳")
    }

    /// 沒有手錶送東西來的時候，什麼都不會多記。
    func testNothingIsRecordedWithoutWatch() {
        app.launchArguments.removeAll { $0 == "-watchDemo" }
        app.launch()
        XCTAssertTrue(app.buttons["menuButton"].waitForExistence(timeout: 60))
        let empty = app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS %@", "還沒有紀錄"))
        XCTAssertTrue(empty.firstMatch.waitForExistence(timeout: 30))
    }
}
