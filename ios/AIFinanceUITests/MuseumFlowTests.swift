import XCTest

/// 經營水族館玩一輪：記帳拿材料、收門票、蓋缸、放魚、搬家、換招牌、開館、對帳、月結、改版說明。
/// 共用的小工具在 MuseumLooksTests.swift 的 MuseumUITestCase。
/// 門票和材料都是從畫面上讀前後兩次來比；只有規則寫死的「對帳 5 份、月結 10 份」寫在這裡。
final class MuseumFlowTests: MuseumUITestCase {
    // MARK: - 主畫面

    /// 前三筆各拿一種材料，記之前說幾份就是幾份；第四筆不再拿，帳照樣記。
    func testEntriesGiveMaterialsUpToThree() throws {
        launch("start")
        let kinds = [("飲食", "海藻"), ("交通", "礁石"), ("購物", "貝殼")]
        for (category, material) in kinds {
            let before = try readNumber("museum-card", after: material)
            openEntry()
            fillEntry("120", category: category)
            XCTAssertTrue(wait("museum-entry-gain", contains: material), "選了\(category)要說拿\(material)")
            let gain = try readNumber("museum-entry-gain")
            XCTAssertGreaterThan(gain, 0)
            saveEntry()
            expect("museum-card", after: material, before + gain, "記完\(category)，\(material)要變多")
        }

        let names = ["海藻", "礁石", "珊瑚", "貝殼", "萬用材料"]
        let held = try names.map { try readNumber("museum-card", after: $0) }
        openEntry()
        fillEntry("120", category: "飲食")
        XCTAssertFalse(any("museum-entry-gain").exists, "第四筆沒有材料，那一行不出現")
        saveEntry()
        expect("monthTotal", 480, "四筆都要記到")
        XCTAssertEqual(try names.map { try readNumber("museum-card", after: $0) }, held, "第四筆不再拿材料")
    }

    func testNoSpendDay() throws {
        launch("start")
        let before = try readNumber("museum-card", after: "萬用材料")
        reach("museum-no-spend")
        let gain = try XCTUnwrap(numbers(in: text("份萬用材料").label).first, "那一列要寫拿幾份")
        tapAway("museum-no-spend")
        XCTAssertTrue(any("museum-no-spend-done").waitForExistence(timeout: patience), "按過要留著，寫記好了")
        expect("museum-card", after: "萬用材料", before + gain, "按了要拿到自選材料")

        openEntry()
        fillEntry("120", category: "飲食")
        XCTAssertFalse(any("museum-entry-gain").exists, "今天已經拿過，再記一筆不多拿")
    }

    func testCardAndMenuOpenTheSameMuseum() throws {
        launch("start")
        enterMuseum()
        let tickets = try readNumber("museum-tickets")
        _ = site("海藻林")
        XCTAssertFalse(any("museum-collect").exists, "第一天沒有門票可以收")

        showMenu()
        XCTAssertEqual(try readNumber("menu_水族館"), tickets, "選單右邊寫手上幾張門票")
        tap("menu_水族館", opens: "museum-tickets")
        expect("museum-tickets", tickets, "從選單進來是同一個館")
    }

    // MARK: - 收門票、從館裡記帳

    func testCollectOnlyOnce() throws {
        launch("mid")
        XCTAssertTrue(wait("museum-card", contains: "張門票可以收"))
        enterMuseum()
        let before = try readNumber("museum-tickets")
        let due = try readNumber("museum-collect")
        XCTAssertGreaterThan(due, 0)
        tapAway("museum-collect")
        expect("museum-tickets", before + due, "收了門票要變多")
        XCTAssertTrue(any("museum-entry").waitForExistence(timeout: patience), "收完那顆換成記一筆")

        backToHome()
        XCTAssertTrue(any("museum-card").waitForExistence(timeout: patience))
        XCTAssertFalse(label("museum-card").contains("張門票可以收"), "主畫面不再說可以收")
        enterMuseum()
        XCTAssertTrue(any("museum-entry").waitForExistence(timeout: patience))
        XCTAssertFalse(any("museum-collect").exists, "不能再收第二次")
        expect("museum-tickets", before + due, "再進來張數不變")
    }

    func testEntryFromMuseumGoesHome() throws {
        launch("mid")
        let spent = try readNumber("monthTotal")
        let before = try readNumber("museum-card", after: "海藻")
        enterMuseum()
        collectIfDue()
        tap("museum-entry", opens: "entrySave")
        fillEntry("120", category: "飲食")
        let gain = try readNumber("museum-entry-gain")
        saveEntry()
        XCTAssertTrue(disappears("museum-tickets"), "記好回主畫面，不是留在館裡")
        expect("monthTotal", spent + 120, "本月支出要加上這一筆")
        expect("museum-card", after: "海藻", before + gain, "材料要變多")
        XCTAssertTrue(wait("museum-card", contains: "明天有"), "記過了，卡片改說明天有幾張門票")
    }

