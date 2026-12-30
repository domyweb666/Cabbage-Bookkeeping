import XCTest

/// 空地（紀念品店、小吃部、休息區）的視窗：三選一、蓋、補貨、升級、改蓋、沒貨。截圖從 483 起。
/// 規則對不對在 FinanceCore 的 MuseumLotTests，這裡看畫面接對了沒。
final class MuseumCostsLotsUITests: MuseumCostsCase {
    // 示範 lots：淺海館是紀念品店（2 份貨），珊瑚館的空地蓋得起。lotsOut：淺海館休息區 2 級，珊瑚館小吃部沒貨、手上沒海藻。
    // 空地的視窗從設施視窗裡那一區進去，不靠立體畫面。

    /// 結算單多一行店賣的；空地三選一，選小吃部蓋下去，剛蓋好沒貨，補一份就有貨。
    func testLotChoicesAndBuild() throws {
        launch("lots", extra: ["-museumSlowNote"])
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
        XCTAssertTrue(wait("museum-lot-note", contains: "小吃部蓋好了"), "做完要說一句")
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
}
