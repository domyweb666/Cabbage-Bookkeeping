import XCTest

/// 館裡花東西的視窗：布置缺什麼、怎麼拿、自選材料要自己選才補、每一種現在有幾個和稱號；換招牌的清單；收藏的兩格。
/// 截圖 670 到 694。換材料的視窗在 MuseumSwapUITests。
final class MuseumNeedsTests: MuseumUITestCase {
    /// 等視窗升完、鏡頭停好再拍。
    private func shot(_ name: String) {
        Thread.sleep(forTimeInterval: 2)
        let attachment = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }

    // MARK: - 布置

    /// 剛接手：手上只有 6 份自選材料，修海藻林要 6 份。沒選要補就不能修，選了才扣自選材料。
    /// 提示那一句（修好了，是海藻林…）在視窗後面，視窗開著讀不到，所以看結果：視窗換成那一缸、缸位變成海藻林。
    func testFreeMaterialsNeedAChoice() throws {
        launch("start", pastIntro: true)
        let food = try held("海藻")
        let free = try held("自選材料")
        XCTAssertEqual(food, 0, "剛接手沒有海藻")
        XCTAssertEqual(free, 6, "倉庫那一箱是 6 份自選材料")
        let broken = brokenSite()
        XCTAssertTrue(label(broken).contains("可以布置了"), "自選材料補得起，缸位要說可以修")

        openSite(broken, "museum-build-go")
        XCTAssertTrue(app.staticTexts["布置"].exists, "視窗標題是布置")
        XCTAssertTrue(text("要布置成哪一種").exists)
        XCTAssertTrue(any("museum-build-food").isSelected, "一打開選的是缺最少的那一種")
        XCTAssertTrue(text("份海藻，記吃喝的帳會拿到").exists, "要說還差幾份、怎麼拿")
        XCTAssertFalse(any("museum-build-go").isEnabled, "沒選要補就不能修")
        XCTAssertTrue(wait("museum-build-fill", contains: "用 \(free) 份自選材料補"), "按之前就要看得到會扣幾份")
        XCTAssertFalse(label("museum-build-fill").contains("換"), "只有用自選材料補，不會拿別種去換")
        shot("670-布置-差幾份可以補")

        reach("museum-build-fill")
        tap("museum-build-fill") { any("museum-build-go").isEnabled }
        XCTAssertTrue(wait("museum-pay", contains: "自選材料 \(free) 份"), "修之前寫這次付什麼")
        shot("671-布置-選了要補")

        tap("museum-build-go", opens: "museum-tank-close")
        closeTank()
        expectHeld("自選材料", 0, "選了才扣自選材料")
        XCTAssertTrue(wait(broken, contains: "海藻林"), "修好了是海藻林")
    }

    /// 每一種寫現在有幾個，下面一句稱號的提示，沒有隔壁加減那一句。材料不夠也補不起時不問要不要補。
    func testBuildSheetSaysHowManyAndTitle() {
        launch("mid")
        goHall(1)
        openSite(brokenSite(), "museum-build-go")
        for kind in ["food", "ride", "fun", "shop"] {
            XCTAssertTrue(wait("museum-build-\(kind)", contains: "現在有"), "\(kind) 要寫現在有幾個")
        }
        XCTAssertTrue(text("館就有稱號").exists, "下面有稱號那一句")
        XCTAssertFalse(text("隔壁").exists, "隔壁缸不再加減，不能還寫著")
        XCTAssertTrue(any("museum-build-food").isSelected, "海藻夠，一打開選海藻林")
        XCTAssertFalse(any("museum-build-fill").exists, "夠了就不問要不要補")
        shot("672-布置-材料夠")

        pickTank("ride")
        XCTAssertFalse(any("museum-build-go").isEnabled)
        XCTAssertTrue(text("份礁石，記交通的帳會拿到").exists)
        XCTAssertFalse(any("museum-build-fill").exists, "沒有自選材料，補不起就不問；別種材料不會自動拿去換")
        XCTAssertFalse(text("份海藻換").exists, "沒有拿別種換那一句")
        shot("673-布置-補不起")
        tapAway("museum-build-close")
    }

    // MARK: - 缸內、開館

