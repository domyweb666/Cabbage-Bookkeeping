import XCTest

/// 經營水族館玩一輪：記帳拿材料、收門票、修缸、放魚、搬家、換招牌、開館、對帳、月結、改版說明。
/// 欠款、星等、裝修、前館長的信在 MuseumTakeoverUITests.swift。
/// 共用的小工具在 MuseumUITestCase.swift。
/// 門票和材料都是從畫面上讀前後兩次來比；只有規則寫死的「對帳 5 份、月結 10 份」寫在這裡。
final class MuseumFlowTests: MuseumUITestCase {
    // MARK: - 記帳拿材料

    /// 前三筆各拿一種材料，記之前說幾份就是幾份；第四筆不再拿，帳照樣記。
    func testEntriesGiveMaterialsUpToThree() throws {
        launch("start")
        let kinds = [("飲食", "海藻"), ("交通", "礁石"), ("購物", "貝殼")]
        for (category, material) in kinds {
            let before = try held(material)
            openEntry()
            fillEntry("120", category: category)
            XCTAssertTrue(wait("museum-entry-gain", contains: material), "選了\(category)要說拿\(material)")
            let gain = try readNumber("museum-entry-gain")
            XCTAssertGreaterThan(gain, 0)
            saveEntry()
            expectHeld(material, before + gain, "記完\(category)，\(material)要變多")
        }

        let names = ["海藻", "礁石", "珊瑚", "貝殼", "自選材料"]
        let kept = try names.map { try held($0) }
        openEntry()
        fillEntry("120", category: "飲食")
        XCTAssertFalse(any("museum-entry-gain").exists, "第四筆沒有材料，那一行不出現")
        XCTAssertTrue(any("museum-entry-full").exists, "改說今天的材料拿滿了")
        saveEntry()
        XCTAssertEqual(try names.map { try held($0) }, kept, "第四筆不再拿材料")
        backToHome()
        expect("monthTotal", 480, "四筆都要記到")
    }

    func testNoSpendDay() throws {
        launch("start")
        let before = try held("自選材料")
        let gain = try readNumber("museum-no-spend")
        tapAway("museum-no-spend")
        XCTAssertTrue(any("museum-no-spend-done").waitForExistence(timeout: patience), "按過要留著，寫記好了")
        expectHeld("自選材料", before + gain, "按了要拿到自選材料")

        openEntry()
        fillEntry("120", category: "飲食")
        XCTAssertFalse(any("museum-entry-gain").exists, "今天已經拿過，再記一筆不多拿")
    }

    // MARK: - 收門票、從館裡記帳

    func testCollectOnlyOnce() throws {
        launch("mid")
        let before = try readNumber("museum-tickets")
        let due = try readNumber("museum-collect")
        XCTAssertGreaterThan(due, 0)
        tapAway("museum-collect")
        expect("museum-tickets", before + due, "收了門票要變多")
        XCTAssertTrue(any("museum-entry").waitForExistence(timeout: patience), "收完那顆換成記一筆")

        backToHome()
        enterMuseum()
        XCTAssertTrue(any("museum-entry").waitForExistence(timeout: patience))
        XCTAssertFalse(any("museum-collect").exists, "不能再收第二次")
        expect("museum-tickets", before + due, "再進來張數不變")
    }

    /// 從館裡記一筆，記好還在館裡。
    func testEntryFromMuseumStays() throws {
        launch("mid")
        backToHome()
        let spent = try readNumber("monthTotal")
        let before = try held("海藻")
        collectIfDue()
        tap("museum-entry", opens: "entrySave")
        fillEntry("120", category: "飲食")
        let gain = try readNumber("museum-entry-gain")
        saveEntry()
        XCTAssertTrue(any("museum-dex").waitForExistence(timeout: patience), "記好要留在館裡")
        XCTAssertFalse(app.buttons["monthTitle"].exists, "不會跳去帳本")
        XCTAssertTrue(text("今天記過了").waitForExistence(timeout: patience), "記過了，下面那張卡改說明天有幾張門票")
        expectHeld("海藻", before + gain, "材料要變多")
        backToHome()
        expect("monthTotal", spent + 120, "本月支出要加上這一筆")
    }

    // MARK: - 修缸、魚、升級

