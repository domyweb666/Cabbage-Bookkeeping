import XCTest

/// 館下面那張今天卡（多米 2026-12-25）：主按鈕照狀態換、材料三格、今天沒花錢、對帳和月結的入口、布置和開館的目標。截圖 610 到 620。
/// 收一次、拿幾份這些規則在 MuseumFlowTests 驗過，這裡只看今天卡本身。
final class MuseumTodayTests: MuseumUITestCase {
    /// 等視窗收完、鏡頭停好再拍。
    private func shot(_ name: String) {
        Thread.sleep(forTimeInterval: 2)
        let attachment = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }

    private let mainButtons = ["museum-collect", "museum-entry", "museum-goal", "museum-look"]

    private func record(_ category: String) {
        openEntry()
        fillEntry("120", category: category)
        saveEntry()
    }

    /// 主按鈕一次只有一顆，回傳是哪一顆。
    private func mainButton() -> String {
        XCTAssertTrue(poll(patience) { mainButtons.contains { any($0).exists } }, "今天卡要有主按鈕")
        let shown = mainButtons.filter { any($0).exists }
        XCTAssertEqual(shown.count, 1, "主按鈕只能有一顆，現在有 \(shown)")
        return shown.first ?? ""
    }

    // MARK: - 第一次打開

    func testFirstDay() {
        launch("start", pastIntro: true)
        XCTAssertEqual(mainButton(), "museum-entry")
        for index in 0..<3 {
            XCTAssertTrue(wait("museum-today-\(index)", contains: "還沒拿"), "第 \(index + 1) 格還沒亮")
        }
        XCTAssertTrue(any("museum-no-spend").exists)
        XCTAssertTrue(wait("museum-today-first", contains: "第一步"), "一筆都沒記，只講第一步")
        XCTAssertTrue(label("museum-today-first").contains("空的缸"), "第一步是布置")
        XCTAssertTrue(label("museum-today-first").contains("夠布置一個缸"), "送的自選材料夠布置一個缸，要直接說")
        XCTAssertFalse(label("museum-today-first").contains("蓋"), "不再說蓋")
        XCTAssertFalse(any("museum-reconcile").exists, "第一步先不提對帳")
        shot("610-今天卡-第一次打開")

        record("飲食")
        XCTAssertTrue(wait("museum-today-0", contains: "海藻"), "第一格亮起來，寫拿到什麼")
        XCTAssertTrue(label("museum-today-1").contains("還沒拿"), "第二格還沒")
        XCTAssertTrue(disappears("museum-no-spend"), "記過帳就沒有「今天沒花錢」")
        XCTAssertTrue(any("museum-today-goal").waitForExistence(timeout: patience), "換成平常的目標")
        XCTAssertTrue(wait("museum-today-goal", contains: "布置成海藻林"), "目標是布置")
        XCTAssertTrue(label("museum-today-goal").contains("自選材料補就夠"), "自選材料補得起要說")
        XCTAssertEqual(mainButton(), "museum-goal", "補得起，主按鈕帶去布置")
        shot("611-今天卡-記完一筆")
        tap("museum-goal", opens: "museum-build-go")
        XCTAssertTrue(any("museum-build-fill").waitForExistence(timeout: patience), "要不要補在視窗裡自己選")
        tapAway("museum-build-close")
    }

    func testNoSpendFillsOneSlot() {
        launch("start", pastIntro: true)
        tapAway("museum-no-spend")
        XCTAssertTrue(any("museum-no-spend-done").waitForExistence(timeout: patience))
        XCTAssertFalse(any("museum-today-0").exists, "三格換成一格")
        shot("612-今天卡-今天沒花錢")
    }

    // MARK: - 主按鈕