    // MARK: - 蓋缸、魚、升級

    /// 蓋一缸扣門票；下一個空位付不起，要說還差什麼。
    func testBuildThenCannotAfford() throws {
        launch("mid")
        enterMuseum()
        let before = try readNumber("museum-tickets")
        let empty = site("可以蓋一缸")
        openSite(empty, "museum-build-food")
        let price = try XCTUnwrap(numbers(in: text("一缸 ").label).last, "上面要寫一缸多少")
        XCTAssertTrue(any("museum-build-food").isEnabled, "海藻夠蓋海藻林")
        tap("museum-build-food", opens: "museum-tank-close")
        closeTank()
        expect("museum-tickets", before - price, "蓋缸要扣門票")
        XCTAssertTrue(wait(empty, contains: "海藻林"), "那個缸位要變成海藻林")

        openSite(site("還不夠"), "museum-build-food")
        XCTAssertFalse(any("museum-build-food").isEnabled, "付不起就不能按")
        XCTAssertTrue(text("份海藻").exists, "要說還差幾份材料")
        XCTAssertTrue(text("門票還差").exists, "要說門票還差幾張")
        tapAway("museum-build-close")
    }

    /// 買一條、收起來、再放回去：只有買的那一次扣門票。
    func testBuyTakeAndPutBack() throws {
        launch("start")
        enterMuseum()
        let before = try readNumber("museum-tickets")
        let tank = site("海藻林")
        openSite(tank, "museum-slots")
        let used = try readNumber("museum-slots")
        let price = try XCTUnwrap(numbers(in: reach("museum-fish-D01").label).last, "沒有收起來的，按鈕寫幾張門票")
        tap("museum-fish-D01") { number("museum-slots") == used + 1 }
        closeTank()
        expect("museum-tickets", before - price, "買魚要扣門票")

        // 剛買的排在最後一條。開館送的那兩條各占一格，所以是第 used 條。
        openSite(tank, "museum-slots")
        reach("museum-take-\(used)")
        tap("museum-take-\(used)") { number("museum-slots") == used }
        reach("museum-fish-D01")
        XCTAssertTrue(wait("museum-fish-D01", contains: "放進來"), "收起來的不用再買")
        tap("museum-fish-D01") { number("museum-slots") == used + 1 }
        // 剩一格，中魚放不下。
        reach(text("還差 1 格"), "還差 1 格")
        closeTank()
        expect("museum-tickets", before - price, "收起來再放回去不扣門票")
    }

    /// 買一個造景、收起來、再放回去：只有買的那一次扣門票。放滿了其他的不能按。
    func testDecorBuyTakeAndPutBack() throws {
        launch("rich")
        enterMuseum()
        let before = try readNumber("museum-tickets")
        // 示範裡每一館的第一缸沒放造景，剛好放得下一個。
        let tank = site("人氣")
        openSite(tank, "museum-decor-slots")
        XCTAssertEqual(numbers(in: label("museum-decor-slots")), [0, 1], "小缸放得下一個，現在是空的")
        let price = try XCTUnwrap(numbers(in: reach("museum-decor-G01").label).last, "沒有收著的，按鈕寫幾張門票")
        XCTAssertTrue(any("museum-decor-G07").exists, "沉船一定在清單裡")
        tap("museum-decor-G01") { number("museum-decor-slots") == 1 }
        XCTAssertTrue(text("放滿了").waitForExistence(timeout: patience), "要說放滿了")
        for id in ["G02", "G03", "G07"] {
            XCTAssertFalse(any("museum-decor-\(id)").exists, "放滿了，\(id) 不能按")
        }
        closeTank()
        expect("museum-tickets", before - price, "買造景要扣門票")

        openSite(tank, "museum-decor-slots")
        reach("museum-decor-take-G01")
        tap("museum-decor-take-G01") { number("museum-decor-slots") == 0 }
        reach("museum-decor-G01")
        XCTAssertTrue(wait("museum-decor-G01", contains: "放進來"), "收起來的不用再買")
        tap("museum-decor-G01") { number("museum-decor-slots") == 1 }
        closeTank()
        expect("museum-tickets", before - price, "收起來再放回去不扣門票")
    }

