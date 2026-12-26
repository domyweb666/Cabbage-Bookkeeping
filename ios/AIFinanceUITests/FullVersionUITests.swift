import XCTest

/// 完整版（一次買斷）的畫面測試，截圖從 360 起。用假商店，不連 Apple；
/// 真的付款、退款要靠 TestFlight 真機。
/// 啟動參數：`-fullVersion` 一打開就是買過的；`-storeDemo offline／pending／failed／blocked／restorable／revoked`。
final class FullVersionUITests: XCTestCase {
    private var app: XCUIApplication!

    override func setUp() {
        continueAfterFailure = false
        app = XCUIApplication()
        app.launchArguments = [
            "-memoryStore", "-slowToast", "-today", "2026-12-23", "-noAutoEntry", "-sharedDemo",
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

    private func text(_ fragment: String) -> XCUIElement {
        app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS %@", fragment)).firstMatch
    }

    private func openSettings(_ extra: [String] = []) {
        app.launchArguments += extra
        app.launch()
        reopenSettings()
    }

    /// 從主畫面打開設定頁。
    private func reopenSettings() {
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
        XCTAssertTrue(app.buttons["ledgersRow"].waitForExistence(timeout: 30))
    }

    private func scrollTo(_ element: XCUIElement) {
        for _ in 0..<8 where !element.isHittable { app.swipeUp(velocity: .slow) }
        XCTAssertTrue(element.isHittable)
    }

    /// 從設定頁打開付費頁。
    private func openOffer(_ extra: [String] = []) {
        openSettings(extra)
        let row = app.buttons["fullVersionRow"]
        scrollTo(row)
        row.tap()
        XCTAssertTrue(app.buttons["fullClose"].waitForExistence(timeout: 30))
    }

    /// 購買鈕讀到價格的樣子。
    private var buyLabel: String { "購買　$示範價" }

    /// 等購買鈕讀到價格。
    private func waitForPrice() -> XCUIElement {
        let buy = app.buttons["fullBuy"]
        XCTAssertTrue(buy.waitForExistence(timeout: 30))
        for _ in 0..<40 where buy.label != buyLabel { Thread.sleep(forTimeInterval: 0.5) }
        XCTAssertEqual(buy.label, buyLabel)
        return buy
    }

    /// 新增一本還沒共用的，打開它的「一起記」。
    private func openNewLedgerSharing(_ extra: [String] = []) {
        openSettings(extra)
        app.buttons["ledgersRow"].tap()
        let add = app.buttons["ledgerAdd"]
        XCTAssertTrue(add.waitForExistence(timeout: 30))
        add.tap()
        let name = app.textFields["ledgerName"]
        XCTAssertTrue(name.waitForExistence(timeout: 30))
        name.tap()
        name.typeText("Trip")
        app.buttons["建立帳本"].firstMatch.tap()
        let share = app.buttons["ledgerShare_Trip"]
        XCTAssertTrue(share.waitForExistence(timeout: 30))
        share.tap()
        XCTAssertTrue(app.buttons["sharedInvite"].waitForExistence(timeout: 30))
    }

    /// 從設定頁打開「家用」（假資料裡自己開的共用帳本）的一起記。
    private func openSharedLedger() {
        app.buttons["ledgersRow"].tap()
        let share = app.buttons["ledgerShare_家用"]
        XCTAssertTrue(share.waitForExistence(timeout: 30))
        share.tap()
        XCTAssertTrue(app.buttons["sharedInvite"].waitForExistence(timeout: 30))
    }

    // MARK: - 自己開共用帳本

    /// 沒買按邀請會到付費頁；買好付費頁自己關，直接接著邀請。
    /// 測試沒有 iCloud，接著邀請會跳「沒有成功」，看到它就知道有接下去。
    func testBuyThenInviteContinues() {
        openNewLedgerSharing()
        XCTAssertTrue(any("sharedFullNote").exists, "按之前就要寫要完整版")
        shot("360-一起記-還沒買")
        app.buttons["sharedInvite"].tap()
        let buy = waitForPrice()
        XCTAssertEqual(any("fullReason").label, "開共用帳本要完整版。")
        shot("361-付費頁-從邀請來")
        buy.tap()
        XCTAssertTrue(app.alerts["沒有成功"].waitForExistence(timeout: 30), "買好要直接接著邀請")
        XCTAssertFalse(app.buttons["fullBuy"].exists)
        app.alerts.buttons["好"].tap()
        XCTAssertFalse(any("sharedFullNote").exists, "買了就不用再提")
    }

    /// 按「先不用」回到原本的地方，不會自己邀請。
    func testNotNowGoesBack() {
        openNewLedgerSharing()
        app.buttons["sharedInvite"].tap()
        let close = app.buttons["fullClose"]
        XCTAssertTrue(close.waitForExistence(timeout: 30))
        XCTAssertEqual(close.label, "先不用")
        close.tap()
        XCTAssertTrue(any("sharedFullNote").waitForExistence(timeout: 30))
        XCTAssertFalse(app.alerts.firstMatch.waitForExistence(timeout: 3))
    }

    /// 買過的人不會看到付費頁。
    func testOwnerInvitesDirectly() {
        openNewLedgerSharing(["-fullVersion"])
        XCTAssertFalse(any("sharedFullNote").exists)
        app.buttons["sharedInvite"].tap()
        XCTAssertTrue(app.alerts["沒有成功"].waitForExistence(timeout: 30))
        XCTAssertFalse(app.buttons["fullBuy"].exists)
    }

    /// 退款之後：已經開的那本照常管得了人，不用再買；要開新的才會到付費頁。設定不再寫已購買。
    func testRevokedKeepsSharedLedgerButLocksNewOnes() {
        openSettings(["-storeDemo", "revoked"])
        let full = app.buttons["fullVersionRow"]
        scrollTo(full)
        XCTAssertFalse(full.label.contains("已購買"))
        for _ in 0..<8 where !app.buttons["ledgersRow"].isHittable { app.swipeDown(velocity: .slow) }
        openSharedLedger()
        XCTAssertFalse(any("sharedFullNote").exists, "已經共用的不用提完整版")
        app.buttons["sharedInvite"].tap()
        XCTAssertTrue(app.alerts["沒有成功"].waitForExistence(timeout: 30), "已經開的照樣邀得了人")
        XCTAssertFalse(app.buttons["fullBuy"].exists)
        app.alerts.buttons["好"].tap()
        shot("371-一起記-退款後")
        app.terminate()

        openNewLedgerSharing()
        XCTAssertTrue(any("sharedFullNote").exists, "退款後不能再開新的")
        app.buttons["sharedInvite"].tap()
        XCTAssertTrue(app.buttons["fullBuy"].waitForExistence(timeout: 30))
    }

    // MARK: - 付費頁

    func testBuyFromSettings() {
        openOffer()
        let buy = waitForPrice()
        XCTAssertEqual(any("fullHeadline").label, "付一次，之後都能用。")
        for name in ["自己開共用帳本", "分帳", "掃發票", "到期前提醒", "同時存好幾筆錢",
                     "旅行帳本", "夜光魚缸", "長期趨勢", "年度回顧"] {
            XCTAssertTrue(text(name).exists, "付費頁少列了「\(name)」")
        }
        XCTAssertFalse(any("fullReason").exists, "從設定來的不用說為什麼")
        XCTAssertTrue(app.buttons["fullRestore"].exists)
        shot("362-付費頁-從設定來")
        buy.tap()
        XCTAssertTrue(text("你已經有完整版了").waitForExistence(timeout: 30))
        XCTAssertFalse(app.buttons["fullBuy"].exists)
        XCTAssertEqual(app.buttons["fullClose"].label, "關閉")
        shot("363-付費頁-買好了")
        app.buttons["fullClose"].tap()
        XCTAssertTrue(text("已購買").waitForExistence(timeout: 30))
        shot("364-設定-已購買")
    }

    /// 還沒有公開網址：條款先不放，隱私權政策開 App 裡的說明。有網址後這幾行要改。
    func testLinks() {
        openOffer()
        _ = waitForPrice()
        XCTAssertFalse(any("fullTerms").exists)
        let privacy = app.buttons["fullPrivacy"]
        scrollTo(privacy)
        privacy.tap()
        XCTAssertTrue(text("付款由 Apple 處理").waitForExistence(timeout: 30))
    }

    /// 讀不到價格：不轉圈，按鈕變成再試一次，不會跳付款。
    func testNoPriceOffersRetry() {
        openOffer(["-storeDemo", "offline"])
        XCTAssertTrue(text("現在讀不到價格").waitForExistence(timeout: 30))
        XCTAssertEqual(app.buttons["fullBuy"].label, "再試一次")
        shot("365-付費頁-讀不到價格")
    }

    func testPendingSaysNotCharged() {
        openOffer(["-storeDemo", "pending"])
        waitForPrice().tap()
        XCTAssertTrue(text("等家長同意").waitForExistence(timeout: 30))
        XCTAssertTrue(app.buttons["fullBuy"].exists, "還沒同意不能算買了")
        shot("366-付費頁-等家長同意")
    }

    func testFailedAndBlockedAreExplained() {
        openOffer(["-storeDemo", "failed"])
        waitForPrice().tap()
        XCTAssertTrue(text("沒有完成購買").waitForExistence(timeout: 30))
        shot("367-付費頁-沒買成")
        app.terminate()
        app.launchArguments.removeLast(2)
        openOffer(["-storeDemo", "blocked"])
        waitForPrice().tap()
        XCTAssertTrue(text("關掉了 App 內購買").waitForExistence(timeout: 30))
    }

    /// 設定頁的恢復購買：找得到、找不到都有一句話。
    func testRestoreFromSettings() {
        openSettings(["-storeDemo", "restorable"])
        let row = app.buttons["restoreRow"]
        scrollTo(row)
        row.tap()
        XCTAssertTrue(app.alerts["已恢復你的購買"].waitForExistence(timeout: 30))
        app.alerts.buttons["好"].tap()
        XCTAssertTrue(text("已購買").waitForExistence(timeout: 30))
        app.terminate()

        app.launchArguments.removeLast(2)
        openSettings()
        scrollTo(row)
        row.tap()
        XCTAssertTrue(text("沒有找到購買紀錄").waitForExistence(timeout: 30))
        shot("368-恢復購買-沒找到")
    }

    /// 付費頁上的恢復購買：找到就變成買好的樣子。
    func testRestoreFromOffer() {
        openOffer(["-storeDemo", "restorable"])
        _ = waitForPrice()
        let restore = app.buttons["fullRestore"]
        scrollTo(restore)
        restore.tap()
        XCTAssertTrue(text("你已經有完整版了").waitForExistence(timeout: 30))
        XCTAssertFalse(app.buttons["fullBuy"].exists)
        XCTAssertTrue(text("已恢復你的購買").exists)
        shot("369-付費頁-恢復好了")
    }

    func testOfferDarkAndLargeText() {
        openOffer(["-forceDark", "-storeDemo", "failed", "-UIPreferredContentSizeCategoryName",
                   "UICTContentSizeCategoryAccessibilityL"])
        let buy = waitForPrice()
        scrollTo(buy)
        buy.tap()
        XCTAssertTrue(any("fullMessage").waitForExistence(timeout: 30))
        scrollTo(buy)
        shot("370-付費頁-深色大字")
    }
}
