import XCTest

/// 館裡花東西的視窗：缺什麼、怎麼拿、自選材料要自己選才補；換招牌的清單；收藏的兩格。截圖 670 到 689。
final class MuseumNeedsTests: MuseumUITestCase {
    /// 等視窗升完、鏡頭停好再拍。
    private func shot(_ name: String) {
        Thread.sleep(forTimeInterval: 2)
        let attachment = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }

    // MARK: - 蓋缸

    /// 剛開館：海藻 4 份、自選材料 2 份，蓋海藻林要 6 份。沒選要補就不能蓋，選了才扣自選材料。
    func testFreeMaterialsNeedAChoice() throws {
        launch("start")
        let food = try held("海藻")
        let free = try held("自選材料")
        let empty = site("空的")
        XCTAssertFalse(label(empty).contains("可以蓋一缸"), "要拿自選材料補才蓋得起，不算蓋得起")

        openSite(empty, "museum-build-go")
        XCTAssertTrue(any("museum-build-food").isSelected, "一打開選的是缺最少的那一種")
        XCTAssertTrue(text("份海藻，記吃喝的帳會拿到").exists, "要說還差幾份、怎麼拿")
        XCTAssertFalse(any("museum-build-go").isEnabled, "沒選要補就不能蓋")
        XCTAssertTrue(wait("museum-build-fill", contains: "用 \(free) 份自選材料補"), "按之前就要看得到會扣幾份")
        shot("670-蓋缸-差幾份可以補")

        reach("museum-build-fill")
        tap("museum-build-fill") { any("museum-build-go").isEnabled }
        XCTAssertTrue(wait("museum-pay", contains: "自選材料 \(free) 份"), "蓋之前寫這次付什麼")
        XCTAssertTrue(label("museum-pay").contains("海藻 \(food) 份"))
        shot("671-蓋缸-選了要補")

        tap("museum-build-go", opens: "museum-tank-close")
        closeTank()
        expectHeld("自選材料", 0, "選了才扣自選材料")
        expectHeld("海藻", 0, "手上的海藻也用掉")
        XCTAssertTrue(wait(empty, contains: "海藻林"))
    }

    /// 同一種夠就直接付。別的種類拿別種換也要自己選，換一種缸就重新選。
    func testSwapNeedsAChoice() {
        launch("mid")
        openSite(site("可以蓋一缸"), "museum-build-go")
        XCTAssertTrue(any("museum-build-go").isEnabled, "海藻夠，直接蓋")
        XCTAssertFalse(any("museum-build-fill").exists, "夠了就不問要不要補")
        shot("672-蓋缸-材料夠")

        pickTank("ride")
        XCTAssertFalse(any("museum-build-go").isEnabled)
        XCTAssertTrue(text("份礁石，記交通的帳會拿到").exists)
        XCTAssertTrue(wait("museum-build-fill", contains: "份海藻換"), "要說拿什麼換")
        reach("museum-build-fill")
        tap("museum-build-fill") { any("museum-build-go").isEnabled }

        pickTank("shop")
        XCTAssertFalse(any("museum-build-go").isEnabled)
        XCTAssertFalse(any("museum-build-fill").exists, "換了也不夠，就不問")
        XCTAssertTrue(text("份貝殼，記購物的帳會拿到").exists)
        shot("673-蓋缸-補了也不夠")
        pickTank("ride")
        XCTAssertFalse(any("museum-build-go").isEnabled, "換過別種，要不要補重新選")
        tapAway("museum-build-close")
    }

    // MARK: - 缸內、開館

    func testNeedsInTankAndHall() {
        launch("start")
        openSite(site("海藻林"), "museum-slots")
        reach("museum-fish-V01")
        XCTAssertTrue(text("隔天就有門票收").exists, "買不起的魚要說門票怎麼拿")
        shot("674-缸內-門票不夠")
        reach("museum-upgrade")
        shot("675-缸內-變大還差什麼")
        closeTank()
        tap("museum-hall-1", opens: "museum-open")
        XCTAssertTrue(text("哪一種都算").exists)
        shot("676-開新館-還差什麼")
    }

    // MARK: - 換招牌

    /// 選了別缸還沒換；關掉也不會換。
    func testStarSheetCloseChangesNothing() {
        launch("mid")
        tap("museum-star", opens: "museum-star-go")
        shot("677-換招牌")
        reach("museum-star-6")
        XCTAssertTrue(label("museum-star-6").contains("現在的招牌"))
        tap("museum-star-6") { any("museum-star-6").isSelected }
        XCTAssertFalse(any("museum-star-go").isEnabled, "已經是招牌，不用換")
        tapAway("museum-star-close")
        XCTAssertTrue(wait("museum-site-6", contains: "今天的招牌"), "關掉不會換")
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
        openSite(site("空的"), "museum-build-go")
        pickTank("ride")
        shot("\(first)-\(name)-蓋缸")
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