    func testNeedsInTankAndHall() {
        launch("start", pastIntro: true)
        openSite(site("海藻林"), "museum-slots")
        reach("museum-fish-V01")
        XCTAssertTrue(text("隔天就有門票收").exists, "買不起的魚要說門票怎麼拿")
        shot("674-缸內-門票不夠")
        reach("museum-upgrade")
        shot("675-缸內-變大還差什麼")
        closeTank()
        tap("museum-hall-1", opens: "museum-open")
        XCTAssertTrue(text("3 星").exists, "開珊瑚館要說幾星")
        XCTAssertFalse(text("哪一種都算").exists, "開館不收材料了")
        shot("676-開新館-還差什麼")
    }

    /// 同一種缸修在隔壁：兩缸都沒有扣人氣的標籤。
    func testSameKindNextDoorLosesNothing() {
        launch("start", pastIntro: true)
        openSite(brokenSite(), "museum-build-go")
        reach("museum-build-fill")
        tap("museum-build-fill") { any("museum-build-go").isEnabled }
        build("food")
        XCTAssertTrue(any("museum-popularity").waitForExistence(timeout: patience))
        XCTAssertFalse(text("隔壁").exists, "新修好的那一缸沒有隔壁的標籤")
        XCTAssertFalse(text("−").exists, "沒有扣分的標籤")
        shot("693-缸內-隔壁同種-新缸")
        closeTank()

        // 原本那一缸有孔雀魚和小丑魚，人氣照樣是加過的 5。
        openSite(site("人氣 5"), "museum-slots")
        XCTAssertTrue(wait("museum-popularity", contains: "人氣 5"), "隔壁多一缸同種的，人氣不會少")
        XCTAssertFalse(text("隔壁").exists)
        XCTAssertFalse(text("−").exists, "沒有扣分的標籤")
        shot("694-缸內-隔壁同種-原本那缸")
    }

    // MARK: - 換招牌

    /// 選了別缸還沒換；關掉也不會換。
    func testStarSheetCloseChangesNothing() {
        launch("mid")
        tap("museum-star", opens: "museum-star-go")
        shot("677-換招牌")
        // 不寫死第幾缸：示範的走法改了也找得到現在的招牌。
        let rule = NSPredicate(format: "identifier BEGINSWITH %@ AND label CONTAINS %@", "museum-star-", "現在的招牌")
        let row = app.descendants(matching: .any).matching(rule).firstMatch
        XCTAssertTrue(row.waitForExistence(timeout: patience), "清單上要有現在的招牌")
        let star = row.identifier
        reach(star)
        tap(star) { any(star).isSelected }
        XCTAssertFalse(any("museum-star-go").isEnabled, "已經是招牌，不用換")
        tapAway("museum-star-close")
        _ = site("今天的招牌")
    }

    // MARK: - 收藏

    func testCollectionTabs() {
        launch("mid")
        tap("museum-dex", opens: "museum-dex-total")
        XCTAssertTrue(any("collection-tab-fish").isSelected, "一打開是魚")
        shot("678-收藏-魚")
        tap("collection-tab-stickers", opens: "achievementsSummary")
        XCTAssertEqual(label("collection-tab-stickers").prefix(2), "貼紙")
        XCTAssertFalse(any("museum-dex-total").exists)
        XCTAssertTrue(wait("achievementsSummary", contains: "共 25 張"))
        shot("679-收藏-貼紙")
        tap("collection-tab-fish", opens: "museum-dex-total")
        XCTAssertFalse(label("collection-tab-stickers").contains("有新拿到的"), "看過了就不再說有新的")
        app.backButton.tap()
        XCTAssertTrue(any("museum-tickets").waitForExistence(timeout: patience), "從收藏回到館")
    }

    // MARK: - 深色、大字

    func testDark() {
        shootSheets(["-forceDark"], name: "深色", from: 680)
    }

    /// accessibility3。
    func testLargeText() {
        shootSheets(
            ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXL"], name: "大字", from: 685
        )
    }

    private func shootSheets(_ extra: [String], name: String, from first: Int) {
        launch("mid", extra: extra)
        goHall(1)
        openSite(brokenSite(), "museum-build-go")
        pickTank("ride")
        shot("\(first)-\(name)-布置")
        tapAway("museum-build-close")
        reach("museum-star")
        tap("museum-star", opens: "museum-star-go")
        shot("\(first + 1)-\(name)-換招牌")
        tapAway("museum-star-close")
        tap("museum-dex", opens: "museum-dex-total")
        shot("\(first + 2)-\(name)-收藏-魚")
        tap("collection-tab-stickers", opens: "achievementsSummary")
        shot("\(first + 3)-\(name)-收藏-貼紙")
        app.backButton.tap()
        tap("museum-hall-2", opens: "museum-open")
        shot("\(first + 4)-\(name)-開新館")
    }
}