    /// 剛開始什麼都付不起：買魚、變大、開館都要寫還差多少，按鈕不能按。
    func testShortagesAreExplained() {
        launch("start")
        enterMuseum()
        openSite(site("海藻林"), "museum-slots")
        reach("museum-fish-V01")
        XCTAssertFalse(any("museum-fish-V01").isEnabled, "門票不夠買中魚")
        XCTAssertTrue(text("門票還差").exists, "要說門票還差幾張")
        reach("museum-upgrade")
        XCTAssertFalse(any("museum-upgrade").isEnabled, "付不起就不能變大")
        XCTAssertTrue(text("份海藻").exists, "變大那一列要說還差幾份材料")
        closeTank()

        tap("museum-hall-1", opens: "museum-open")
        XCTAssertFalse(any("museum-open").isEnabled, "還不能開珊瑚館")
        XCTAssertTrue(wait("museum-open", contains: "還差"), "按鈕上要寫還差什麼")
    }

    func testUpgrade() throws {
        launch("rich")
        enterMuseum()
        let before = try readNumber("museum-tickets")
        openSite(site("人氣"), "museum-slots")
        let room = try XCTUnwrap(numbers(in: label("museum-slots")).last)
        let price = try XCTUnwrap(numbers(in: reach("museum-upgrade").label).last)
        XCTAssertTrue(any("museum-upgrade").isEnabled)
        tap("museum-upgrade") { (numbers(in: label("museum-slots")).last ?? 0) > room }
        closeTank()
        expect("museum-tickets", before - price, "變大要扣門票")
    }

    // MARK: - 搬家、招牌、開新館

    func testMoveToEmptySite() throws {
        launch("mid")
        enterMuseum()
        let tickets = try readNumber("museum-tickets")
        let old = site("海藻林")
        let new = site("空的")
        openSite(old, "museum-tank-close")
        reach("museum-move")
        tap("museum-move", opens: "museum-cancel")
        XCTAssertTrue(wait(old, contains: "這一缸"), "要搬的那一缸要標出來")
        XCTAssertTrue(wait(new, contains: "搬到這裡"))
        tap(new) { label(new).contains("人氣") }
        XCTAssertTrue(label(new).contains("海藻林"), "搬到新的缸位")
        XCTAssertTrue(wait(old, contains: "空的"), "原來的缸位空出來")
        XCTAssertFalse(any("museum-cancel").exists, "搬完就結束")
        expect("museum-tickets", tickets, "搬家不用門票")
    }

    func testChangeStar() {
        launch("mid")
        enterMuseum()
        XCTAssertTrue(text("明星沒選對").waitForExistence(timeout: patience))
        tap("museum-star", opens: "museum-cancel")
        let pick = site("選這缸")
        tap(pick) { label(pick).contains("今天的明星") }
        XCTAssertTrue(text("明星選對了").waitForExistence(timeout: patience))
        XCTAssertFalse(any("museum-star").exists, "對上了就不用再換")
    }

    func testOpenThirdHall() throws {
        launch("rich")
        enterMuseum()
        collectIfDue()
        tap("museum-hall-2", opens: "museum-open")
        let before = try readNumber("museum-tickets")
        let goal = numbers(in: label("museum-open-tickets"))
        XCTAssertEqual(goal.first, before, "進度寫的是手上的門票")
        let price = try XCTUnwrap(goal.last)
        XCTAssertTrue(any("museum-open").isEnabled, "存夠了要能開")
        tapAway("museum-open")
        expect("museum-tickets", before - price, "開館要扣門票")
        XCTAssertTrue(poll(patience) { !label("museum-hall-2").contains("還沒開") }, "洄游館要開了")
        _ = site("空的")
        XCTAssertTrue(any("museum-hall-3").waitForExistence(timeout: patience), "接著看得到下一館")
    }

    // MARK: - 對帳、月結

    func testReconcileGivesOncePerWeek() throws {
        launch("start")
        let before = try readNumber("museum-card", after: "萬用材料")
        reconcile("50000")
        XCTAssertTrue(wait("museum-reconcile-gain", contains: "萬用材料 5 份"))
        tapAway("reconcileClose")
        expect("museum-card", after: "萬用材料", before + 5, "對帳拿到的要進口袋")

        reconcile("50000")
        XCTAssertFalse(any("museum-reconcile-gain").exists, "同一週第二次不再給")
        tapAway("reconcileClose")
        expect("museum-card", after: "萬用材料", before + 5, "第二次對帳材料不變")
    }

    func testMonthCloseGivesMaterials() throws {
        launch("rich")
        let before = try readNumber("museum-card", after: "萬用材料")
        reach("museum-month")
        tap("museum-month", opens: "monthCloseDone")
        tap("monthCloseDone", opens: "monthCloseResultTitle")
        XCTAssertTrue(wait("museum-month-gain", contains: "萬用材料 10 份"))
        tapAway("monthCloseClose")
        XCTAssertTrue(disappears("museum-month"), "結過就不再出現")
        expect("museum-card", after: "萬用材料", before + 10, "月結拿到的要進口袋")
    }