    /// 修一缸扣門票；海藻用完了，下一個壞掉的缸修不成海藻林，要說還差什麼。
    func testBuildThenCannotAfford() throws {
        launch("mid")
        enterMuseum()
        let before = try readNumber("museum-tickets")
        let broken = site("可以修了")
        openSite(broken, "museum-build-food")
        let price = try XCTUnwrap(numbers(in: text("修一個要").label).last, "上面要寫修一個多少")
        pickTank("food")
        XCTAssertTrue(any("museum-build-go").isEnabled, "海藻夠修成海藻林")
        build("food")
        closeTank()
        expect("museum-tickets", before - price, "修缸要扣門票")
        XCTAssertTrue(wait(broken, contains: "海藻林"), "那個缸位要變成海藻林")

        openSite(brokenSite(), "museum-build-food")
        pickTank("food")
        XCTAssertFalse(any("museum-build-go").isEnabled, "付不起就不能按")
        XCTAssertTrue(text("份海藻，記吃喝的帳會拿到").exists, "要說還差幾份材料、怎麼拿")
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
        XCTAssertTrue(text("隔天就有門票收").exists, "要說門票還差幾張、怎麼拿")
        reach("museum-upgrade")
        XCTAssertFalse(any("museum-upgrade").isEnabled, "付不起就不能變大")
        XCTAssertTrue(text("份海藻，記吃喝的帳會拿到").exists, "變大那一列要說還差幾份材料、怎麼拿")
        XCTAssertFalse(any("museum-upgrade-fill").exists, "補了也付不起就不問要不要補")
        closeTank()

        // 開館看星等和門票，不收材料。
        tap("museum-hall-1", opens: "museum-open")
        XCTAssertFalse(any("museum-open").isEnabled, "還不能開珊瑚館")
        XCTAssertTrue(wait("museum-open", contains: "要 3 星"), "按鈕寫現在卡在哪")
        XCTAssertTrue(text("到 3 星就能開珊瑚館").exists, "要說幾星才能開")
        XCTAssertTrue(wait("museum-open-stars", contains: "現在 1 星"), "要寫現在幾星")
        XCTAssertFalse(any("museum-open-materials").exists, "開館不再收材料")
    }

    func testUpgrade() throws {
        launch("rich")
        enterMuseum()
        let before = try readNumber("museum-tickets")
        openSite(site("人氣"), "museum-slots")
        let room = try XCTUnwrap(numbers(in: label("museum-slots")).last)
        let price = try XCTUnwrap(numbers(in: reach("museum-upgrade").label).last)
        // 同一種材料不夠的話，要自己按要補才能按。
        if !any("museum-upgrade").isEnabled {
            reach("museum-upgrade-fill")
            tap("museum-upgrade-fill") { any("museum-upgrade").isEnabled }
        }
        XCTAssertTrue(any("museum-upgrade").isEnabled)
        reach("museum-upgrade")
        tap("museum-upgrade") { (numbers(in: label("museum-slots")).last ?? 0) > room }
        closeTank()
        expect("museum-tickets", before - price, "變大要扣門票")
    }

    // MARK: - 搬家、招牌、開新館

    func testMoveToEmptySite() throws {
        launch("mid")
        enterMuseum()
        let tickets = try readNumber("museum-tickets")
        // 進來停在招牌那一館（珊瑚館），有缸也有壞掉的缸。
        let old = site("人氣")
        let new = brokenSite()
        openSite(old, "museum-tank-close")
        reach("museum-move")
        tap("museum-move", opens: "museum-cancel")
        XCTAssertTrue(wait(old, contains: "這一缸"), "要搬的那一缸要標出來")
        XCTAssertTrue(wait(new, contains: "搬到這裡"))
        tap(new) { label(new).contains("人氣") }
        XCTAssertTrue(wait(old, contains: "壞掉的缸"), "原來的缸位空出來")
        XCTAssertFalse(any("museum-cancel").exists, "搬完就結束")
        expect("museum-tickets", tickets, "搬家不用門票")
    }

    func testChangeStar() {
        launch("mid")
        enterMuseum()
        XCTAssertTrue(text("招牌沒對上").waitForExistence(timeout: patience))
        tap("museum-star", opens: "museum-star-go")
        XCTAssertTrue(text("約會的人，想看有沉船的缸").exists, "要說今天的客人想看什麼")
        // 示範的沉船在珊瑚館第二缸（第 7 個缸位，從 0 數），一打開就選好對得上的那一缸。
        XCTAssertTrue(wait("museum-star-7", contains: "對得上"), "要說哪一缸對得上")
        XCTAssertTrue(any("museum-star-7").isSelected)
        tapAway("museum-star-go")
        XCTAssertTrue(wait("museum-site-7", contains: "今天的招牌"))
        XCTAssertTrue(text("招牌對了").waitForExistence(timeout: patience))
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
        XCTAssertEqual(price, 1000, "洄游館要 1000 張")
        XCTAssertTrue(wait("museum-open-stars", contains: "要 4 星"), "洄游館要 4 星")
        XCTAssertTrue(any("museum-open").isEnabled, "4 星、門票也夠，要能開")
        XCTAssertTrue(label("museum-open").contains("1,000"), "按鈕寫開館要幾張")
        tapAway("museum-open")
        expect("museum-tickets", before - price, "開館要扣門票")
        XCTAssertTrue(poll(patience) { !label("museum-hall-2").contains("還沒開") }, "洄游館要開了")
        _ = brokenSite()
        XCTAssertTrue(any("museum-hall-3").waitForExistence(timeout: patience), "接著看得到下一館")
    }

