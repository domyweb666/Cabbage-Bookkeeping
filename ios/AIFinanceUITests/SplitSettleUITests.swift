import XCTest

/// 分帳的畫面測試（截圖從 500 起）。用 -sharedDemo 的假資料：「家用」這本小美記了 320、自己記了 85，
/// 平分之後自己要給小美 117。不連 iCloud；兩支手機的結清有沒有對上要靠真機。
/// 分帳要完整版：`-fullVersion` 是買過的，沒帶會先到付費頁（假商店，不連 Apple）。
final class SplitSettleUITests: XCTestCase {
    private var app: XCUIApplication!

    override func setUp() {
        continueAfterFailure = false
        app = XCUIApplication()
        app.launchArguments = [
            "-memoryStore", "-slowToast", "-today", "2026-12-25", "-noAutoEntry", "-sharedDemo",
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

    /// 打開「家用」的一起記，停在有「分帳」那一列的地方。
    private func openSharedLedger(_ extra: [String] = []) -> XCUIElement {
        app.launchArguments += extra
        app.launch()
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
        let share = app.buttons["ledgerShare_家用"]
        XCTAssertTrue(share.waitForExistence(timeout: 30))
        share.tap()
        let entry = app.buttons["splitEntry"]
        XCTAssertTrue(entry.waitForExistence(timeout: 30))
        for _ in 0..<4 where !entry.isHittable { app.swipeUp(velocity: .slow) }
        return entry
    }

    /// 買過的人打開分帳那一頁，等最上面那一句出來。
    private func openSplit(_ extra: [String] = []) -> XCUIElement {
        openSharedLedger(["-fullVersion"] + extra).tap()
        let headline = any("splitHeadline")
        XCTAssertTrue(headline.waitForExistence(timeout: 30))
        return headline
    }

    /// 算出誰給誰；按結清之後清空；收回之後又算回來。
    func testSplitSettleAndUndo() {
        let headline = openSplit()
        XCTAssertEqual(headline.label, "你要給小美 117 元")
        XCTAssertTrue(app.staticTexts["我 給 小美 117 元"].exists)
        XCTAssertTrue(app.staticTexts["算到 12/25，一共 2 筆、405 元"].exists)
        XCTAssertFalse(app.buttons["splitUndo"].exists, "還沒結清過，沒有東西可以收回")
        shot("500-分帳")

        app.buttons["splitSettle"].tap()
        let confirm = app.alerts.buttons["結清"]
        XCTAssertTrue(confirm.waitForExistence(timeout: 30))
        XCTAssertTrue(app.alerts.staticTexts["結清到 12/25？"].exists)
        shot("501-分帳-結清確認")
        confirm.tap()

        let undo = app.buttons["splitUndo"]
        XCTAssertTrue(undo.waitForExistence(timeout: 30))
        XCTAssertEqual(any("splitHeadline").label, "都結清了。之後記的會重新算。")
        XCTAssertFalse(app.buttons["splitSettle"].exists, "都結清了就沒有結清鈕")
        XCTAssertTrue(app.staticTexts["上次結清到 12/25"].exists)
        shot("502-分帳-都結清了")

        undo.tap()
        let back = app.alerts.buttons["收回"]
        XCTAssertTrue(back.waitForExistence(timeout: 30))
        back.tap()
        XCTAssertTrue(app.buttons["splitSettle"].waitForExistence(timeout: 30))
        XCTAssertEqual(any("splitHeadline").label, "你要給小美 117 元")
    }

    func testSplitDark() {
        let headline = openSplit(["-forceDark"])
        XCTAssertEqual(headline.label, "你要給小美 117 元")
        shot("503-分帳-深色")
    }

    func testSplitLargeText() {
        let headline = openSplit(["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityL"])
        XCTAssertEqual(headline.label, "你要給小美 117 元")
        XCTAssertTrue(app.buttons["splitSettle"].isHittable, "字放大之後結清鈕還是按得到")
        shot("504-分帳-大字")
    }

    /// 沒買：點分帳先到付費頁，上面寫為什麼；按先不用回原本那一頁，沒有進去。
    func testSplitNeedsFullVersion() {
        openSharedLedger().tap()
        let reason = any("fullReason")
        XCTAssertTrue(reason.waitForExistence(timeout: 30))
        XCTAssertEqual(reason.label, "分帳要完整版。")
        XCTAssertFalse(any("splitHeadline").exists)
        shot("505-分帳-沒買先到付費頁")
        app.buttons["fullClose"].tap()
        XCTAssertTrue(app.buttons["splitEntry"].waitForExistence(timeout: 30))
        XCTAssertFalse(any("splitHeadline").exists, "沒買就不會進去")
    }
}
