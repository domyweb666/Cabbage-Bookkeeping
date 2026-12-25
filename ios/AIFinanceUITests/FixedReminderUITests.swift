import XCTest

/// 固定支出「到期前提醒」的畫面測試，截圖 432 起（420–431 水族館用掉了）。
/// 通知用假的（DemoReminderCenter），不會跳系統的詢問視窗；通知真的有沒有來要靠真機。
/// 啟動參數：`-fullVersion` 是買過的；`-reminderDemo denied` 是使用者把通知關了。
final class FixedReminderUITests: XCTestCase {
    private var app: XCUIApplication!

    override func setUp() {
        continueAfterFailure = false
        app = XCUIApplication()
        app.launchArguments = [
            "-memoryStore", "-slowToast", "-today", "2026-11-25", "-noAutoEntry", "-demo", "planned",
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

    private var toggle: XCUIElement { app.switches["fixedReminder"].firstMatch }

    private var isOn: Bool { (toggle.value as? String) == "1" }

    /// 從主畫面打開固定支出的清單。
    private func openList() {
        let menu = app.buttons["menuButton"]
        XCTAssertTrue(menu.waitForExistence(timeout: 60))
        let item = app.buttons["menu_固定支出"]
        for _ in 0..<3 {
            menu.tap()
            if item.waitForExistence(timeout: 5) { break }
        }
        // 選單滑出來要一點時間，慢的機器會按不到。
        for _ in 0..<10 where !item.isHittable { Thread.sleep(forTimeInterval: 0.5) }
        // 字很大時選單一頁放不下，下面幾項要捲上來才點得到。
        let list = any("sideMenu")
        for _ in 0..<4 where !item.isHittable && list.exists { list.swipeUp(velocity: .slow) }
        item.tapMenuRow()
        XCTAssertTrue(app.buttons["fixedAdd"].waitForExistence(timeout: 30))
    }

    /// 打開「健身房」（每月 28 號）的編輯頁，捲到看得到提醒的開關。
    private func openGym(_ extra: [String] = []) {
        app.launchArguments += extra
        app.launch()
        openList()
        reopenGym()
    }

    private func reopenGym() {
        let row = app.buttons["fixed_健身房"]
        XCTAssertTrue(row.waitForExistence(timeout: 30))
        row.tap()
        XCTAssertTrue(app.textFields["fixedAmount"].waitForExistence(timeout: 30))
        XCTAssertTrue(toggle.waitForExistence(timeout: 30), "編輯頁要有到期前提醒的開關")
        for _ in 0..<6 where !toggle.isHittable { app.swipeUp(velocity: .slow) }
    }

    /// 按存，等編輯頁收掉。
    private func saveAndClose() {
        let save = app.buttons["fixedSave"]
        save.tap()
        let gone = XCTNSPredicateExpectation(predicate: NSPredicate(format: "exists == false"), object: save)
        XCTAssertEqual(XCTWaiter.wait(for: [gone], timeout: 30), .completed, "存了編輯頁要收掉")
        Thread.sleep(forTimeInterval: 1)
    }

    /// 點開關。開關在那一列的右邊；點了沒反應（也沒跳付費頁）就改點整列。
    private func flip() {
        let before = toggle.value as? String
        toggle.coordinate(withNormalizedOffset: CGVector(dx: 0.92, dy: 0.5)).tap()
        for _ in 0..<6 {
            if (toggle.value as? String) != before || app.buttons["fullClose"].exists { return }
            Thread.sleep(forTimeInterval: 0.5)
        }
        toggle.tap()
    }

    private func waitUntilOn() {
        for _ in 0..<40 where !isOn { Thread.sleep(forTimeInterval: 0.5) }
        XCTAssertTrue(isOn, "開關要是開的")
    }

    /// 買過的人：打開、選前三天、存，再進來還在。
    func testOwnerTurnsOnAndItStays() {
        openGym(["-fullVersion"])
        XCTAssertFalse(isOn, "舊的固定支出預設是關的")
        XCTAssertFalse(any("fixedReminderNote").exists)
        flip()
        waitUntilOn()
        XCTAssertFalse(app.buttons["fullClose"].exists, "買過的人不會看到付費頁")
        XCTAssertTrue(any("fixedReminderNote").waitForExistence(timeout: 10))
        XCTAssertEqual(any("fixedReminderNote").label, "那天早上 9 點通知。")
        let oneDay = app.buttons["前一天"]
        let threeDays = app.buttons["前三天"]
        XCTAssertTrue(oneDay.waitForExistence(timeout: 10))
        XCTAssertTrue(oneDay.isSelected, "預設前一天")
        shot("432-固定支出-提醒開著")
        threeDays.tap()
        XCTAssertTrue(threeDays.isSelected)
        saveAndClose()

        reopenGym()
        waitUntilOn()
        XCTAssertTrue(app.buttons["前三天"].waitForExistence(timeout: 10))
        XCTAssertTrue(app.buttons["前三天"].isSelected, "存過的選擇要留著")
        shot("433-固定支出-提醒前三天")

        // 關掉再存，就真的關了。
        flip()
        for _ in 0..<20 where isOn { Thread.sleep(forTimeInterval: 0.5) }
        XCTAssertFalse(isOn)
        XCTAssertFalse(app.buttons["前三天"].exists)
        saveAndClose()
        reopenGym()
        XCTAssertFalse(isOn)
    }

    /// 沒買的人：看得到開關，一點就到付費頁；先不用就回來、沒開；買好自己接著打開。
    func testFreeUserSeesOfferThenBuys() {
        openGym()
        XCTAssertFalse(isOn)
        shot("434-固定支出-提醒還沒買")
        flip()
        let close = app.buttons["fullClose"]
        XCTAssertTrue(close.waitForExistence(timeout: 30), "沒買點開關要到付費頁")
        XCTAssertEqual(any("fullReason").label, "到期前提醒要完整版。")
        shot("435-付費頁-從提醒來")
        close.tap()
        XCTAssertTrue(app.buttons["fixedSave"].waitForExistence(timeout: 30))
        Thread.sleep(forTimeInterval: 1)
        XCTAssertFalse(isOn, "沒買就不會打開")

        flip()
        let buy = app.buttons["fullBuy"]
        XCTAssertTrue(buy.waitForExistence(timeout: 30))
        for _ in 0..<40 where !buy.label.contains("示範價") { Thread.sleep(forTimeInterval: 0.5) }
        buy.tap()
        waitUntilOn()
        XCTAssertFalse(app.buttons["fullBuy"].exists, "買好付費頁自己關")
        XCTAssertTrue(app.buttons["前一天"].waitForExistence(timeout: 10))
        shot("436-固定支出-買好接著打開")
    }

    /// 通知被關掉：開關下面寫一句話，給去設定的按鈕。
    func testDeniedShowsWayToSettings() {
        openGym(["-fullVersion", "-reminderDemo", "denied"])
        flip()
        waitUntilOn()
        XCTAssertTrue(any("fixedReminderDenied").waitForExistence(timeout: 10))
        XCTAssertEqual(any("fixedReminderDenied").label, "通知沒開，提醒發不出來。")
        XCTAssertEqual(app.buttons["fixedReminderSettings"].label, "去設定打開")
        XCTAssertFalse(any("fixedReminderNote").exists)
        shot("437-固定支出-通知沒開")
    }

    func testReminderInDark() {
        openGym(["-fullVersion", "-forceDark"])
        flip()
        waitUntilOn()
        shot("438-深色-固定支出-提醒開著")
    }

    func testReminderInLargeText() {
        openGym([
            "-fullVersion", "-reminderDemo", "denied",
            "-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityL",
        ])
        flip()
        waitUntilOn()
        let settings = app.buttons["fixedReminderSettings"]
        XCTAssertTrue(settings.waitForExistence(timeout: 10))
        for _ in 0..<4 where !settings.isHittable { app.swipeUp(velocity: .slow) }
        shot("439-大字-固定支出-通知沒開")
    }
}
