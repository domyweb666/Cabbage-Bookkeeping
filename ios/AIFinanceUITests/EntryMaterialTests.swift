import XCTest

/// 記一筆（2026-12-25）：這筆拿什麼、離布置還差多少、第四筆拿滿了、第一次記某個分類跳小魚卡。
/// 分類是一頁兩排的格子（2026-12-27 從照材料分五區改回來）。
/// 截圖 630 起。資料用 -museumDemo start：手上只有 6 份自選材料，四種材料都是 0，第一個目標是布置成海藻林（6 份海藻）。
final class EntryMaterialTests: MuseumUITestCase {
    private func shot(_ name: String) {
        Thread.sleep(forTimeInterval: 2)
        let attachment = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }

    private func record(_ category: String) {
        openEntry()
        fillEntry("120", category: category)
        saveEntry()
    }

    // MARK: - 格子

    /// 一頁兩排、一排四格，不照材料分區（多米 2026-12-27）。
    func testCategoriesInGrid() {
        launch("start", pastIntro: true)
        openEntry()
        XCTAssertTrue(any("categoryPager").waitForExistence(timeout: patience), "分類是一頁兩排的格子")
        XCTAssertFalse(any("categorySection_food").exists, "不照材料分區")
        shot("630-記一筆-格子")

        let cells = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH %@", "category_"))
        let seen = cells.allElementsBoundByIndex.filter(\.isHittable)
        var rows: [Int: Int] = [:]
        for cell in seen { rows[Int(cell.frame.minY.rounded()), default: 0] += 1 }
        XCTAssertEqual(rows.count, 2, "兩排")
        XCTAssertEqual(rows.values.max(), 4, "一排四格")
        XCTAssertTrue(app.buttons["category_飲食"].label.contains("拿海藻"))

        pickCategory("購物")
        XCTAssertTrue(wait("museum-entry-gain", contains: "2 份貝殼"))
        shot("631-記一筆-選購物")
    }

    func testIncomeGivesFreeMaterials() {
        launch("start", pastIntro: true)
        openEntry()
        app.buttons["收入"].firstMatch.tap()
        XCTAssertTrue(app.buttons["category_薪水"].waitForExistence(timeout: patience))
        XCTAssertTrue(disappears("category_飲食"), "換成收入的分類")
        fillEntry("42000", category: "薪水")
        XCTAssertTrue(wait("museum-entry-gain", contains: "2 份自選材料"))
        XCTAssertFalse(any("museum-entry-gain").label.contains("布置"), "自選材料不算進布置還差幾份")
        shot("632-記一筆-收入")
    }

    // MARK: - 離布置還差多少、拿滿了

    /// 目標是布置成海藻林（6 份海藻，手上 0 份）。記飲食拿 2 份，還差 4 份；交通拿礁石，跟海藻林無關，不多說；
    /// 再記飲食拿 1 份，還差 3 份。第四筆拿滿了。
    func testSaysHowFarFromBuilding() {
        launch("start", pastIntro: true)
        openEntry()
        fillEntry("120", category: "飲食")
        XCTAssertTrue(wait("museum-entry-gain", contains: "2 份海藻"))
        XCTAssertTrue(wait("museum-entry-gain", contains: "布置的材料還差 4 份"))
        XCTAssertFalse(any("museum-entry-gain").label.contains("蓋缸"), "不再說蓋缸")
        shot("633-記一筆-還差四份")
        saveEntry()

        openEntry()
        fillEntry("120", category: "交通")
        XCTAssertTrue(wait("museum-entry-gain", contains: "1 份礁石"))
        XCTAssertFalse(any("museum-entry-gain").label.contains("布置"), "礁石跟要修的海藻林無關，不說")
        saveEntry()

        openEntry()
        fillEntry("120", category: "飲食")
        XCTAssertTrue(wait("museum-entry-gain", contains: "布置的材料還差 3 份"))
        shot("634-記一筆-還差三份")
        saveEntry()

        openEntry()
        fillEntry("55", category: "飲食")
        XCTAssertTrue(wait("museum-entry-full", contains: "今天的材料拿滿了"))
        XCTAssertFalse(any("museum-entry-gain").exists)
        shot("635-記一筆-第四筆")
        saveEntry()
        backToHome()
        expect("monthTotal", 415, "拿滿了，帳照樣記到")
    }

    // MARK: - 小魚卡

    func testFirstTimeShowsFishCard() {
        launch("start", extra: ["-smallFishCard"], pastIntro: true)
        record("飲食")
        XCTAssertTrue(any("smallFishMetTitle").waitForExistence(timeout: patience), "第一次記飲食要跳小卡")
        XCTAssertTrue(wait("smallFishMetTitle", contains: "金魚"))
        XCTAssertTrue(wait("smallFishMetNote", contains: "第一次記飲食"))
        XCTAssertTrue(wait("smallFishMetNote", contains: "10 張門票"))
        shot("636-第一次記到飲食")
        tapAway("smallFishMetOK")

        record("飲食")
        XCTAssertFalse(any("smallFishMetTitle").waitForExistence(timeout: 5), "同一類第二次不再跳")
    }

    // MARK: - 深色、大字

    func testDarkAndLargeText() {
        launch("start", extra: ["-forceDark"], pastIntro: true)
        openEntry()
        fillEntry("120", category: "飲食")
        shot("637-記一筆-深色")

        launch(
            "start", extra: ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityL"],
            pastIntro: true
        )
        openEntry()
        XCTAssertTrue(app.buttons["category_飲食"].waitForExistence(timeout: patience))
        XCTAssertFalse(any("categorySection_food").exists, "大字也不照材料分區")
        for key in "120" { app.buttons["key_\(key)"].tap() }
        app.buttons["category_飲食"].tap()
        shot("638-記一筆-大字")
    }
}
