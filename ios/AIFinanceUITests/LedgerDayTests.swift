import XCTest

/// 帳本（2026-12-25 介面重新規劃）：每天的標題有材料和門票、沒記的日子寫館沒開、月曆、存錢送魚、換帳本。
/// 截圖 650 起。-museumDemo mid 的今天是 2026-12-23，12/17 沒記，昨天有門票。
final class LedgerDayTests: MuseumUITestCase {
    private func shot(_ name: String) {
        Thread.sleep(forTimeInterval: 2)
        let attachment = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }

    private func launchLedger(_ demo: String = "mid", extra: [String] = []) {
        launch(demo, extra: extra)
        backToHome()
    }

    private func openCalendar() {
        tap("calendarButton", opens: "dayLookupDone")
    }

    private func openSwitcher() {
        tap("ledgerChip", opens: "ledgerSwitchDone")
    }

    // MARK: - 每天的標題

    func testHeadersShowMaterialsAndTickets() {
        launchLedger()
        openEntry()
        fillEntry("120", category: "飲食")
        saveEntry()
        reach("ledgerDay_2026-12-23")
        XCTAssertTrue(wait("ledgerDay_2026-12-23", contains: "海藻 2 份"), "今天記一筆吃喝，拿 2 份海藻")
        XCTAssertFalse(label("ledgerDay_2026-12-23").contains("門票"), "今天的門票明天才有")
        reach("ledgerDay_2026-12-22")
        XCTAssertTrue(wait("ledgerDay_2026-12-22", contains: "門票"), "昨天有門票")
        shot("650-帳本-每天的材料和門票")
    }

    func testClosedDay() {
        launchLedger()
        XCTAssertFalse(any("ledgerQuiet_2026-12-23").exists, "今天還沒過完，不說沒開")
        reach("ledgerQuiet_2026-12-17")
        XCTAssertTrue(label("ledgerQuiet_2026-12-17").contains("這天沒記，館沒開"))
        shot("651-帳本-沒記的日子")
    }

    // MARK: - 月曆

    func testCalendar() {
        launchLedger()
        openCalendar()
        XCTAssertTrue(wait("dayLookupOpened", contains: "這個月館開了 17 天"))
        XCTAssertTrue(wait("dayLookupMissed", contains: "有 5 天沒記"))
        XCTAssertTrue(label("dayLookupDay_17").contains("館沒開"))
        XCTAssertTrue(label("dayLookupDay_22").contains("花了"))
        XCTAssertFalse(app.buttons["dayLookupDay_24"].isEnabled, "還沒到的日子不能點")
        shot("652-月曆")

        tap("dayLookupDay_17") { any("dayLookupDay_17").isSelected }
        XCTAssertTrue(wait("dayLookupHeader", contains: "12 月 17 日"))
        reach("dayLookupEmpty")
        XCTAssertTrue(label("dayLookupEmpty").contains("館沒開"))
        shot("653-月曆-沒開的那天")
    }

    func testCalendarLastMonth() {
        launchLedger()
        openCalendar()
        XCTAssertFalse(app.buttons["dayLookupNext"].isEnabled, "最多看到這個月")
        tap("dayLookupPrev") { label("dayLookupMonth").contains("11 月") }
        XCTAssertTrue(wait("dayLookupOpened", contains: "11 月館開了"))
    }

    // MARK: - 存錢

    func testSavingsShowsTheFish() {
        launchLedger()
        XCTAssertTrue(wait("savingsEntry", contains: "存到就送皇帶魚"))
        openMenu("存錢")
        reach("savingsStart")
        shot("654-存錢-會送的魚")
        let amount = app.textFields["savingsAmount"]
        tap("savingsStart") { amount.exists }
        amount.tap()
        amount.typeText("20000")
        tapAway("savingsSave")
        backToHome()
        XCTAssertTrue(wait("savingsBar", contains: "存到就送皇帶魚"))
        shot("655-帳本-存錢那一條")
    }

    // MARK: - 換帳本、共用帳本

    func testSwitchToSharedLedger() {
        launchLedger(extra: ["-sharedDemo", "-slowToast"])
        XCTAssertTrue(wait("ledgerChip", contains: "我的帳本"))
        openSwitcher()
        shot("656-換帳本")
        tapAway("ledgerRow_家用")
        XCTAssertTrue(wait("ledgerChip", contains: "家用"), "點一本就換過去")
        XCTAssertFalse(any("ledgerQuiet_2026-12-17").exists, "共用帳本不寫館沒開")

        // 自己記的那筆刪掉，剩下的都是小美記的。
        let mine = app.buttons.containing(NSPredicate(format: "label CONTAINS %@", "豆漿")).firstMatch
        reach(mine, "豆漿")
        mine.swipeLeft()
        // 滑得不夠遠只會露出「刪除」，那就再點它；滑到底就直接刪了。
        let delete = app.buttons["刪除"].firstMatch
        if delete.waitForExistence(timeout: 3) { delete.tap() }
        XCTAssertTrue(wait("toastText", contains: "已刪除「豆漿」"), "刪掉當下就有提示")
        XCTAssertTrue(wait("ledgerDay_2026-12-23", contains: "小美記的，沒有材料"))
        shot("657-共用帳本-別人記的")
    }

    // MARK: - 水族館關著

    func testNothingWithoutMuseum() {
        app.launchArguments = [
            "-memoryStore", "-noAutoEntry", "-today", "2026-11-25", "-demo", "steady",
            "-AppleLanguages", "(zh-Hant)", "-AppleLocale", "zh_TW",
        ]
        app.launch()
        XCTAssertTrue(any("monthTitle").waitForExistence(timeout: patience))
        XCTAssertFalse(text("館沒開").exists)
        XCTAssertFalse(text("存到就送").exists)
        openCalendar()
        XCTAssertFalse(any("dayLookupOpened").exists)
        XCTAssertFalse(text("沒開").exists)
        shot("658-月曆-沒有水族館")
    }

    // MARK: - 深色、大字

    func testDark() {
        launchLedger(extra: ["-forceDark"])
        shot("659-深色-帳本")
        openCalendar()
        shot("660-深色-月曆")
    }

    func testLargeText() {
        launchLedger(extra: ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityL"])
        XCTAssertTrue(any("ledgerChip").isHittable)
        reach("ledgerDay_2026-12-22")
        shot("661-大字-帳本")
    }
}
