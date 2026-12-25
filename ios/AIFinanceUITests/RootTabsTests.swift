import XCTest

/// 底部三格（多米 2026-12-25）：水族館、記一筆、帳本。一打開是館，沒有水族館時一打開是帳本。
/// 這個檔驗分頁列本身：換得過去、在館裡記完留在館裡、推進去的頁沒有分頁列、每一頁都進得去。截圖 600 到 609。
final class RootTabsTests: MuseumUITestCase {
    /// 等視窗收完、頁面推完、鏡頭停好再拍。
    private func shot(_ name: String) {
        Thread.sleep(forTimeInterval: 2)
        let attachment = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }

    /// 沒有水族館（不帶 -aquarium，跟設定頁關掉一樣）。
    private func launchWithoutMuseum() {
        app.launchArguments = [
            "-memoryStore", "-noAutoEntry", "-today", "2026-11-25", "-demo", "steady",
            "-AppleLanguages", "(zh-Hant)", "-AppleLocale", "zh_TW",
        ]
        app.launch()
        XCTAssertTrue(monthTitle.waitForExistence(timeout: patience), "沒有水族館，打開就在帳本")
    }

    private var monthTitle: XCUIElement { app.buttons["monthTitle"] }
    private var museumTab: XCUIElement { app.buttons["tab-museum"] }
    private var ledgerTab: XCUIElement { app.buttons["tab-ledger"] }
    private var entryTab: XCUIElement { app.buttons["entryButton"] }

    // MARK: - 換分頁

    func testOpensMuseumAndSwitches() {
        launch("mid")
        XCTAssertFalse(monthTitle.exists, "打開就在館，不是帳本")
        XCTAssertTrue(museumTab.exists)
        XCTAssertTrue(entryTab.exists)
        XCTAssertTrue(ledgerTab.exists)
        XCTAssertEqual(museumTab.label, "水族館")
        XCTAssertEqual(entryTab.label, "記一筆")
        XCTAssertEqual(ledgerTab.label, "帳本")
        XCTAssertTrue(museumTab.isSelected, "選到的是水族館")
        XCTAssertFalse(ledgerTab.isSelected)
        shot("600-館-分頁列")

        tap("tab-ledger", opens: "monthTitle")
        XCTAssertTrue(disappears("museum-dex"), "換到帳本，館就不在畫面上")
        XCTAssertTrue(any("museum-tickets").exists, "帳本上面也有資源列")
        XCTAssertTrue(ledgerTab.isSelected, "選到的是帳本")
        XCTAssertFalse(museumTab.isSelected)
        shot("601-帳本-分頁列")

        tap("tab-museum", opens: "museum-dex")
        XCTAssertTrue(disappears("monthTitle"), "點回館")
        XCTAssertTrue(museumTab.isSelected)
    }

    /// 館和帳本來回切 8 次，中間推進設定頁再退回來，館每次都要回得來。
    /// 2026-12-26 有一次從帳本切回館時 app 不見了，原因還沒確定，留這條盯著。
    func testMuseumSurvivesSwitchingBackAndForth() {
        executionTimeAllowance = 900
        launch("start")
        for round in 1...8 {
            backToHome()
            if round.isMultiple(of: 2) { openMenu("設定") }
            enterMuseum()
            XCTAssertTrue(any("museum-dex").exists, "第 \(round) 次切回館")
            XCTAssertEqual(app.state, .runningForeground, "第 \(round) 次切回館，app 要還在")
        }
    }

    // MARK: - 在館裡記一筆

    /// 用分頁列的加號記：記好還在館裡，看得到提示條；按復原，那一筆就沒了。
    func testEntryStaysInMuseumWithUndo() throws {
        launch("mid", extra: ["-slowToast"])
        backToHome()
        let spent = try readNumber("monthTotal")
        enterMuseum()
        openEntry()
        fillEntry("120", category: "飲食")
        saveEntry()
        XCTAssertTrue(any("museum-dex").waitForExistence(timeout: patience), "記好要留在館裡")
        XCTAssertFalse(monthTitle.exists, "不會跳去帳本")
        XCTAssertTrue(any("toastText").waitForExistence(timeout: patience), "館裡也要看得到提示條")
        XCTAssertTrue(any("undoButton").exists, "提示條上有復原")
        shot("602-館-記完的提示條")

        // 這一筆有沒有加到帳本，MuseumFlowTests 的 testEntryFromMuseumStays 驗過；提示條會自己收，先按復原。
        tapAway("undoButton")
        backToHome()
        expect("monthTotal", spent, "在館裡按復原，那一筆要拿掉")
    }

    // MARK: - 推進去的頁

    func testPushedPageHidesTabs() {
        launch("mid")
        openMenu("設定")
        XCTAssertFalse(ledgerTab.exists && ledgerTab.isHittable, "設定頁沒有分頁列")
        XCTAssertFalse(entryTab.exists && entryTab.isHittable, "設定頁沒有記一筆")
        shot("603-設定-沒有分頁列")
        backToHome()
        XCTAssertTrue(ledgerTab.isHittable, "返回帳本，分頁列回來")
    }

    // MARK: - 每一頁都進得去

    /// 以前選單的十項。到了沒有由 Nav.swift 的 open 檢查，它會等那一頁才有的東西出來。
    func testEveryPageIsReachable() {
        launch("mid")
        for page in ["分析", "預算", "固定支出", "常用分類", "存錢", "對帳", "設定", "成就", "明細", "水族館"] {
            openMenu(page)
            if page == "成就" { shot("604-成就-從收藏進") }
        }
    }

    /// 沒有水族館：打開就在帳本，分頁列只有兩格；其他九項照樣進得去，成就改從設定頁進。
    func testWithoutMuseum() {
        launchWithoutMuseum()
        XCTAssertFalse(museumTab.exists, "分頁列沒有水族館")
        XCTAssertFalse(any("museum-tickets").exists, "帳本上面沒有資源列")
        XCTAssertTrue(entryTab.exists)
        XCTAssertTrue(ledgerTab.isSelected)
        shot("605-沒有水族館-帳本")
        for page in ["分析", "預算", "固定支出", "常用分類", "存錢", "對帳", "設定", "成就", "明細"] {
            openMenu(page)
        }
        XCTAssertFalse(museumTab.exists)
    }

    // MARK: - 深色、大字

    func testDark() {
        shootBothTabs(["-forceDark"], name: "深色", from: 606)
    }

    func testLargeText() {
        shootBothTabs(
            ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityL"], name: "大字", from: 608
        )
    }

    private func shootBothTabs(_ extra: [String], name: String, from first: Int) {
        launch("mid", extra: extra)
        shot("\(first)-\(name)-館-分頁列")
        backToHome()
        XCTAssertTrue(museumTab.isHittable, "三格都要點得到")
        XCTAssertTrue(entryTab.isHittable)
        XCTAssertTrue(ledgerTab.isHittable)
        shot("\(first + 1)-\(name)-帳本-分頁列")
    }
}
