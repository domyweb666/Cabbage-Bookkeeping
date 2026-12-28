import XCTest

/// 經營水族館的樣子，拍給人看（截圖從 410 起）。玩法對不對在 MuseumFlowTests，這裡只走到那一頁。
final class MuseumLooksTests: MuseumUITestCase {
    /// 等視窗升完、鏡頭停好再拍。只影響好不好看，不影響過不過。
    private func shot(_ name: String) {
        Thread.sleep(forTimeInterval: 2)
        let attachment = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }

    // MARK: - 剛打開、記一筆

    func testHomeAndEntry() {
        launch("start")
        shot("410-館-剛開始")
        launch("mid")
        shot("411-館-有門票可以收")
        openEntry()
        fillEntry("120", category: "飲食")
        XCTAssertTrue(any("museum-entry-gain").waitForExistence(timeout: patience))
        shot("412-記一筆-拿海藻")
        saveEntry()
        shot("413-館-記完一筆")
    }

    // MARK: - 館

    func testHallsAndCollect() {
        launch("mid")
        enterMuseum()
        tap("museum-hall-0", opens: "museum-site-0")
        shot("414-館-淺海館")
        tap("museum-hall-1", opens: "museum-site-6")
        shot("415-館-珊瑚館")
        tapAway("museum-collect")
        // 門票飛完，缸位的標籤才會回來。
        _ = site("人氣")
        Thread.sleep(forTimeInterval: 2)
        shot("416-館-收門票後")
    }

    func testBuildAndTank() {
        launch("mid")
        enterMuseum()
        let tank = site("人氣")
        openSite(site("可以布置了"), "museum-build-food")
        shot("417-布置")
        tapAway("museum-build-close")
        openSite(tank, "museum-tank-close")
        shot("418-缸內-上面")
        reach("museum-upgrade")
        shot("419-缸內-整理這一缸")
    }

    func testOpenHall() {
        launch("rich")
        enterMuseum()
        collectIfDue()
        tap("museum-hall-2", opens: "museum-open")
        shot("420-開新館-可以開")
        tapAway("museum-open")
        _ = brokenSite()
        shot("421-開新館-開好了")
    }

    func testLook() {
        launch("mid")
        enterMuseum()
        openSite(site("人氣"), "museum-tank-close")
        tap("museum-look-open", opens: "museum-look-back")
        shot("422-看魚")
        // 魚畫在立體畫面上，沒有識別碼，只能試幾個位置。都沒點到就少一張圖，不算錯。
        let spots = [(0.5, 0.5), (0.4, 0.45), (0.6, 0.55), (0.35, 0.55), (0.65, 0.45), (0.5, 0.58)]
        for (x, y) in spots {
            app.coordinate(withNormalizedOffset: CGVector(dx: x, dy: y)).tap()
            guard any("museum-look-name").waitForExistence(timeout: 5) else { continue }
            shot("423-看魚-點一條")
            break
        }
    }

    // MARK: - 造景

    func testDecor() {
        launch("rich")
        enterMuseum()
        // 招牌那一缸最大，放了沉船和兩個造景；進來就停在那一館。
        let star = site("今天的招牌")
        let first = site("人氣")
        shot("460-造景-館")
        openSite(star, "museum-decor-slots")
        reach("museum-decor-more")
        shot("461-造景-缸內")
        closeTank()

        // 第一缸還有位子，攤開來每一種都買得到。
        openSite(first, "museum-decor-slots")
        reach("museum-decor-more")
        tapAway("museum-decor-more")
        reach("museum-decor-G08")
        shot("462-造景-展開")
        closeTank()
        lookAtDecor(star)
        shot("463-造景-看魚")
    }

    func testDecorDark() {
        launch("rich", extra: ["-forceDark"])
        enterMuseum()
        let star = site("今天的招牌")
        shot("464-深色-造景-館")
        lookAtDecor(star)
        shot("465-深色-造景-看魚")
    }

    private func lookAtDecor(_ tank: String) {
        openSite(tank, "museum-tank-close")
        tap("museum-look-open", opens: "museum-look-back")
    }

    // MARK: - 圖鑑

    func testDex() {
        launch("mid")
        enterMuseum()
        tap("museum-dex", opens: "museum-dex-total")
        shot("424-圖鑑")
        reach("museum-dex-fish-D01")
        tap("museum-dex-fish-D01", opens: "museum-dex-name")
        shot("425-圖鑑-介紹卡")
        tapAway("museum-dex-close")
        tap("museum-dex-little", opens: "museum-dex-little-score")
        shot("426-圖鑑-記帳小魚")
    }

