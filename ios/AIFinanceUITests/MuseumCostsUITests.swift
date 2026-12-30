import XCTest

/// 開銷和設施：館上面那一條「下一樣」、設施的視窗（今天的門票怎麼算、各館的空地、員工、全館的設施一樣一列）、第一次有開銷的說明。
/// 空地的視窗在 MuseumCostsLotsUITests，員工在 MuseumCostsStaffUITests，共用的動作在 MuseumCostsCase。
/// 規則對不對在 FinanceCore 的 MuseumCostTests，這裡看畫面接對了沒，順便拍給人看（截圖從 470 起）。
/// 示範的 mid、rich 缸都超過 3 個，打開就有開銷。說明平常不出，要看的帶 -costsNotice。
final class MuseumCostsUITests: MuseumCostsCase {
    // MARK: - 設施

    /// 今天的門票：實收是門票扣掉飼料和水電。過濾機房升一級，水電照寫的變少，門票和材料有扣。
    func testBillAndUpgradeFilter() throws {
        launch("mid", extra: ["-museumSlowNote"])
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

        XCTAssertTrue(label("museum-facility-row-filter").contains("還沒升級"), "清單那一列寫還沒升級")
        openDetail("filter")
        XCTAssertTrue(wait("museum-facility-filter-level", contains: "還沒升級"), "還沒升級")
        let line = label("museum-facility-filter-power")
        let figures = numbers(in: line)
        XCTAssertEqual(figures.first, power, "水電現在幾張要跟上面那張一樣：\(line)")
        let after = try XCTUnwrap(figures.last, "要寫升級後幾張：\(line)")
        XCTAssertLessThan(after, power, "升級後水電要變少")
        shot("472-設施-過濾機房")

        tap("museum-facility-filter-go") { label("museum-facility-filter-level").contains("1 級") }
        XCTAssertTrue(wait("museum-facility-detail-note", contains: "升到 1 級了"), "做完要說一句")
        shot("473-設施-升級之後")
        closeDetail()
        XCTAssertTrue(wait("museum-facility-row-filter", contains: "1 級"), "清單那一列跟著變")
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
        reach("museum-facility-row-pool")
        shot("478-設施-深色-全館的設施")
        openDetail("filter")
        shot("536-過濾機房-深色")
    }

    func testLooksLargeType() {
        launch("mid", extra: large)
        enterMuseum()
        XCTAssertTrue(any("museum-facility").waitForExistence(timeout: patience))
        shot("479-館-大字")
        openFacility()
        shot("480-設施-大字")
        reach("museum-facility-row-booth")
        shot("481-設施-大字-全館的設施")
        openDetail("booth")
        shot("537-售票亭-大字")
    }

    // MARK: - 後面四樣設施（截圖從 538 起）

    // 示範 late：開到第 5 館，飼料間 1 級、導覽板 2 級、繁殖室 2 級（3 隻小魚在等）、表演池 1 級，今天開館就是特展日。
    // lateQuiet：這一週的特展辦過了，繁殖室沒有小魚在等。oneHall：只開淺海館，還不能請人。

    /// 六樣設施一樣一列；特展日的結算單多一行，幾行加起來是實收；飼料間升一級，門票照價錢扣。
    func testLateFacilityListBillAndPantryUpgrade() throws {
        launch("late")
        enterMuseum()
        collectIfDue()
        openEntry()
        fillEntry("120", category: "飲食")
        saveEntry()
        XCTAssertTrue(any("museum-tickets").waitForExistence(timeout: patience))
        XCTAssertTrue(any("museum-today-show").waitForExistence(timeout: patience), "今天卡要有特展日的小標")
        shot("538-館-特展日記完一筆")
        let before = try readNumber("museum-tickets")

        openFacility()
        let sold = try readNumber("museum-bill-sold")
        let show = try readNumber("museum-bill-show")
        let shop = try readNumber("museum-bill-shop")
        let feed = try readNumber("museum-bill-feed")
        let power = try readNumber("museum-bill-power")
        let salary = try readNumber("museum-bill-salary")
        XCTAssertGreaterThan(show, 0, "今天是特展日，要有特展多賣的")
        expect("museum-bill-net", sold + show + shop - feed - power - salary, "門票加特展加店，扣掉飼料、水電、薪水")
        XCTAssertTrue(any("museum-bill-board").exists, "導覽板多賣的要註明含在門票那一行")
        shot("539-設施-特展日的結算單")

        reach("museum-facility-row-pool")
        for facility in ["booth", "filter", "pantry", "board", "nursery", "pool"] {
            XCTAssertTrue(label("museum-facility-row-\(facility)").contains("級"), "\(facility) 要寫幾級")
        }
        XCTAssertFalse(text("欠").exists, "不說負債")
        shot("540-設施-全館的設施六列")

        openDetail("pantry")
        XCTAssertTrue(wait("museum-facility-pantry-level", contains: "1 級"))
        shot("541-飼料間")
        reach("museum-facility-pantry-go")
        tap("museum-facility-pantry-go") { label("museum-facility-pantry-level").contains("2 級") }
        shot("542-飼料間-升到 2 級")
        closeDetail()
        XCTAssertTrue(wait("museum-facility-row-pantry", contains: "2 級"), "清單那一列跟著變")

        openDetail("board")
        XCTAssertTrue(wait("museum-facility-board-today", contains: "多賣"), "導覽板要寫今天多賣幾張")
        shot("543-導覽板")
        closeDetail()
        closeFacility()
        expect("museum-tickets", before - 300, "飼料間 2 級扣 300 張門票")
    }

