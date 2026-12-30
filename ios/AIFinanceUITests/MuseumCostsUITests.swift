import XCTest

/// 開銷和設施：館上面那一條「下一樣設施」、設施的視窗（今天的門票怎麼算、售票亭、過濾機房）、第一次有開銷的說明。
/// 規則對不對在 FinanceCore 的 MuseumCostTests，這裡看畫面接對了沒，順便拍給人看（截圖從 470 起）。
/// 示範的 mid、rich 缸都超過 3 個，打開就有開銷。說明平常不出，要看的帶 -costsNotice。
final class MuseumCostsUITests: MuseumUITestCase {
    private let large = ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityL"]

    /// 等視窗升完、鏡頭停好再拍。只影響好不好看，不影響過不過。
    private func shot(_ name: String) {
        Thread.sleep(forTimeInterval: 2)
        let attachment = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }

    private func openFacility() {
        enterMuseum()
        tap("museum-facility", opens: "museum-facility-close")
    }

    private func closeFacility() {
        tapAway("museum-facility-close")
        XCTAssertTrue(any("museum-tickets").waitForExistence(timeout: patience))
    }

    // MARK: - 設施

    /// 今天的門票：實收是門票扣掉飼料和水電。過濾機房升一級，水電照寫的變少，門票和材料有扣。
    func testBillAndUpgradeFilter() throws {
        launch("mid")
        enterMuseum()
        collectIfDue()
        XCTAssertTrue(any("museum-facility").waitForExistence(timeout: patience), "館上面要有下一樣設施")
        shot("470-館-下一樣設施")
        let before = try readNumber("museum-tickets")

        openFacility()
        let sold = try readNumber("museum-bill-sold")
        let feed = try readNumber("museum-bill-feed")
        let power = try readNumber("museum-bill-power")
        XCTAssertGreaterThan(power, 0, "八個缸要有水電")
        expect("museum-bill-net", max(0, sold - feed - power), "實收是門票扣掉飼料和水電")
        XCTAssertFalse(text("欠").exists, "不說負債")
        shot("471-設施-今天的門票")

        reach("museum-facility-filter-go")
        XCTAssertTrue(wait("museum-facility-filter-level", contains: "還沒升級"), "還沒升級")
        let line = label("museum-facility-filter-power")
        let figures = numbers(in: line)
        XCTAssertEqual(figures.first, power, "水電現在幾張要跟上面那張一樣：\(line)")
        let after = try XCTUnwrap(figures.last, "要寫升級後幾張：\(line)")
        XCTAssertLessThan(after, power, "升級後水電要變少")
        shot("472-設施-過濾機房")

        tap("museum-facility-filter-go") { label("museum-facility-filter-level").contains("1 級") }
        shot("473-設施-升級之後")
        expect("museum-bill-power", after, "升完水電就是剛剛寫的那個數字")
        closeFacility()
        expect("museum-tickets", before - 60, "過濾機房 1 級扣 60 張門票")
        shot("474-館-升級之後")
    }

    /// 記過帳，今天卡說的是實收。只拍，字放不下時那一句會收起來，不認字。
    func testTodayCardAfterEntry() {
        launch("mid")
        enterMuseum()
        collectIfDue()
        openEntry()
        fillEntry("120", category: "飲食")
        saveEntry()
        XCTAssertTrue(text("今天記過了").waitForExistence(timeout: patience), "記過了，下面那張卡說明天有幾張門票")
        shot("475-館-記完一筆說實收")
    }

    // MARK: - 深色、大字

    func testLooksDark() {
        launch("rich", extra: ["-forceDark"])
        enterMuseum()
        XCTAssertTrue(any("museum-facility").waitForExistence(timeout: patience))
        shot("476-館-深色")
        openFacility()
        shot("477-設施-深色")
        reach("museum-facility-filter-go")
        shot("478-設施-深色-過濾機房")
    }

    func testLooksLargeType() {
        launch("mid", extra: large)
        enterMuseum()
        XCTAssertTrue(any("museum-facility").waitForExistence(timeout: patience))
        shot("479-館-大字")
        openFacility()
        shot("480-設施-大字")
        reach("museum-facility-booth-go")
        shot("481-設施-大字-售票亭")
    }

    // MARK: - 第一次有開銷

    /// 說明跳一次：按「知道了」之後，離開館再回來不再出現。
    func testCostsNoteShowsOnce() {
        launch("mid", extra: ["-costsNotice"])
        let alert = app.alerts.firstMatch
        XCTAssertTrue(alert.waitForExistence(timeout: patience), "第一次有開銷要說一次")
        XCTAssertTrue(text("飼料").exists && text("水電").exists, "說明要講飼料和水電")
        XCTAssertFalse(text("欠").exists, "不說負債")
        shot("482-第一次有開銷的說明")
        alert.buttons["知道了"].tap()
        XCTAssertTrue(poll(patience) { !self.app.alerts.firstMatch.exists }, "按了要收掉")

        backToHome()
        enterMuseum()
        XCTAssertFalse(app.alerts.firstMatch.waitForExistence(timeout: 10), "說過就不再出現")
    }

    /// 說明上按「看設施」，直接開設施的視窗。
    func testCostsNoteOpensFacility() {
        launch("mid", extra: ["-costsNotice"])
        let alert = app.alerts.firstMatch
        XCTAssertTrue(alert.waitForExistence(timeout: patience), "第一次有開銷要說一次")
        alert.buttons["看設施"].tap()
        XCTAssertTrue(any("museum-facility-close").waitForExistence(timeout: patience), "按了要開設施的視窗")
        XCTAssertTrue(any("museum-bill").exists, "有開銷了，要看得到今天的門票怎麼算")
    }

    /// 剛開始的人：沒有開銷、沒有那一條，也不跳說明。
    func testNewPlayerSeesNothingNew() {
        launch("start", extra: ["-costsNotice"])
        enterMuseum()
        XCTAssertFalse(app.alerts.firstMatch.waitForExistence(timeout: 10), "還沒有開銷不說明")
        XCTAssertFalse(any("museum-facility").exists, "只有一個缸，先不出現設施那一條")
    }
}
