import XCTest

/// 完整版（一次買斷）的畫面測試，截圖從 360 起。用假商店，不連 Apple；
/// 真的付款、恢復、退款要靠 TestFlight 真機。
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
        let menu = app.buttons["menuButton"]
        XCTAssertTrue(menu.waitForExistence(timeout: 60))
        let settings = app.buttons["menu_設定"]
        for _ in 0..<3 {
            menu.tap()
            if settings.waitForExistence(timeout: 5) { break }
        }
        // 選單滑出來要一點時間，慢的機器會按不到。
        for _ in 0..<20 where !settings.isHittable { Thread.sleep(forTimeInterval: 0.5) }
        settings.tap()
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

    /// 沒買按邀請會到付費頁；買完付費頁自己關，直接接著邀請。
    /// 測試沒有 iCloud，接著邀請會跳「沒有成功」，看到它就知道有接下去。
    func testBuyThenInviteContinues() {
        openNewLedgerSharing()
        XCTAssertTrue(any("sharedFullNote").exists, "按之前就要寫要完整版")
        shot("360-一起記-還沒買")
        app.buttons["sharedInvite"].tap()
        let buy = app.buttons["fullBuy"]
        XCTAssertTrue(buy.waitForExistence(timeout: 30))
        XCTAssertTrue(text("購買　$示範價").waitForExistence(timeout: 30))
        shot("361-付費頁-從邀請來")
        buy.tap()
        XCTAssertTrue(app.alerts["沒有成功"].waitForExistence(timeout: 30), "買完要直接接著邀請")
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

    /// 退款之後，已經共用的那本照常管理。
    func testSharedLedgerStillWorksWithoutPurchase() {
        openSettings()
        app.buttons["ledgersRow"].tap()
        let share = app.buttons["ledgerShare_家用"]
        XCTAssertTrue(share.waitForExistence(timeout: 30))
        share.tap()
        let invite = app.buttons["sharedInvite"]
        XCTAssertTrue(invite.waitForExistence(timeout: 30))
        XCTAssertFalse(any("sharedFullNote").exists)
        invite.tap()
        XCTAssertTrue(app.alerts["沒有成功"].waitForExistence(timeout: 30))
        XCTAssertFalse(app.buttons["fullBuy"].exists)
    }

    func testBuyFromSettings() {
        openOffer()
        shot("362-付費頁-從設定來")
        app.buttons["fullBuy"].tap()
        XCTAssertTrue(text("你已經有完整版了").waitForExistence(timeout: 30))
        XCTAssertFalse(app.buttons["fullBuy"].exists)
        shot("363-付費頁-買好了")
        app.buttons["fullClose"].tap()
        XCTAssertTrue(text("已購買").waitForExistence(timeout: 30))
        shot("364-設定-已購買")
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
        app.buttons["fullBuy"].tap()
        XCTAssertTrue(text("等家長同意").waitForExistence(timeout: 30))
        XCTAssertTrue(app.buttons["fullBuy"].exists, "還沒同意不能算買了")
        shot("366-付費頁-等家長同意")
    }

    func testFailedAndBlockedAreExplained() {
        openOffer(["-storeDemo", "failed"])
        app.buttons["fullBuy"].tap()
        XCTAssertTrue(text("沒有完成購買").waitForExistence(timeout: 30))
        shot("367-付費頁-沒買成")
        app.terminate()
        app.launchArguments.removeLast(2)
        openOffer(["-storeDemo", "blocked"])
        app.buttons["fullBuy"].tap()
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

    /// 買了就沒有廣告的位置。沒買時廣告拿不拿得到看網路，那邊由 testAdBannerOnLedgerAndAnalysis 拍。
    func testNoAdsWhenOwned() {
        app.launchArguments += ["-fullVersion", "-showAds"]
        app.launch()
        XCTAssertTrue(app.buttons["menuButton"].waitForExistence(timeout: 60))
        XCTAssertFalse(any("adBanner").waitForExistence(timeout: 15))
        shot("369-買了沒有廣告")
    }

    func testOfferDarkAndLargeText() {
        openOffer(["-forceDark", "-storeDemo", "failed", "-UIPreferredContentSizeCategoryName",
                   "UICTContentSizeCategoryAccessibilityL"])
        app.buttons["fullBuy"].tap()
        XCTAssertTrue(any("fullMessage").waitForExistence(timeout: 30))
        XCTAssertTrue(app.buttons["fullBuy"].isHittable)
        shot("370-付費頁-深色大字")
    }
}