    /// 繁殖室：滿了要說；第一隻放進缸、第二隻收起來，剩一隻。表演池：今天是特展日。
    func testNurseryBabiesAndShowDay() {
        launch("late")
        enterMuseum()
        collectIfDue()
        openFacility()
        openDetail("nursery")
        XCTAssertTrue(wait("museum-nursery-count", contains: "3 隻"), "三隻在等")
        XCTAssertTrue(wait("museum-nursery-next", contains: "接走一隻"), "滿了，接走才會再生")
        shot("544-繁殖室-滿了")
        reach("museum-baby-place-0")
        tap("museum-baby-place-0") {
            self.app.descendants(matching: .any)
                .matching(NSPredicate(format: "identifier BEGINSWITH %@", "museum-baby-tank-")).firstMatch.exists
        }
        shot("545-繁殖室-選一個缸")
        let tank = app.descendants(matching: .any)
            .matching(NSPredicate(format: "identifier BEGINSWITH %@", "museum-baby-tank-")).firstMatch
        tap(tank.identifier) { label("museum-nursery-count").contains("2 隻") }
        shot("546-繁殖室-放進缸之後")
        tap("museum-baby-store-0") { label("museum-nursery-count").contains("1 隻") }
        XCTAssertFalse(label("museum-nursery-next").contains("接走一隻"), "有位子了")
        shot("547-繁殖室-收起來之後")
        closeDetail()

        openDetail("pool")
        XCTAssertTrue(wait("museum-show-status", contains: "這週還沒辦特展"), "還沒記帳：今天開館就是特展日")
        shot("548-表演池-今天開館就是特展日")
    }

    /// 特展辦過了寫下一場；繁殖室沒有小魚時寫再開館幾天；立體畫面第五館的標籤點了直接開設施的視窗。
    func testLateQuietAndTags() {
        launch("lateQuiet")
        enterMuseum()
        collectIfDue()
        XCTAssertFalse(any("museum-today-show").exists, "這週辦過了，今天卡沒有特展日的小標")
        goHall(0)
        XCTAssertTrue(any("museum-facility-tag-booth").waitForExistence(timeout: patience), "淺海館要有售票亭的標籤")
        shot("549-館-淺海館的設施標籤")
        goHall(4)
        XCTAssertTrue(any("museum-facility-tag-pool").waitForExistence(timeout: patience), "深海館要有表演池的標籤")
        shot("550-館-深海館的設施標籤")
        tap("museum-facility-tag-nursery", opens: "museum-facility-detail-close")
        XCTAssertFalse(any("museum-facility-close").exists, "直接開繁殖室的視窗")
        XCTAssertTrue(wait("museum-nursery-next", contains: "再開館 4 天"))
        shot("551-繁殖室-沒有小魚")
        closeDetail()
        tap("museum-facility-tag-pool", opens: "museum-facility-detail-close")
        XCTAssertTrue(wait("museum-show-status", contains: "辦過了"), "這週辦過了，要寫下一場")
        shot("552-表演池-這週辦過了")
    }

    func testLateLooksDarkAndLarge() {
        launch("late", extra: ["-forceDark"])
        enterMuseum()
        collectIfDue()
        goHall(4)
        shot("553-館-深海館有小魚在等-深色")
        openFacility()
        reach("museum-facility-row-pool")
        shot("554-設施-全館的設施-深色")
        openDetail("nursery")
        shot("555-繁殖室-深色")

        launch("late", extra: large)
        enterMuseum()
        collectIfDue()
        openFacility()
        reach("museum-facility-row-pool")
        shot("556-設施-全館的設施-大字")
        openDetail("nursery")
        shot("557-繁殖室-大字")
    }

    /// 只開淺海館：員工那一區只有一句；還不能蓋的設施寫開到第幾館。那一條說的是空地，按了直接開空地的視窗。
    func testOneHallStaffLockedAndChipOpensLot() {
        launch("oneHall")
        enterMuseum()
        collectIfDue()
        openFacility()
        reach("museum-staff-locked")
        XCTAssertTrue(wait("museum-staff-locked", contains: "第二間館"), "還不能請人只寫一句")
        shot("558-設施-還沒開第二間館的員工區")
        reach("museum-facility-row-pool")
        XCTAssertTrue(label("museum-facility-row-board").contains("開到第 3 館"), "導覽板要開到第 3 館")
        XCTAssertTrue(label("museum-facility-row-pool").contains("開到第 5 館"), "表演池要開到第 5 館")
        shot("559-設施-還不能蓋的設施")
        openDetail("pool")
        shot("560-表演池-還不能蓋")
        closeDetail()
        closeFacility()

        launch("lots")
        enterMuseum()
        collectIfDue()
        XCTAssertTrue(wait("museum-facility", contains: "空地"), "那一條說的是空地")
        tap("museum-facility", opens: "museum-lot-close")
        XCTAssertFalse(any("museum-facility-close").exists, "直接開空地的視窗")
        shot("561-館-按那一條直接開空地")
    }

    /// 那一條說的是一樣設施，按了直接開那一樣的視窗，不經過整個設施視窗。
    /// 示範 lotsOut：空地都蓋了、一位都還沒請，最便宜的下一樣是設施（FinanceCore 的 MuseumDemoTests 有驗）。
    func testChipOpensFacilityDetail() {
        launch("lotsOut")
        enterMuseum()
        collectIfDue()
        XCTAssertTrue(any("museum-facility").waitForExistence(timeout: patience), "館上面要有那一條")
        XCTAssertFalse(label("museum-facility").contains("空地"), "那一條說的是設施")
        tap("museum-facility", opens: "museum-facility-detail-close")
        XCTAssertFalse(any("museum-facility-close").exists, "直接開那一樣設施的視窗")
        shot("562-館-按那一條直接開設施")
        closeDetail()
        XCTAssertTrue(any("museum-tickets").waitForExistence(timeout: patience), "關掉回到館")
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
