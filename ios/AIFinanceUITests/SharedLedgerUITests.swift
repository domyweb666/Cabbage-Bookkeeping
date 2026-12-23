import XCTest

/// 共用帳本的畫面測試（截圖從 300 起）。用 -sharedDemo 的假資料，不連 iCloud；
/// 真的兩支手機同步要靠真機。
final class SharedLedgerUITests: XCTestCase {
    private var app: XCUIApplication!

    override func setUp() {
        continueAfterFailure = false
        app = XCUIApplication()
        app.launchArguments = [
            "-memoryStore", "-slowToast", "-today", "2026-12-22", "-noAutoEntry",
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

    private func openLedgers() {
        let menu = app.buttons["menuButton"]
        XCTAssertTrue(menu.waitForExistence(timeout: 60))
        let settings = app.buttons["menu_設定"]
        for _ in 0..<3 {
            menu.tap()
            if settings.waitForExistence(timeout: 5) { break }
        }
        // 選單滑出來要一點時間，慢的機器會按不到。
        for _ in 0..<20 where !settings.isHittable { Thread.sleep(forTimeInterval: 0.5) }
        settings.tapMenuRow()
        let row = app.buttons["ledgersRow"]
        XCTAssertTrue(row.waitForExistence(timeout: 30))
        row.tap()
        XCTAssertTrue(app.buttons["ledgerAdd"].waitForExistence(timeout: 30))
    }

    private func any(_ id: String) -> XCUIElement {
        app.descendants(matching: .any)[id].firstMatch
    }

    private func text(_ fragment: String) -> XCUIElement {
        app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS %@", fragment)).firstMatch
    }

    func testSharedLedger() {
        app.launchArguments.append("-sharedDemo")
        app.launch()
        openLedgers()
        let home = any("ledgerRow_家用")
        XCTAssertTrue(home.waitForExistence(timeout: 30))
        XCTAssertTrue(home.label.contains("和小美一起記"), "帳本那一列要寫和誰")
        XCTAssertFalse(app.buttons["ledgerShare_我的帳本"].exists, "我的帳本不能共用")
        shot("300-帳本-共用")

        app.buttons["ledgerShare_家用"].tap()
        XCTAssertTrue(app.buttons["sharedInvite"].waitForExistence(timeout: 30))
        XCTAssertTrue(text("小美").exists)
        XCTAssertTrue(text("還沒加入").exists)
        shot("301-一起記的人")
        app.buttons["sharedClose"].tap()

        // 換到這本，明細上別人記的寫是誰，自己記的不寫。
        XCTAssertTrue(home.waitForExistence(timeout: 30))
        home.tap()
        for _ in 0..<3 where !app.buttons["menuButton"].isHittable {
            app.navigationBars.buttons.firstMatch.tap()
            _ = app.buttons["menuButton"].waitForExistence(timeout: 3)
        }
        XCTAssertTrue(text("全聯").waitForExistence(timeout: 30))
        XCTAssertTrue(text("小美記的").exists)
        XCTAssertFalse(text("多米記的").exists)
        shot("302-明細-誰記的")
    }

    /// 主人停止一起記：自己手機上的帳還在。
    func testStopSharingKeepsMyCopy() {
        app.launchArguments.append("-sharedDemo")
        app.launch()
        openLedgers()
        app.buttons["ledgerShare_家用"].tap()
        let leave = app.buttons["sharedLeave"]
        XCTAssertTrue(leave.waitForExistence(timeout: 30))
        leave.tap()
        let confirm = app.alerts.buttons["不再一起記"]
        XCTAssertTrue(confirm.waitForExistence(timeout: 30))
        shot("303-不再一起記")
        confirm.tap()
        let home = any("ledgerRow_家用")
        XCTAssertTrue(home.waitForExistence(timeout: 30))
        XCTAssertFalse(home.label.contains("一起記"))
    }

    /// 還沒開放的版本：畫面上看不到共用。
    func testHiddenUntilOffered() {
        app.launch()
        openLedgers()
        app.buttons["ledgerAdd"].tap()
        let name = app.textFields["ledgerName"]
        XCTAssertTrue(name.waitForExistence(timeout: 30))
        name.tap()
        name.typeText("Trip")
        app.buttons["建立帳本"].firstMatch.tap()
        XCTAssertTrue(any("ledgerRow_Trip").waitForExistence(timeout: 30))
        XCTAssertFalse(app.buttons["ledgerShare_Trip"].exists)
    }
}
