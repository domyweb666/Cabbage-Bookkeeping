import XCTest

/// 完整版（自動續訂）的畫面測試，截圖從 360 起。用假商店，不連 Apple；
/// 真的付款、續訂、到期、退款要靠 TestFlight 真機。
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

    /// 沒訂閱按邀請會到付費頁；訂好付費頁自己關，直接接著邀請。
    /// 測試沒有 iCloud，接著邀請會跳「沒有成功」，看到它就知道有接下去。
    func testBuyThenInviteContinues() {
        openNewLedgerSharing()
        XCTAssertTrue(any("sharedFullNote").exists, "按之前就要寫要完整版")
        shot("360-一起記-還沒訂閱")
        app.buttons["sharedInvite"].tap()
        let buy = app.buttons["fullBuy"]
        XCTAssertTrue(buy.waitForExistence(timeout: 30))
        XCTAssertTrue(any("fullCharge").waitForExistence(timeout: 30))
        XCTAssertEqual(buy.label, "免費試用 14 天")
        shot("361-付費頁-從邀請來")
        buy.tap()
        XCTAssertTrue(app.alerts["沒有成功"].waitForExistence(timeout: 30), "訂好要直接接著邀請")
        XCTAssertFalse(app.buttons["fullBuy"].exists)
        app.alerts.buttons["好"].tap()
        XCTAssertFalse(any("sharedFullNote").exists, "訂了就不用再提")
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

    /// 訂閱中的人不會看到付費頁。
    func testSubscriberInvitesDirectly() {
        openNewLedgerSharing(["-fullVersion"])
        XCTAssertFalse(any("sharedFullNote").exists)
        app.buttons["sharedInvite"].tap()
        XCTAssertTrue(app.alerts["沒有成功"].waitForExistence(timeout: 30))
        XCTAssertFalse(app.buttons["fullBuy"].exists)
    }

    /// 從設定頁打開「家用」（假資料裡自己開的共用帳本）的一起記。
    private func openSharedLedger() {
        app.buttons["ledgersRow"].tap()
        let share = app.buttons["ledgerShare_家用"]
        XCTAssertTrue(share.waitForExistence(timeout: 30))
        share.tap()
        XCTAssertTrue(app.buttons["sharedInvite"].waitForExistence(timeout: 30))
    }

    private let paused = "訂閱到期，先不同步。帳都在手機上。"

    /// 到期：設定寫已到期，帳本那一列、主畫面和一起記都寫先不同步，帳還在，人照樣管得了。
    /// 續訂之後那句就不見。
    func testExpiredPausesThenResumes() {
        openSettings(["-storeDemo", "expired"])
        let full = app.buttons["fullVersionRow"]
        scrollTo(full)
        XCTAssertTrue(full.label.contains("已到期"))
        XCTAssertFalse(app.buttons["manageSubscriptionRow"].exists)
        for _ in 0..<8 where !app.buttons["ledgersRow"].isHittable { app.swipeDown(velocity: .slow) }
        openSharedLedger()
        XCTAssertEqual(any("sharedPaused").label, paused)
        XCTAssertFalse(any("sharedFullNote").exists)
        shot("371-一起記-到期")
        app.buttons["sharedInvite"].tap()
        XCTAssertTrue(app.alerts["沒有成功"].waitForExistence(timeout: 30), "到期照樣能把人移出去")
        app.alerts.buttons["好"].tap()
        app.buttons["sharedClose"].tap()

        let home = any("ledgerRow_家用")
        XCTAssertTrue(home.waitForExistence(timeout: 30))
        XCTAssertTrue(home.label.contains(paused))
        XCTAssertFalse(any("ledgerRow_我的帳本").label.contains(paused), "沒共用的不用寫")
        shot("372-帳本-到期")
        home.tap()
        for _ in 0..<3 where !app.buttons["menuButton"].isHittable {
            app.navigationBars.buttons.firstMatch.tap()
            _ = app.buttons["menuButton"].waitForExistence(timeout: 3)
        }
        XCTAssertTrue(any("ledgerPaused").waitForExistence(timeout: 30))
        XCTAssertTrue(text("全聯").exists, "帳不能少")
        shot("373-主畫面-到期")

        // 續訂。
        reopenSettings()
        scrollTo(full)
        full.tap()
        let buy = app.buttons["fullBuy"]
        XCTAssertTrue(any("fullCharge").waitForExistence(timeout: 30))
        XCTAssertEqual(buy.label, "訂閱", "訂過的人沒有免費試用")
        scrollTo(buy)
        buy.tap()
        XCTAssertTrue(text("你已經有完整版了").waitForExistence(timeout: 30))
        app.buttons["fullClose"].tap()
        XCTAssertTrue(app.buttons["manageSubscriptionRow"].waitForExistence(timeout: 30))
        for _ in 0..<8 where !app.buttons["ledgersRow"].isHittable { app.swipeDown(velocity: .slow) }
        app.buttons["ledgersRow"].tap()
        XCTAssertTrue(home.waitForExistence(timeout: 30))
        XCTAssertFalse(home.label.contains(paused), "續訂要自動接上")
        app.buttons["ledgerShare_家用"].tap()
        XCTAssertTrue(app.buttons["sharedInvite"].waitForExistence(timeout: 30))
        XCTAssertFalse(any("sharedPaused").exists)
        shot("374-一起記-續訂後")
    }

    /// 沒訂過、問不到、寬限期都不能停，只有確定到期才停。
    func testOnlyExpiredPauses() {
        for extra in [[], ["-storeDemo", "offline"], ["-storeDemo", "grace"]] {
            openSettings(extra)
            openSharedLedger()
            XCTAssertFalse(any("sharedPaused").exists, "\(extra)")
            app.terminate()
            app.launchArguments.removeLast(extra.count)
        }
    }

    /// 選每年或每月，扣款那句跟著換。試用過的人不能看到「免費」和「試用」。
    func testPlansAndUsedTrial() {
        openOffer(["-storeDemo", "used"])
        let charge = any("fullCharge")
        XCTAssertTrue(charge.waitForExistence(timeout: 30))
        XCTAssertEqual(charge.label, "每月自動扣 $示範月價，隨時可以在 Apple 帳號的「訂閱」取消。")
        XCTAssertEqual(app.buttons["fullBuy"].label, "訂閱")
        any("fullPlanYearly").tap()
        XCTAssertEqual(charge.label, "每年自動扣 $示範年價，隨時可以在 Apple 帳號的「訂閱」取消。")
        XCTAssertFalse(text("試用").exists)
        shot("369-付費頁-試用過")
        // 還沒有公開網址：條款先不放，隱私權政策開 App 裡的說明。有網址後這兩行要改。
        XCTAssertFalse(any("fullTerms").exists)
        app.buttons["fullPrivacy"].tap()
        XCTAssertTrue(text("付款由 Apple 處理").waitForExistence(timeout: 30))
    }

    func testSubscribeFromSettings() {
        openOffer()
        XCTAssertTrue(any("fullCharge").waitForExistence(timeout: 30))
        XCTAssertTrue(any("fullCharge").label.hasPrefix("試用結束後，每月自動扣 $示範月價"))
        XCTAssertTrue(text("沒訂閱也能照常記帳").exists)
        shot("362-付費頁-從設定來")
        app.buttons["fullBuy"].tap()
        XCTAssertTrue(text("你已經有完整版了").waitForExistence(timeout: 30))
        XCTAssertFalse(app.buttons["fullBuy"].exists)
        shot("363-付費頁-訂好了")
        app.buttons["fullClose"].tap()
        XCTAssertTrue(text("訂閱中").waitForExistence(timeout: 30))
        XCTAssertTrue(app.buttons["manageSubscriptionRow"].exists)
        shot("364-設定-訂閱中")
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
        XCTAssertTrue(app.buttons["fullBuy"].exists, "還沒同意不能算訂了")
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
        XCTAssertTrue(text("訂閱中").waitForExistence(timeout: 30))
        app.terminate()

        app.launchArguments.removeLast(2)
        openSettings()
        scrollTo(row)
        row.tap()
        XCTAssertTrue(text("沒有找到購買紀錄").waitForExistence(timeout: 30))
        shot("368-恢復購買-沒找到")
    }

    func testOfferDarkAndLargeText() {
        openOffer(["-forceDark", "-storeDemo", "failed", "-UIPreferredContentSizeCategoryName",
                   "UICTContentSizeCategoryAccessibilityL"])
        XCTAssertTrue(any("fullCharge").waitForExistence(timeout: 30))
        let buy = app.buttons["fullBuy"]
        scrollTo(buy)
        buy.tap()
        XCTAssertTrue(any("fullMessage").waitForExistence(timeout: 30))
        scrollTo(buy)
        shot("370-付費頁-深色大字")
    }
}
