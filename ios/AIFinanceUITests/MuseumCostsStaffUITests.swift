import XCTest

/// 員工（售票員、飼育員、導覽員、採購員）：請人、培訓、請走、薪水、換日後那一句、第一次能請人的說明。截圖從 512 起。
/// 規則對不對在 FinanceCore 的 MuseumStaffTests，這裡看畫面接對了沒。
final class MuseumCostsStaffUITests: MuseumCostsCase {
    // 示範 staff：一位都還沒請，館上面那一條是「可以請採購員了」。
    // staffOn：售票員 2 級、飼育員 1 級、採購員 1 級在職，導覽員 2 級請走了；打開 app 才換日，售票員代收、採購員補一份。
    // 員工的視窗從設施視窗裡那一區進去。

    /// 員工那一區四列都還沒請；請採購員、培訓到 2 級、請走（要確認）、請回來等級留著，門票照價錢扣。
    func testStaffHireTrainDismissAndBack() throws {
        launch("staff", extra: ["-museumSlowNote"])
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
        XCTAssertTrue(wait("museum-staff-note", contains: "來上班了"), "做完要說一句")
        XCTAssertFalse(any("museum-staff-go").exists, "請了就沒有請人那一顆")
        shot("516-採購員-請來了")

        reach("museum-staff-train")
        XCTAssertEqual(numbers(in: label("museum-staff-salary-next")), [2, 3], "薪水從 2 張變 3 張")
        tap("museum-staff-train") { label("museum-staff-level").contains("2 級") }
        XCTAssertTrue(wait("museum-staff-note", contains: "升到 2 級了"), "做完要說一句")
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
}
