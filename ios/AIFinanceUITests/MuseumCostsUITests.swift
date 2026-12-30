import XCTest

/// 開銷和設施：館上面那一條「下一樣」、設施的視窗（今天的門票怎麼算、各館的空地、員工、全館的設施一樣一列）、第一次有開銷的說明。
/// 空地（紀念品店、小吃部、休息區）的視窗、員工（請人、培訓、請走、薪水）也在這裡測。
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

    /// 整個設施視窗：那一條旁邊的小圓鈕。那一條都做到底了就沒有小圓鈕，按那一條自己。
    private func openFacility() {
        enterMuseum()
        let all = any("museum-facility-all").waitForExistence(timeout: 5)
        tap(all ? "museum-facility-all" : "museum-facility", opens: "museum-facility-close")
    }

    /// 設施視窗裡點一樣設施那一列，開它的視窗。
    private func openDetail(_ facility: String) {
        reach("museum-facility-row-\(facility)")
        tap("museum-facility-row-\(facility)", opens: "museum-facility-detail-close")
    }

    private func closeDetail() {
        tapAway("museum-facility-detail-close")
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

    // MARK: - 員工（截圖從 512 起）

    // 示範 staff：一位都還沒請，館上面那一條是「可以請採購員了」。
    // staffOn：售票員 2 級、飼育員 1 級、採購員 1 級在職，導覽員 2 級請走了；打開 app 才換日，售票員代收、採購員補一份。
    // 員工的視窗從設施視窗裡那一區進去。

    private func openStaff(_ kind: String) {
        reach("museum-staff-row-\(kind)")
        tap("museum-staff-row-\(kind)", opens: "museum-staff-close")
    }

    private func closeStaff() {
        tapAway("museum-staff-close")
        XCTAssertTrue(any("museum-facility-close").waitForExistence(timeout: patience), "關掉員工要回到設施")
    }

    /// 員工那一區四列都還沒請；請採購員、培訓到 2 級、請走（要確認）、請回來等級留著，門票照價錢扣。
    func testStaffHireTrainDismissAndBack() throws {
        launch("staff")
        enterMuseum()
        collectIfDue()
        XCTAssertTrue(wait("museum-facility", contains: "採購員"), "館上面那一條要說請採購員")
        shot("512-館-可以請採購員")
        let before = try readNumber("museum-tickets")

        // 按那一條：它說的是採購員，直接開採購員的視窗，不經過整個設施視窗。
        tap("museum-facility", opens: "museum-staff-close")
        XCTAssertFalse(any("museum-facility-close").exists, "直接開員工的視窗")
        XCTAssertTrue(wait("museum-staff-level", contains: "還沒請"))
        shot("513-館-按那一條直接開採購員")
        tapAway("museum-staff-close")

        openFacility()
        XCTAssertFalse(any("museum-bill-salary").exists, "還沒請人，結算單沒有薪水那一行")
        reach("museum-staff-row-buyer")
        for kind in ["clerk", "keeper", "guide", "buyer"] {
            XCTAssertTrue(label("museum-staff-row-\(kind)").contains("還沒請"), "\(kind) 還沒請")
            XCTAssertTrue(label("museum-staff-row-\(kind)").contains("薪水"), "\(kind) 要寫薪水")
        }
        XCTAssertFalse(text("欠").exists, "不說負債")
        shot("514-設施-員工四列")

        openStaff("buyer")
        XCTAssertTrue(wait("museum-staff-level", contains: "還沒請"))
        XCTAssertTrue(any("museum-staff-go").isEnabled, "門票夠，可以請")
        shot("515-採購員-還沒請")
        tap("museum-staff-go") { label("museum-staff-level").contains("1 級") }
        XCTAssertFalse(any("museum-staff-go").exists, "請了就沒有請人那一顆")
        shot("516-採購員-請來了")

        reach("museum-staff-train")
        XCTAssertEqual(numbers(in: label("museum-staff-salary-next")), [2, 3], "薪水從 2 張變 3 張")
        tap("museum-staff-train") { label("museum-staff-level").contains("2 級") }
        shot("517-採購員-培訓到 2 級")

        reach("museum-staff-dismiss")
        tap("museum-staff-dismiss") { app.alerts.firstMatch.exists }
        XCTAssertTrue(text("不退門票").exists && text("等級留著").exists, "確認要說不退門票、等級留著")
        shot("518-採購員-請走確認")
        app.alerts.firstMatch.buttons["請走"].tap()
        XCTAssertTrue(wait("museum-staff-level", contains: "已請走"), "請走了")
        shot("519-採購員-請走之後")
        tap("museum-staff-go") { label("museum-staff-level").contains("2 級") }
        shot("520-採購員-請回來等級留著")

        closeStaff()
        XCTAssertTrue(wait("museum-staff-row-buyer", contains: "2 級"), "設施那一列跟著變")
        expect("museum-bill-salary", 3, "請了採購員 2 級，結算單多一行薪水 3 張")
        closeFacility()
        expect("museum-tickets", before - 400, "請人 100、培訓 200、請回來 100")
        shot("521-館-請完採購員")
    }

    /// 有售票員：打開就換日，門票已經收進來，沒有收門票那一顆，主按鈕是記一筆。結算單多薪水一行，數字對得起來。
    /// 請走的導覽員請回來，薪水跟著變多。
    func testClerkCollectsAndBillHasSalary() throws {
        launch("staffOn")
        enterMuseum()
        // 上面那一句只留幾秒，慢的機器不一定趕得上，所以只拍不認；認的是設施視窗裡留著的那一句。
        _ = poll(6) { label("museum-note").contains("售票員") }
        shot("522-館-售票員代收的那一句")
        XCTAssertFalse(any("museum-collect").exists, "售票員收過了，沒有門票等著收")
        XCTAssertTrue(any("museum-entry").waitForExistence(timeout: patience), "主按鈕是記一筆，不會卡住")

        openFacility()
        let sold = try readNumber("museum-bill-sold")
        let shop = try readNumber("museum-bill-shop")
        let feed = try readNumber("museum-bill-feed")
        let power = try readNumber("museum-bill-power")
        let salary = try readNumber("museum-bill-salary")
        XCTAssertEqual(salary, 10, "售票員 2 級 5、飼育員 3、採購員 2")
        XCTAssertGreaterThan(shop, 0, "採購員會補貨，紀念品店照算")
        expect("museum-bill-net", sold + shop - feed - power - salary, "實收是門票加店賣的，扣掉飼料、水電、薪水")
        shot("523-設施-結算單有薪水")

        reach("museum-staff-row-guide")
        let report = label("museum-staff-report")
        XCTAssertTrue(report.contains("售票員幫你收了"), "要說售票員收了幾張：\(report)")
        XCTAssertTrue(report.contains("採購員補了 1 份貨"), "要說採購員補了幾份：\(report)")
        XCTAssertTrue(label("museum-staff-row-clerk").contains("2 級"))
        XCTAssertTrue(label("museum-staff-row-guide").contains("已請走"))
        XCTAssertTrue(label("museum-lot-row-0").contains("採購員會補"), "沒貨但採購員會補：\(label("museum-lot-row-0"))")
        shot("524-設施-員工在職和請走")

        openStaff("guide")
        XCTAssertTrue(wait("museum-staff-level", contains: "已請走"))
        shot("525-導覽員-已請走")
        tap("museum-staff-go") { label("museum-staff-level").contains("2 級") }
        shot("526-導覽員-請回來")
        closeStaff()
        expect("museum-bill-salary", 16, "導覽員 2 級回來，薪水多 6 張")

        openStaff("keeper")
        XCTAssertTrue(wait("museum-staff-level", contains: "1 級"))
        shot("527-飼育員-在職")
    }

    /// 有員工的時候記一筆，今天卡說的還是實收。只拍，字放不下時那一句會收起來，不認字。
    func testTodayCardWithSalary() {
        launch("staffOn")
        enterMuseum()
        openEntry()
        fillEntry("120", category: "飲食")
        saveEntry()
        XCTAssertTrue(text("今天記過了").waitForExistence(timeout: patience), "記過了，下面那張卡說明天有幾張門票")
        shot("528-館-有員工記完一筆")
    }

    func testStaffLooksDark() {
        launch("staffOn", extra: ["-forceDark"])
        enterMuseum()
        XCTAssertTrue(any("museum-facility").waitForExistence(timeout: patience))
        shot("529-館-有員工-深色")
        openFacility()
        reach("museum-staff-row-buyer")
        shot("530-設施-員工-深色")
        openStaff("clerk")
        shot("531-售票員-深色")
    }

    func testStaffLooksLargeType() {
        launch("staff", extra: large)
        enterMuseum()
        collectIfDue()
        openFacility()
        reach("museum-staff-row-buyer")
        shot("532-設施-員工-大字")
        openStaff("keeper")
        shot("533-飼育員-大字")
    }

    /// 第一次能請人說一次，按「看員工」開設施的視窗。
    func testStaffNoteOpensFacility() {
        launch("mid", extra: ["-staffNotice"])
        let alert = app.alerts.firstMatch
        XCTAssertTrue(alert.waitForExistence(timeout: patience), "開了第二間館，要說一次可以請人")
        XCTAssertTrue(text("售票員").exists && text("薪水").exists, "說明要講請誰、要付薪水")
        XCTAssertFalse(text("欠").exists, "不說負債")
        shot("534-第一次能請人的說明")
        alert.buttons["看員工"].tap()
        XCTAssertTrue(any("museum-facility-close").waitForExistence(timeout: patience), "按了要開設施的視窗")
        XCTAssertTrue(any("museum-staff").exists, "設施裡要有員工那一區")
        shot("535-說明之後-設施的員工")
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
