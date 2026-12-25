import XCTest

/// 分帳的畫面測試（截圖從 500 起，帳本上那一條是 662、663）。用 -sharedDemo 的假資料：「家用」這本小美記了 320、自己記了 85，
/// 平分之後自己要給小美 117。不連 iCloud；兩支手機的結清有沒有對上要靠真機。
/// 分帳要完整版：`-fullVersion` 是買過的，沒帶會先到付費頁（假商店，不連 Apple）。
/// `-sharedDemoGuest bought／free`：自己是被邀請的，帳本是小美開的，值是小美買了沒。小美買了，自己沒買也能進。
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
        XCTAssertTrue(app.ledgerTab.waitForExistence(timeout: 60))
        app.open("設定")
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

    /// 換到「家用」，停在帳本。
    private func openLedgerPage(_ extra: [String] = []) {
        app.launchArguments += extra
        app.launch()
        let chip = any("ledgerChip")
        XCTAssertTrue(chip.waitForExistence(timeout: 60))
        XCTAssertFalse(any("ledgerSplit").exists, "我的帳本沒有共用，沒有分帳那一條")
        chip.tap()
        let row = any("ledgerRow_家用")
        XCTAssertTrue(row.waitForExistence(timeout: 30))
        row.tap()
        XCTAssertTrue(any("ledgerSplit").waitForExistence(timeout: 30), "共用帳本的總額卡上面有分帳那一條")
    }

    /// 帳本上那一條寫誰要給誰，點了進分帳；結清之後那一條不見。
    func testLedgerSplitBar() {
        openLedgerPage(["-fullVersion"])
        let bar = any("ledgerSplit")
        XCTAssertEqual(bar.label, "分帳，你要給小美 117 元")
        XCTAssertLessThan(bar.frame.maxY, any("monthTotal").frame.minY, "在總額卡上面")
        shot("662-帳本-分帳那一條")

        bar.tap()
        XCTAssertTrue(any("splitHeadline").waitForExistence(timeout: 30))
        XCTAssertEqual(any("splitHeadline").label, "你要給小美 117 元")
        app.buttons["splitSettle"].tap()
        let confirm = app.alerts.buttons["結清"]
        XCTAssertTrue(confirm.waitForExistence(timeout: 30))
        confirm.tap()
        XCTAssertTrue(app.buttons["splitUndo"].waitForExistence(timeout: 30), "結清了，分帳這一頁還開著")
        app.buttons["splitClose"].tap()
        XCTAssertTrue(bar.waitForNonExistence(timeout: 30), "都結清了就沒有那一條")
    }

    /// 沒買：那一條只寫分帳，不寫金額，點了先到付費頁。
    func testLedgerSplitBarNeedsFullVersion() {
        openLedgerPage()
        XCTAssertEqual(any("ledgerSplit").label, "分帳")
        shot("663-帳本-分帳那一條-沒買")
        any("ledgerSplit").tap()
        let reason = any("fullReason")
        XCTAssertTrue(reason.waitForExistence(timeout: 30))
        XCTAssertEqual(reason.label, "分帳要完整版。")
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

    /// 被邀請的人自己沒買，開這本帳的人買了：直接進分帳，不出付費頁。
    func testGuestEntersWhenOwnerBought() {
        openSharedLedger(["-sharedDemoGuest", "bought"]).tap()
        let headline = any("splitHeadline")
        XCTAssertTrue(headline.waitForExistence(timeout: 30))
        XCTAssertEqual(headline.label, "你要給小美 117 元")
        XCTAssertFalse(any("fullReason").exists, "開這本帳的人買了，不出付費頁")
        shot("506-分帳-主人買了成員直接進")
    }

    /// 被邀請的人和開這本帳的人都沒買：出付費頁，上面那句說開這本帳的人買了大家都能用；按先不用沒有進去。
    func testGuestSeesWhoCanBuyWhenNobodyBought() {
        openSharedLedger(["-sharedDemoGuest", "free"]).tap()
        let reason = any("fullReason")
        XCTAssertTrue(reason.waitForExistence(timeout: 30))
        XCTAssertEqual(reason.label, "分帳要完整版。開這本帳的人買了，大家都能用。")
        XCTAssertFalse(any("splitHeadline").exists)
        shot("507-分帳-成員和主人都沒買")
        app.buttons["fullClose"].tap()
        XCTAssertTrue(app.buttons["splitEntry"].waitForExistence(timeout: 30))
        XCTAssertFalse(any("splitHeadline").exists, "都沒買就不會進去")
    }

    /// 開這本帳的人沒買，被邀請的人自己買：付費頁自己關，接著進分帳。
    func testGuestCanBuyOnTheirOwn() {
        openSharedLedger(["-sharedDemoGuest", "free"]).tap()
        let buy = app.buttons["fullBuy"]
        XCTAssertTrue(buy.waitForExistence(timeout: 30))
        for _ in 0..<40 where !buy.isEnabled { Thread.sleep(forTimeInterval: 0.5) }
        buy.tap()
        let headline = any("splitHeadline")
        XCTAssertTrue(headline.waitForExistence(timeout: 30))
        XCTAssertEqual(headline.label, "你要給小美 117 元")
        shot("508-分帳-成員自己買了進去")
    }
}
