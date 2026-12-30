import XCTest

/// 開銷和設施：館上面那一條「下一樣」、設施的視窗（今天的門票怎麼算、各館的空地、售票亭、過濾機房）、第一次有開銷的說明。
/// 空地（紀念品店、小吃部、休息區）的視窗也在這裡測。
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

    // MARK: - 空地（截圖從 483 起）

    // 示範 lots：淺海館是紀念品店（2 份貨），珊瑚館的空地蓋得起。lotsOut：淺海館休息區 2 級，珊瑚館小吃部沒貨、手上沒海藻。
    // 空地的視窗從設施視窗裡那一區進去，不靠立體畫面。

    private func openLot(_ hall: Int) {
        reach("museum-lot-row-\(hall)")
        tap("museum-lot-row-\(hall)", opens: "museum-lot-close")
    }

    private func closeLot() {
        tapAway("museum-lot-close")
        XCTAssertTrue(any("museum-facility-close").waitForExistence(timeout: patience), "關掉空地要回到設施")
    }

    /// 結算單多一行店賣的；空地三選一，選小吃部蓋下去，剛蓋好沒貨，補一份就有貨。
    func testLotChoicesAndBuild() throws {
        launch("lots")
        enterMuseum()
        collectIfDue()
        let before = try readNumber("museum-tickets")
        goHall(0)
        shot("505-館-淺海館有紀念品店")
        goHall(1)
        shot("506-館-珊瑚館的空地")

        openFacility()
        let sold = try readNumber("museum-bill-sold")
        let shop = try readNumber("museum-bill-shop")
        let feed = try readNumber("museum-bill-feed")
        let power = try readNumber("museum-bill-power")
        XCTAssertGreaterThan(shop, 0, "紀念品店有貨，要多賣")
        expect("museum-bill-net", max(0, sold + shop - feed - power), "實收是門票加店賣的，扣掉飼料和水電")
        shot("483-設施-結算單有店")
        reach("museum-lot-row-1")
        XCTAssertTrue(label("museum-lot-row-0").contains("紀念品店"), "淺海館那一列寫蓋了什麼")
        XCTAssertTrue(label("museum-lot-row-1").contains("可以蓋了"), "珊瑚館的空地蓋得起")
        shot("484-設施-各館的空地")

        openLot(1)
        for kind in ["gift", "snack", "lounge"] {
            XCTAssertTrue(any("museum-lot-pick-\(kind)").exists, "三種都要列出來：\(kind)")
        }
        XCTAssertFalse(any("museum-lot-go").isEnabled, "還沒選不能蓋")
        XCTAssertFalse(text("推薦").exists, "不幫玩家選")
        shot("485-空地-三選一")
        tap("museum-lot-pick-snack") { any("museum-lot-pick-snack").isSelected }
        shot("486-空地-選了小吃部")

        tap("museum-lot-go") { any("museum-lot-level").exists }
        XCTAssertTrue(wait("museum-lot-level", contains: "1 級"), "蓋好是 1 級")
        XCTAssertTrue(wait("museum-lot-open", contains: "沒貨"), "剛蓋好沒有貨")
        shot("487-小吃部-剛蓋好沒貨")
        tap("museum-lot-restock-one") { label("museum-lot-stock").contains("1／4") }
        XCTAssertTrue(wait("museum-lot-open", contains: "有貨"), "補了就有貨")
        shot("488-小吃部-補了一份")

        closeLot()
        XCTAssertTrue(wait("museum-lot-row-1", contains: "小吃部"), "設施那一列跟著變")
        closeFacility()
        expect("museum-tickets", before - 200, "珊瑚館的空地蓋一樣扣 200 張門票")
        shot("507-館-珊瑚館蓋了小吃部")
    }

    /// 蓋好的紀念品店：貨幾份、一份換幾張；補到滿；升 2 級；改蓋休息區先確認，等級留著。
    func testGiftShopRestockUpgradeChange() throws {
        launch("lots")
        enterMuseum()
        collectIfDue()
        openFacility()
        openLot(0)
        XCTAssertTrue(wait("museum-lot-level", contains: "1 級"))
        XCTAssertTrue(wait("museum-lot-open", contains: "有貨"))
        XCTAssertEqual(Array(numbers(in: label("museum-lot-stock")).prefix(2)), [2, 6], "店裡 2 份，最多 6 份")
        XCTAssertGreaterThan(try readNumber("museum-lot-per-item"), 0, "要寫一份貝殼換幾張門票")
        XCTAssertFalse(text("庫存").exists || text("加成").exists, "不用難的詞")
        shot("489-紀念品店-有貨")

        tap("museum-lot-restock-all") { label("museum-lot-stock").contains("6／6") }
        XCTAssertTrue(any("museum-lot-full").waitForExistence(timeout: patience), "放滿了要說")
        shot("490-紀念品店-放滿")

        reach("museum-lot-upgrade")
        tap("museum-lot-upgrade") { label("museum-lot-level").contains("2 級") }
        shot("491-紀念品店-升 2 級")

        reach("museum-lot-change-lounge")
        tap("museum-lot-change-lounge") { app.alerts.firstMatch.exists }
        XCTAssertTrue(text("等級留著").exists && text("退回").exists, "確認要說等級留著、貨會退回")
        shot("492-空地-改蓋確認")
        app.alerts.firstMatch.buttons["改蓋"].tap()
        XCTAssertTrue(any("museum-lot-now").waitForExistence(timeout: patience), "改成休息區了")
        XCTAssertTrue(wait("museum-lot-level", contains: "2 級"), "等級留著")
        shot("493-休息區-改蓋之後")
    }

    /// 沒貨、手上也沒有貨：說記哪一類的帳會拿到。休息區：寫現在讓別的店多賣多少。
    func testOutOfStockAndLounge() {
        launch("lotsOut")
        enterMuseum()
        collectIfDue()
        goHall(0)
        shot("508-館-淺海館休息區")
        goHall(1)
        shot("509-館-珊瑚館小吃部沒貨")
        openFacility()
        reach("museum-lot-row-1")
        XCTAssertTrue(label("museum-lot-row-1").contains("沒貨"), "沒貨要在那一列看得到")
        shot("494-設施-休息區和沒貨的店")

        openLot(1)
        XCTAssertTrue(wait("museum-lot-open", contains: "沒貨"))
        XCTAssertTrue(wait("museum-lot-no-goods", contains: "記吃喝的帳"), "手上沒海藻，要說去哪裡拿")
        XCTAssertFalse(any("museum-lot-restock-one").exists, "沒貨可補就沒有補貨的按鈕")
        shot("495-小吃部-沒貨")
        closeLot()

        openLot(0)
        XCTAssertTrue(wait("museum-lot-now", contains: "10%"), "休息區 2 級，每間店多賣 10%")
        XCTAssertFalse(any("museum-lot-stock").exists, "休息區不用貨")
        shot("496-休息區")
    }

    func testLotsLookDark() {
        launch("lots", extra: ["-forceDark"])
        enterMuseum()
        collectIfDue()
        XCTAssertTrue(any("museum-facility").waitForExistence(timeout: patience))
        shot("497-館-有空地可以蓋-深色")
        goHall(0)
        shot("510-館-淺海館-深色")
        openFacility()
        reach("museum-lot-row-1")
        shot("498-設施-空地-深色")
        openLot(1)
        shot("499-空地-三選一-深色")
        closeLot()
        openLot(0)
        shot("500-紀念品店-深色")
    }

    func testLotsLookLargeType() {
        launch("lots", extra: large)
        enterMuseum()
        collectIfDue()
        shot("511-館-大字")
        openFacility()
        reach("museum-lot-row-1")
        shot("501-設施-空地-大字")
        openLot(1)
        shot("502-空地-三選一-大字")
        closeLot()
        openLot(0)
        shot("503-紀念品店-大字")
        reach("museum-lot-upgrade")
        shot("504-紀念品店-大字-升級")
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