    /// 收門票，再來記一筆。mid 的材料夠布置成海藻林，記完換成布置，按了開視窗、不直接修。
    func testMainButtonFollowsTheDay() {
        launch("mid")
        XCTAssertEqual(mainButton(), "museum-collect")
        shot("613-今天卡-有門票可以收")
        tapAway("museum-collect")
        XCTAssertEqual(mainButton(), "museum-entry")
        shot("614-今天卡-還沒記")
        record("飲食")
        XCTAssertTrue(disappears("museum-entry"))
        let button = mainButton()
        shot("615-今天卡-記過了")
        if button == "museum-goal" {
            XCTAssertTrue(label("museum-goal").contains("布置成海藻林"))
            tap("museum-goal", opens: "museum-build-go")
            tapAway("museum-build-close")
        } else {
            XCTAssertEqual(button, "museum-look")
            tap("museum-look", opens: "museum-look-back")
        }
    }

    // MARK: - 缸都修好了

    /// rich 只剩珊瑚館最後一個空的缸。修好之後，目標從布置換成開下一館（rich 是 4 星，洄游館要 4 星）。
    /// 星等不夠時那兩句（升到幾星才能開、升下一星還差什麼）沒有示範資料走得到，這裡驗不到。
    func testGoalTurnsToNextHall() {
        launch("rich")
        collectIfDue()
        XCTAssertTrue(wait("museum-today-goal", contains: "布置成"), "還有空的缸，目標是布置")
        goHall(1)
        openSite(brokenSite(), "museum-build-go")
        if !any("museum-build-go").isEnabled, any("museum-build-fill").exists {
            reach("museum-build-fill")
            tap("museum-build-fill") { any("museum-build-go").isEnabled }
        }
        tap("museum-build-go", opens: "museum-tank-close")
        closeTank()
        XCTAssertTrue(wait("museum-today-goal", contains: "洄游館"), "缸都修好了，目標換成開下一館")
        XCTAssertFalse(label("museum-today-goal").contains("材料"), "開館不收材料")
        shot("620-今天卡-缸都修好了")
    }

    // MARK: - 對帳、月結

    func testReconcileFromCard() throws {
        launch("mid")
        let before = try held("自選材料")
        tap("museum-reconcile", opens: "reconcileBalance")
        let field = app.textFields["reconcileBalance"]
        field.tap()
        field.typeText("50000")
        tap("reconcileDone", opens: "reconcileResultTitle")
        tapAway("reconcileClose")
        XCTAssertTrue(disappears("museum-reconcile"), "這週對過了，那一列就不見")
        expectHeld("自選材料", before + 5, "對帳拿到的要進口袋")
    }

    /// 兩件都還沒做時都進得去；月結完那一件不見，對帳還在。
    func testMonthCloseFromCard() {
        launch("rich")
        XCTAssertTrue(any("museum-reconcile").waitForExistence(timeout: patience))
        XCTAssertTrue(any("museum-month").exists)
        shot("616-今天卡-對帳和月結都有")
        tap("museum-month", opens: "monthCloseDone")
        tap("monthCloseDone", opens: "monthCloseResultTitle")
        tapAway("monthCloseClose")
        XCTAssertTrue(disappears("museum-month"))
        XCTAssertTrue(any("museum-reconcile").exists)
    }

    // MARK: - 帳本上的資源列、深色、大字

    func testLedgerShowsSameBar() throws {
        launch("mid")
        let ids = ["museum-tickets", "museum-mat-food", "museum-mat-ride", "museum-mat-fun", "museum-mat-shop", "museum-mat-any"]
        let inMuseum = try ids.map { try readNumber($0) }
        backToHome()
        XCTAssertEqual(try ids.map { try readNumber($0) }, inMuseum, "帳本上的跟館裡一樣")
        shot("617-帳本-資源列")
    }

    func testDark() {
        launch("mid", extra: ["-forceDark"])
        shot("618-深色-今天卡")
    }

    /// 字放到很大：上面用捲的，主按鈕還是點得到。
    func testLargeText() {
        launch("mid", extra: ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXL"])
        XCTAssertTrue(any("museum-collect").waitForExistence(timeout: patience))
        XCTAssertTrue(any("museum-collect").isHittable, "主按鈕固定在下面")
        shot("619-大字-今天卡")
    }
}