    // MARK: - 對帳、月結、改版說明

    func testReconcileResult() {
        launch("start")
        reconcile("50000")
        XCTAssertTrue(any("museum-reconcile-gain").waitForExistence(timeout: patience))
        shot("427-對帳結果")
    }

    func testMonthClose() {
        launch("rich")
        XCTAssertTrue(any("museum-month").waitForExistence(timeout: patience))
        shot("428-館-可以月結")
        tap("museum-month", opens: "monthCloseDone")
        shot("429-月結-回顧")
        tap("monthCloseDone", opens: "museum-month-gain")
        shot("430-月結-結果")
    }

    func testWelcome() {
        launch("upgrade", extra: ["-museumIntro"], landmark: "museum-welcome-title")
        shot("431-改版說明")
        tapAway("museum-welcome-go")
        XCTAssertTrue(any("museum-letter-title").waitForExistence(timeout: patience), "說明關掉後出開場卡")
        shot("432-改版說明後的開場卡")
    }

    // MARK: - 接手水族館：信、舊玩家說明、星等、開館布置、裝修

    func testLetterAndVeteranNote() {
        launch("start", extra: ["-museumIntro"], landmark: "museum-letter-title")
        shot("470-開場卡")
        launch("start", extra: ["-museumIntro", "-forceDark"], landmark: "museum-letter-title")
        shot("471-深色-開場卡")
        launch("veteran", extra: ["-museumIntro"], landmark: "museum-veteran-title")
        shot("472-舊玩家說明")
    }

    func testStarsSheet() {
        launch("start")
        enterMuseum()
        tap("museum-stars", opens: "museum-stars-close")
        shot("473-星等-剛開始")
        launch("mid")
        enterMuseum()
        collectIfDue()
        tap("museum-stars", opens: "museum-stars-close")
        shot("474-星等-裝了幾樣")
        reach("museum-need-paid")
        shot("475-星等-還差什麼")
        launch("rich")
        enterMuseum()
        tap("museum-stars", opens: "museum-stars-close")
        reach("museum-refit-screen")
        shot("476-星等-加碼布置")
    }

    func testStarsSheetDarkAndLarge() {
        launch("rich", extra: ["-forceDark"])
        enterMuseum()
        tap("museum-stars", opens: "museum-stars-close")
        shot("477-深色-星等")
        reach("museum-refit-screen")
        shot("478-深色-加碼布置")
        launch("mid", extra: ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXL"])
        enterMuseum()
        tap("museum-stars", opens: "museum-stars-close")
        shot("479-大字-星等")
        reach("museum-need-paid")
        shot("480-大字-還差什麼")
    }

    func testOpenHallNeedsStars() {
        launch("start")
        enterMuseum()
        tap("museum-hall-1", opens: "museum-open")
        shot("481-開新館-星等不夠")
    }

    // MARK: - 深色、大字

    func testDark() {
        shootMainPages(["-forceDark"], name: "深色", from: 440)
    }

    /// accessibility3。
    func testLargeText() {
        shootMainPages(
            ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXL"], name: "大字", from: 450
        )
    }

    /// 剛打開、記一筆、帳本、館、缸內、圖鑑。
    private func shootMainPages(_ extra: [String], name: String, from first: Int) {
        launch("mid", extra: extra)
        shot("\(first)-\(name)-剛打開")

        openEntry()
        let category = app.buttons["category_飲食"]
        XCTAssertTrue(category.waitForExistence(timeout: patience))
        category.tap()
        XCTAssertTrue(any("museum-entry-gain").waitForExistence(timeout: patience))
        shot("\(first + 1)-\(name)-記一筆")
        tapAway("entryCancel")

        backToHome()
        shot("\(first + 2)-\(name)-帳本")
        enterMuseum()
        let tank = site("人氣")
        shot("\(first + 3)-\(name)-館")

        openSite(tank, "museum-tank-close")
        shot("\(first + 4)-\(name)-缸內-上面")
        reach("museum-upgrade")
        shot("\(first + 5)-\(name)-缸內-整理這一缸")
        closeTank()

        tap("museum-dex", opens: "museum-dex-total")
        shot("\(first + 6)-\(name)-圖鑑")
        reach("museum-dex-fish-D01")
        shot("\(first + 7)-\(name)-圖鑑-魚")
    }
}
