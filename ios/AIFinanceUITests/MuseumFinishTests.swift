import XCTest

/// 新介面收尾（2026-12-25）：深色和字放大（accessibility3）。截圖 680 到 696。
/// 深色的今天卡、帳本、記一筆在 618、637、659，這裡補沒拍到的，和要量位置的。
final class MuseumFinishTests: MuseumUITestCase {
    private let dark = ["-forceDark"]
    /// accessibility3。
    private let large = ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXL"]

    /// 等視窗升完、鏡頭停好再拍。
    private func shot(_ name: String) {
        Thread.sleep(forTimeInterval: 2)
        let attachment = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }

    // MARK: - 深色

    /// 有還沒見過的魚，看得到剪影。
    func testDarkCollection() {
        launch("mid", extra: dark)
        tap("museum-dex", opens: "museum-dex-total")
        shot("680-深色-收藏-魚")
        reach("museum-dex-fish-D01")
        shot("681-深色-收藏-剪影")
        tap("collection-tab-stickers", opens: "achievementsSummary")
        shot("682-深色-收藏-貼紙")
    }

    func testDarkSheets() {
        launch("start", extra: dark, pastIntro: true)
        shot("683-深色-第一次打開")
        openSite(brokenSite(), "museum-build-go")
        shot("684-深色-修缸")
        tapAway("museum-build-close")
        openSwap()
        shot("695-深色-換材料")
        tapAway("museum-swap-close")
        openEntry()
        pickCategory("購物")
        shot("685-深色-記一筆-捲到貝殼")
    }

    // MARK: - 字放大

    /// 資源列兩排、三格在第二排、主按鈕和分頁列都按得到。
    func testLargeMuseum() {
        launch("start", extra: large, pastIntro: true)
        XCTAssertGreaterThanOrEqual(
            any("museum-mat-fun").frame.minY, any("museum-tickets").frame.maxY, "資源列要分兩排"
        )
        XCTAssertGreaterThanOrEqual(
            any("museum-today-0").frame.minY, any("museum-no-spend").frame.midY, "三格換到第二排"
        )
        XCTAssertTrue(any("museum-entry").isHittable, "主按鈕一定看得到")
        XCTAssertLessThanOrEqual(
            any("museum-entry").frame.maxY, app.buttons["tab-ledger"].frame.minY, "主按鈕不能被分頁列蓋到"
        )
        XCTAssertTrue(app.buttons["tab-ledger"].isHittable)
        shot("686-大字-第一次打開")
    }

    /// 事情最多的一天。
    func testLargeBusyDay() {
        launch("rich", extra: large)
        let buttons = ["museum-collect", "museum-entry", "museum-goal", "museum-look"]
        XCTAssertTrue(poll(patience) { buttons.contains { any($0).exists && any($0).isHittable } }, "主按鈕一定看得到")
        shot("687-大字-今天卡-事情最多")
    }

    /// 一排四個或更少；「這筆拿…」折成兩行以上。
    func testLargeEntry() {
        launch("start", extra: large, pastIntro: true)
        openEntry()
        let cells = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH %@", "category_"))
        XCTAssertTrue(cells.firstMatch.waitForExistence(timeout: patience))
        var rows: [Int: Int] = [:]
        for cell in cells.allElementsBoundByIndex { rows[Int(cell.frame.minY.rounded()), default: 0] += 1 }
        XCTAssertLessThanOrEqual(rows.values.max() ?? 0, 4, "一排最多四個")
        shot("688-大字-記一筆-格子")

        // 點之前系統會自己捲到看得到。
        app.buttons["category_飲食"].tap()
        XCTAssertTrue(wait("museum-entry-gain", contains: "修缸的材料"))
        XCTAssertGreaterThan(any("museum-entry-gain").frame.height, 44, "兩句各自一行")
        XCTAssertTrue(app.buttons["key_1"].isHittable, "數字鍵盤還按得到")
        shot("689-大字-記一筆-選好了")
    }

    func testLargeSheets() {
        launch("start", extra: large, pastIntro: true)
        openSite(brokenSite(), "museum-build-go")
        shot("690-大字-修缸")
        tapAway("museum-build-close")
        openSwap()
        XCTAssertTrue(any("museum-swap-done").isHittable, "字放大，下面那顆還是按得到")
        shot("696-大字-換材料")
        tapAway("museum-swap-close")
        tap("museum-dex", opens: "museum-dex-total")
        shot("691-大字-收藏")
    }

    func testDarkAndLarge() {
        launch("mid", extra: dark + large)
        shot("692-深色大字-館")
    }
}