    // MARK: - 更新後第一次打開

    /// 看到說明，照著去館裡：門票對得上，以前的魚放進缸不用門票。看過就不再出現。
    func testWelcomeShowsOnce() throws {
        launch("upgrade", landmark: "museum-welcome-title")
        let promised = try XCTUnwrap(numbers(in: text("現在有").label).last, "要說現在有幾張門票")
        tap("museum-welcome-go", opens: "museum-tickets")
        expect("museum-tickets", promised, "說明寫幾張，館裡就幾張")

        openSite(site("海藻林"), "museum-slots")
        let used = try readNumber("museum-slots")
        reach("museum-fish-D03")
        XCTAssertTrue(label("museum-fish-D03").contains("放進來"), "以前來過的魚不用再買")
        tap("museum-fish-D03") { number("museum-slots") == used + 1 }
        closeTank()
        expect("museum-tickets", promised, "放以前的魚不扣門票")

        backToHome()
        XCTAssertFalse(any("museum-welcome-title").waitForExistence(timeout: 10), "看過就不再出現")
        openEntry()
        fillEntry("120", category: "飲食")
        saveEntry()
        XCTAssertFalse(any("museum-welcome-title").waitForExistence(timeout: 10), "記完一筆也不再出現")
    }

    // MARK: - 看魚、圖鑑

    func testLookAtFishAndBack() throws {
        launch("mid")
        enterMuseum()
        openSite(site("人氣"), "museum-tank-close")
        tap("museum-look-open", opens: "museum-look-back")
        XCTAssertFalse(any("museum-tank-close").exists, "看魚時視窗要收起來")
        let page = try readNumber("museum-look-page")
        tap("museum-look-next") { number("museum-look-page").map { $0 != page } ?? false }
        tap("museum-look-previous") { number("museum-look-page") == page }
        tap("museum-look-back", opens: "museum-tank-close")
        closeTank()
    }

    func testDexOpensOneFish() {
        launch("mid")
        enterMuseum()
        tap("museum-dex", opens: "museum-dex-total")
        XCTAssertTrue(wait("museum-dex-total", contains: "看過"))
        reach("museum-dex-fish-D01")
        XCTAssertTrue(label("museum-dex-fish-D01").contains("孔雀魚"))
        tap("museum-dex-fish-D01", opens: "museum-dex-name")
        XCTAssertEqual(label("museum-dex-name"), "孔雀魚")
        XCTAssertTrue(wait("museum-dex-home", contains: "海藻林"))
        XCTAssertTrue(any("museum-dex-own").exists, "館裡有，要寫你有幾條")
        tapAway("museum-dex-close")
        app.navigationBars.buttons.firstMatch.tap()
        XCTAssertTrue(any("museum-tickets").waitForExistence(timeout: patience), "從圖鑑回到館")
    }

    // MARK: - 關掉水族館

    func testSwitchOffHidesMuseumButKeepsBooks() throws {
        launch("mid")
        let spent = try readNumber("monthTotal")
        openMenu("設定")
        let byID = app.switches["settings_aquarium"].firstMatch
        let toggle = byID.waitForExistence(timeout: 30) ? byID : app.switches["水族館"].firstMatch
        reach(toggle, "水族館開關")
        toggle.tap()
        if !poll(5, { toggle.value as? String == "0" }) {
            // 點在整列正中間沒切到時，改點開關本體。
            toggle.coordinate(withNormalizedOffset: CGVector(dx: 0.9, dy: 0.5)).tap()
        }
        XCTAssertTrue(poll(patience) { toggle.value as? String == "0" }, "要關得掉")

        backToHome()
        XCTAssertTrue(any("monthTotal").waitForExistence(timeout: patience))
        XCTAssertTrue(disappears("museum-card"), "主畫面沒有水族館卡片")
        XCTAssertFalse(any("museum-no-spend").exists, "也沒有今天沒花錢")
        showMenu()
        XCTAssertFalse(any("menu_水族館").exists, "選單沒有水族館")
        XCTAssertTrue(any("menu_錢對不對").exists, "對帳還在")
        tapAway("menu_紀錄")

        openEntry()
        fillEntry("120", category: "飲食")
        XCTAssertFalse(any("museum-entry-gain").exists, "關掉就不提材料")
        saveEntry()
        expect("monthTotal", spent + 120, "記帳照常")
    }
}