    // MARK: - 對帳、月結

    func testReconcileGivesOncePerWeek() throws {
        launch("start")
        let before = try held("自選材料")
        reconcile("50000")
        XCTAssertTrue(wait("museum-reconcile-gain", contains: "自選材料 5 份"))
        tapAway("reconcileClose")
        expectHeld("自選材料", before + 5, "對帳拿到的要進口袋")

        reconcile("50000")
        XCTAssertFalse(any("museum-reconcile-gain").exists, "同一週第二次不再給")
        tapAway("reconcileClose")
        expectHeld("自選材料", before + 5, "第二次對帳材料不變")
    }

    func testMonthCloseGivesMaterials() throws {
        launch("rich")
        let before = try held("自選材料")
        tap("museum-month", opens: "monthCloseDone")
        tap("monthCloseDone", opens: "monthCloseResultTitle")
        XCTAssertTrue(wait("museum-month-gain", contains: "自選材料 10 份"))
        tapAway("monthCloseClose")
        XCTAssertTrue(disappears("museum-month"), "結過就不再出現")
        expectHeld("自選材料", before + 10, "月結拿到的要進口袋")
    }

    // MARK: - 更新後第一次打開

    /// 先看到改版說明，關掉後才是前館長的信；門票對得上，以前的魚放進缸不用門票。兩張看過都不再出現。
    func testWelcomeShowsOnce() throws {
        launch("upgrade", extra: ["-museumIntro"], landmark: "museum-welcome-title")
        XCTAssertFalse(any("museum-letter-title").exists, "改版說明還沒關，信先不出來")
        let promised = try XCTUnwrap(numbers(in: text("現在有").label).last, "要說現在有幾張門票")
        // 說明後面就是館，要等它收掉才算按到。
        tapAway("museum-welcome-go")
        XCTAssertTrue(any("museum-letter-title").waitForExistence(timeout: patience), "說明關掉後出前館長的信")
        tapAway("museum-letter-go")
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
        enterMuseum()
        XCTAssertFalse(any("museum-letter-title").waitForExistence(timeout: 10), "信看過也不再出現")
    }

    // MARK: - 看魚、圖鑑

    func testLookAtFishAndBack() throws {
        launch("mid")
        enterMuseum()
        openSite(site("人氣"), "museum-tank-close")
        tap("museum-look-open", opens: "museum-look-back")
        XCTAssertTrue(disappears("museum-tank-close"), "看魚時視窗要收起來")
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
        XCTAssertTrue(wait("museum-dex-total", contains: "見過"))
        reach("museum-dex-fish-D01")
        XCTAssertTrue(label("museum-dex-fish-D01").contains("孔雀魚"))
        tap("museum-dex-fish-D01", opens: "museum-dex-name")
        XCTAssertEqual(label("museum-dex-name"), "孔雀魚")
        XCTAssertTrue(wait("museum-dex-home", contains: "海藻林"))
        XCTAssertTrue(any("museum-dex-own").exists, "館裡有，要寫你有幾條")
        tapAway("museum-dex-close")
        app.backButton.tap()
        XCTAssertTrue(any("museum-dex").waitForExistence(timeout: patience), "從收藏回到館")
    }

    // MARK: - 關掉水族館

    func testSwitchOffHidesMuseumButKeepsBooks() throws {
        launch("mid")
        backToHome()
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
        XCTAssertTrue(disappears("tab-museum"), "分頁列沒有水族館")
        XCTAssertFalse(any("museum-tickets").exists, "帳本上面也沒有資源列")
        openMenu("設定")
        XCTAssertTrue(any("reconcileRow").exists, "對帳還在")
        XCTAssertTrue(any("achievementsRow").exists, "沒有館可以進，成就改放設定頁")
        backToHome()

        openEntry()
        fillEntry("120", category: "飲食")
        XCTAssertFalse(any("museum-entry-gain").exists, "關掉就不提材料")
        saveEntry()
        expect("monthTotal", spent + 120, "記帳照常")
    }
}
