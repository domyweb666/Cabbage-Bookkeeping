import XCTest

/// 水族館頁、調缸、選單入口（白菜水族館第二段，多米 2026-12-20）。截圖編號 220 到 234。
/// 2026-12-22 水族館頁改成地圖（往下潛的海）：入口在海面上、缸點了升起小卡、「進去看」是缸內頁，截圖 275 到 278。
/// 2026-12-22 缸內頁的魚點得到：點一條記帳小魚，缸下面出現那一筆的資訊卡，截圖 279 到 280（281、282 留著沒用）。
/// 2026-12-22 記帳小魚照金額畫大小、偶爾是稀有色：稀有色的資訊卡多一個小標，截圖 290（287 到 289 在 AquariumDexTests）。
/// 圖鑑、造景兩頁裡面的東西在 AquariumDexTests，這裡只看入口在不在。
/// 魚游的動畫在畫面測試裡關掉（資料放記憶體時不游），要看游的樣子用真機。
/// helper 照 ReconcileTests 抄（那邊是 private），改那邊不影響這裡。
///
/// 數字（示範資料 byCategory，今天固定 11/25）：
/// - 居住 9,000／9,000（剛好用完，水淺了）、交通 5,450／6,000（水淺了）、飲食 6,670／6,000（退潮了）、購物 800／2,000。
/// - 調缸預設從購物移到飲食；購物還能移 1,200，一半是 600：購物 2,000 → 1,400、飲食 6,000 → 6,600。
/// - 沒有固定支出、沒有在存錢，所以固定缸和儲蓄深海都還不能開。
final class AquariumTests: XCTestCase {
    private var app: XCUIApplication!

    override func setUp() {
        continueAfterFailure = false
        app = XCUIApplication()
        app.launchArguments = [
            "-memoryStore", "-slowToast", "-today", "2026-11-25",
            "-AppleLanguages", "(zh-Hant)", "-AppleLocale", "zh_TW",
            "-noAutoEntry",
        ]
    }

    // MARK: - 小工具（照抄 ReconcileTests）

    private func launch(demo: String = "byCategory", aquarium: Bool = true, extra: [String] = []) {
        app.launchArguments += ["-demo", demo]
        if aquarium { app.launchArguments.append("-aquarium") }
        app.launchArguments += extra
        app.launch()
    }

    private func shot(_ name: String) {
        let attachment = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }

    /// 等數字滾完、視窗收好再拍。
    private func settledShot(_ name: String) {
        Thread.sleep(forTimeInterval: 1)
        shot(name)
    }

    private func any(_ id: String) -> XCUIElement {
        app.descendants(matching: .any)[id].firstMatch
    }

    private func wait(_ id: String, contains fragment: String, timeout: TimeInterval = 30) -> Bool {
        let predicate = NSPredicate(format: "label CONTAINS %@", fragment)
        let expectation = XCTNSPredicateExpectation(predicate: predicate, object: any(id))
        return XCTWaiter.wait(for: [expectation], timeout: timeout) == .completed
    }

    private func disappears(_ element: XCUIElement, timeout: TimeInterval = 30) -> Bool {
        let expectation = XCTNSPredicateExpectation(predicate: NSPredicate(format: "exists == false"), object: element)
        return XCTWaiter.wait(for: [expectation], timeout: timeout) == .completed
    }

    private func scrollTo(_ element: XCUIElement) {
        // 地圖比以前的清單長（大字時一欄排下去更長），多捲幾次。
        for _ in 0..<12 where !(element.exists && element.isHittable) || isUnderBottomBar(element) {
            app.swipeUp(velocity: .slow)
        }
        app.pullOutFromStatus(element)
        XCTAssertTrue(element.exists, "捲到底還是找不到")
    }

    /// 水族館頁底部那排鈕會蓋住清單。卡片在鈕後面時 isHittable 也是 true，點下去會點到鈕，所以自己比位置。
    private func isUnderBottomBar(_ element: XCUIElement) -> Bool {
        let bar = app.buttons["aquariumEntry"]
        guard element.exists, bar.exists else { return false }
        return element.frame.maxY > bar.frame.minY
    }

    private var largeText: [String] {
        ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityL"]
    }

    /// 主畫面左上的選單按鈕。看得到、按得到就是停在主畫面。
    private var menuButton: XCUIElement { app.buttons["menuButton"] }

    /// 回到主畫面：推進去的頁按左上角的返回，一層一層退，最多五層。
    private func backToHome() {
        for _ in 0..<5 {
            if menuButton.exists, menuButton.isHittable { return }
            let named = app.navigationBars.buttons["BackButton"]
            let back = named.exists ? named : app.navigationBars.buttons.firstMatch
            guard back.exists else { break }
            back.tap()
            _ = menuButton.waitForExistence(timeout: 3)
        }
        XCTAssertTrue(menuButton.waitForExistence(timeout: 30), "要回到主畫面")
    }

    /// 打開左上選單，等「明細」那一列出來。CI 的模擬器偶爾吃掉第一下，沒出來就再點，最多三次。
    private func showMenu() {
        backToHome()
        let first = app.buttons["menu_明細"]
        for _ in 0..<3 {
            menuButton.tap()
            if first.waitForExistence(timeout: 5) { break }
        }
        XCTAssertTrue(first.waitForExistence(timeout: 10), "點左上要打開選單")
    }

    /// 選單開著的時候點一項，選單要收起來。
    private func pick(_ label: String) {
        let item = app.buttons["menu_\(label)"]
        XCTAssertTrue(item.waitForExistence(timeout: 10), "選單裡要有「\(label)」")
        // 字很大時選單一頁放不下，下面幾項要捲上來才點得到。
        let menu = app.descendants(matching: .any)["sideMenu"].firstMatch
        for _ in 0..<4 where !item.isHittable && menu.exists { menu.swipeUp(velocity: .slow) }
        item.tapMenuRow()
        XCTAssertTrue(disappears(item), "點了選單要收起來")
    }

    // MARK: - 這個檔自己的

    private func openAquarium() {
        showMenu()
        pick("水族館")
        XCTAssertTrue(any("aquariumStatus").waitForExistence(timeout: 30), "選單點水族館要到水族館頁")
    }

    /// 按「調缸」，等視窗出來。第一下被吃掉就再按一次。
    private func openMove() {
        let move = app.buttons["aquariumMove"]
        XCTAssertTrue(move.waitForExistence(timeout: 10))
        XCTAssertTrue(move.isEnabled, "兩缸以上有訂預算就能調缸")
        move.tap()
        if !any("moveIntro").waitForExistence(timeout: 10), move.isHittable { move.tap() }
        XCTAssertTrue(any("moveIntro").waitForExistence(timeout: 30), "按調缸要彈出視窗")
    }

    /// 點地圖上的一座缸，等小卡升起來。第一下被吃掉就再點一次。
    private func openPeek(_ name: String) {
        let tank = any("tank_\(name)")
        XCTAssertTrue(tank.waitForExistence(timeout: 30), "地圖上要有\(name)缸")
        scrollTo(tank)
        tank.tap()
        let enter = app.buttons["tankPeekEnter"]
        if !enter.waitForExistence(timeout: 10), tank.isHittable { tank.tap() }
        // 還是沒升起來就先拍一張，看當下畫面是什麼（2026-12-22 這裡偶爾失敗，還在查）。
        if !enter.waitForExistence(timeout: 30) { settledShot("除錯-點\(name)缸沒升起小卡") }
        XCTAssertTrue(enter.exists, "點一座缸要升起小卡")
    }

    // MARK: - 選單、水族館頁

    /// 選單有水族館；地圖上四缸、固定缸、儲蓄深海、海面上兩個入口、底部兩顆都在；第一天選單沒有小紅點。
    func testPageHasEverything() {
        launch()
        XCTAssertTrue(menuButton.waitForExistence(timeout: 30))
        showMenu()
        XCTAssertTrue(app.buttons["menu_水族館"].exists, "帶 -aquarium 選單要有水族館")
        settledShot("220-選單-水族館")
        pick("水族館")

        XCTAssertTrue(wait("aquariumStatus", contains: "這週還沒對帳"))
        XCTAssertTrue(wait("aquariumStatus", contains: "珍珠 0"))
        XCTAssertTrue(wait("aquariumFeed", contains: "今晚的飼料放在"))
        XCTAssertTrue(app.navigationBars["11 月的水族館"].exists, "標題寫這個月")
        XCTAssertTrue(wait("tank_居住", contains: "居住缸"))
        XCTAssertTrue(wait("tank_居住", contains: "水淺了"), "剛好用完是水淺了")
        XCTAssertTrue(wait("tank_交通", contains: "水淺了"))
        XCTAssertTrue(wait("tank_飲食", contains: "花了 6,670"))
        XCTAssertTrue(wait("tank_飲食", contains: "預算 6,000"))
        XCTAssertTrue(wait("tank_飲食", contains: "退潮了"))
        XCTAssertTrue(wait("tank_購物", contains: "花了 800"))
        XCTAssertFalse(any("tank_購物").label.contains("水淺"), "還有位子就沒有小標")
        XCTAssertTrue(app.buttons["aquariumEntry"].isHittable, "底部有記一筆")
        // 入口在海面上：小船是造景、燈塔是圖鑑，一進來就按得到。
        XCTAssertTrue(any("aquariumDecor").isHittable, "有造景入口")
        XCTAssertTrue(any("aquariumDex").isHittable, "有圖鑑入口")
        // 這週沒喊、缸裡也沒有魚：只留一行小字，不擺空缸。
        XCTAssertTrue(wait("bidNextWeek", contains: "下週一可以喊價"))
        XCTAssertFalse(any("bidTank").exists, "沒有魚就不擺空缸")
        settledShot("221-水族館-上半")

        // 往下潛到深海。還沒有固定支出、還沒開始存錢：兩塊礁石都說要先有什麼，沒有打開的按鈕。
        scrollTo(any("aquariumDepth"))
        XCTAssertTrue(app.staticTexts["設了固定支出才有固定缸"].exists)
        XCTAssertTrue(app.staticTexts["開始存錢才有儲蓄深海"].exists)
        XCTAssertFalse(app.buttons["aquariumOpen_fixed"].exists)
        XCTAssertFalse(app.buttons["aquariumOpen_deep"].exists)
        settledShot("222-水族館-下半")

        showMenu()
        XCTAssertFalse(app.buttons["menu_水族館"].label.contains("昨晚有魚來過"), "今天才開始，還沒有過完一晚")
    }

    /// 不帶 -aquarium（跟設定頁關掉一樣）選單沒有水族館。
    func testMenuWithoutAquarium() {
        launch(aquarium: false)
        XCTAssertTrue(menuButton.waitForExistence(timeout: 30))
        showMenu()
        XCTAssertFalse(app.buttons["menu_水族館"].exists, "水族館沒開，選單不出現")
        XCTAssertTrue(app.buttons["menu_對帳"].exists, "對帳是工具，一直都在")
    }

    /// 有固定支出但珍珠不夠：固定缸寫要幾顆、還差幾顆，按鈕不能按。只有總預算時是一缸「這個月」，不能調缸。
    func testFixedTankNeedsPearlsAndSingleTank() {
        launch(demo: "planned")
        openAquarium()
        XCTAssertTrue(wait("tank_month", contains: "這個月"))
        XCTAssertTrue(wait("tank_month", contains: "預算 36,000"))
        XCTAssertFalse(app.buttons["aquariumMove"].isEnabled, "只有一缸不能調缸")
        let open = app.buttons["aquariumOpen_fixed"]
        scrollTo(open)
        XCTAssertTrue(open.label.contains("30 顆珍珠"))
        XCTAssertFalse(open.isEnabled, "珍珠不夠不能按")
        XCTAssertTrue(wait("aquariumShort_fixed", contains: "還差 30 顆珍珠"))
        settledShot("223-水族館-固定缸-珍珠不夠")
    }

    /// 一個預算都沒訂：一缸空的，寫訂了預算才有水位，點了打開預算視窗。
    func testNoBudget() {
        launch(demo: "fresh")
        openAquarium()
        XCTAssertTrue(wait("tank_month", contains: "訂了預算，缸裡才有水位"))
        XCTAssertFalse(app.buttons["aquariumMove"].isEnabled, "沒訂預算不能調缸")
        settledShot("224-水族館-沒訂預算")
        scrollTo(any("tank_month"))
        any("tank_month").tap()
        XCTAssertTrue(any("budgetHint").waitForExistence(timeout: 30), "點那一缸要打開預算視窗")
        app.buttons["budgetCancel"].tap()
        XCTAssertTrue(disappears(any("budgetHint")), "按取消要關掉預算視窗")
    }

    // MARK: - 調缸

    /// 預設從水最多的購物移到花超過的飲食，移完水族館頁的兩缸數字都變了；再打開寫調過 1 次，滑桿拉得動。
    func testMoveBudget() {
        launch()
        openAquarium()
        openMove()
        XCTAssertTrue(wait("moveFrom", contains: "購物缸"), "預設從水最多的")
        XCTAssertTrue(wait("moveTo", contains: "飲食缸"), "預設移到水最少的")
        XCTAssertTrue(wait("moveAmount", contains: "NT$600"))
        XCTAssertTrue(wait("moveFromFigure", contains: "1,400"))
        XCTAssertTrue(wait("moveToFigure", contains: "6,600"))
        XCTAssertTrue(wait("moveResult", contains: "移完飲食缸還是退潮"))
        XCTAssertTrue(wait("moveResult", contains: "還剩 5 天"))
        XCTAssertTrue(wait("moveTip", contains: "調缸不會讓總預算變多"))
        settledShot("225-調缸")

        let done = app.buttons["moveDone"]
        XCTAssertTrue(done.label.contains("移 NT$600 過去"))
        done.tap()
        XCTAssertTrue(disappears(any("moveIntro")), "移好了視窗要收起來")
        XCTAssertTrue(wait("tank_飲食", contains: "預算 6,600"), "移入的那一缸預算變多")
        XCTAssertTrue(wait("tank_購物", contains: "預算 1,400"), "移出的那一缸預算變少")
        settledShot("226-水族館-調缸之後")

        // 再打開：這次購物只剩 600 能移。拉滑桿，數字跟著變。
        openMove()
        XCTAssertTrue(wait("moveTip", contains: "這個月調過 1 次缸"))
        XCTAssertTrue(wait("moveAmount", contains: "NT$300"))
        let slider = app.sliders["moveSlider"]
        XCTAssertTrue(slider.waitForExistence(timeout: 10))
        // 滑桿念的是金額不是百分比，adjust 算不出圓點在哪。現在 300／600，圓點在正中間，直接從那裡往右拖。
        for _ in 0..<4 where !slider.isHittable { app.swipeUp(velocity: .slow) }
        slider.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
            .press(forDuration: 0.1, thenDragTo: slider.coordinate(withNormalizedOffset: CGVector(dx: 0.95, dy: 0.5)))
        XCTAssertFalse(any("moveAmount").label.hasSuffix("NT$300"), "拉了滑桿，金額要變")
        settledShot("227-調缸-拉滑桿")

        // 換來源：居住剛好用完，沒有可以移的，按鈕不能按。
        app.buttons["moveFrom"].tap()
        let home = app.buttons["居住缸"].firstMatch
        XCTAssertTrue(home.waitForExistence(timeout: 10), "選缸的清單要有居住缸")
        home.tap()
        XCTAssertTrue(wait("moveNothing", contains: "這一缸沒有可以移的"))
        XCTAssertFalse(app.buttons["moveDone"].isEnabled, "沒有可以移的就不能按")
        settledShot("228-調缸-沒有可以移的")
        app.buttons["moveCancel"].tap()
        XCTAssertTrue(disappears(any("moveIntro")), "先不要就收起來")
        XCTAssertTrue(wait("tank_購物", contains: "預算 1,400"), "按先不要，預算不動")
    }

    // MARK: - 設定頁關掉

    /// 設定頁關掉水族館：選單沒有水族館，對帳還在。
    func testSwitchOffHidesMenu() {
        launch()
        showMenu()
        pick("設定")
        XCTAssertTrue(app.buttons["ledgersRow"].waitForExistence(timeout: 30))
        let byID = app.switches["settings_aquarium"].firstMatch
        let toggle = byID.waitForExistence(timeout: 10) ? byID : app.switches["水族館"].firstMatch
        XCTAssertTrue(toggle.waitForExistence(timeout: 30), "一般那一區要有「水族館」")
        for _ in 0..<4 where !toggle.isHittable { app.swipeUp(velocity: .slow) }
        toggle.tap()
        if toggle.value as? String != "0" {
            // 點在開關外框的正中間沒切到時，改點開關本體。
            toggle.coordinate(withNormalizedOffset: CGVector(dx: 0.9, dy: 0.5)).tap()
        }
        XCTAssertEqual(toggle.value as? String, "0", "點一下就關掉")

        showMenu()
        XCTAssertFalse(app.buttons["menu_水族館"].exists, "關掉之後選單沒有水族館")
        XCTAssertTrue(app.buttons["menu_對帳"].exists, "對帳還在")
        settledShot("229-選單-關掉水族館")
    }

    // MARK: - 深色、大字

    func testInDark() {
        launch(extra: ["-forceDark"])
        openAquarium()
        XCTAssertTrue(wait("tank_飲食", contains: "退潮了"))
        settledShot("230-深色-水族館")
        openMove()
        settledShot("231-深色-調缸")
    }

    func testInLargeText() {
        launch(extra: largeText)
        openAquarium()
        XCTAssertTrue(wait("tank_居住", contains: "居住缸"))
        settledShot("232-大字-水族館")
        XCTAssertTrue(app.buttons["aquariumEntry"].isHittable, "大字時記一筆按得到")
        openMove()
        settledShot("233-大字-調缸")
        XCTAssertTrue(app.buttons["moveDone"].isHittable, "大字時移過去按得到")
        app.buttons["moveCancel"].tap()
        XCTAssertTrue(disappears(any("moveIntro")))
        scrollTo(any("aquariumDepth"))
        settledShot("234-大字-水族館-捲到底")
    }

    // MARK: - 點缸的小卡、缸內頁

    /// 點一座缸升起小卡：名字、還能花多少；「進去看」推進缸內頁；花超過的缸寫超出多少，「調缸」打開調缸。
    func testPeekAndInside() {
        launch()
        openAquarium()
        openPeek("購物")
        XCTAssertTrue(wait("tankPeekName", contains: "購物缸"))
        XCTAssertTrue(wait("tankPeekLeft", contains: "還能花 1,200"))
        XCTAssertTrue(app.buttons["tankPeekMove"].isEnabled, "兩缸以上有訂預算就能調缸")
        settledShot("275-水族館-點缸小卡")

        app.buttons["tankPeekEnter"].tap()
        XCTAssertTrue(any("tankInsideFigures").waitForExistence(timeout: 30), "按進去看要到缸內頁")
        XCTAssertTrue(app.navigationBars["購物缸"].exists, "標題寫是哪一缸")
        XCTAssertTrue(wait("tankInsideFigures", contains: "花了 800"))
        XCTAssertTrue(wait("tankInsideFigures", contains: "預算 2,000"))
        XCTAssertTrue(any("tankInside").exists, "下面是那一缸")
        settledShot("276-缸內頁")

        let named = app.navigationBars.buttons["BackButton"]
        let back = named.exists ? named : app.navigationBars.buttons.firstMatch
        XCTAssertTrue(back.waitForExistence(timeout: 10))
        back.tap()
        XCTAssertTrue(any("aquariumStatus").waitForExistence(timeout: 30), "退回水族館頁")

        openPeek("飲食")
        XCTAssertTrue(wait("tankPeekLeft", contains: "超出 670"), "花超過的缸寫超出多少")
        app.buttons["tankPeekMove"].tap()
        XCTAssertTrue(any("moveIntro").waitForExistence(timeout: 30), "小卡上按調缸要打開調缸")
        app.buttons["moveCancel"].tap()
        XCTAssertTrue(disappears(any("moveIntro")))
    }

    func testInsideInDark() {
        launch(extra: ["-forceDark"])
        openAquarium()
        openPeek("飲食")
        app.buttons["tankPeekEnter"].tap()
        XCTAssertTrue(any("tankInsideFigures").waitForExistence(timeout: 30))
        settledShot("277-深色-缸內頁")
    }

    // MARK: - 缸內頁點魚

    /// 進一座缸的缸內頁，等缸和缸下面那句提示出來。
    private func openInside(_ name: String) {
        openPeek(name)
        app.buttons["tankPeekEnter"].tap()
        XCTAssertTrue(any("tankInsideFigures").waitForExistence(timeout: 30), "按進去看要到缸內頁")
        XCTAssertTrue(any("tankFishHint").waitForExistence(timeout: 10), "缸裡有魚，下面要有一句提示")
    }

    /// 點缸裡的第幾條記帳小魚，等資訊卡出來。畫面測試時魚不游，停在原位。第一下被吃掉就再點一次（點同一條不會收掉）。
    private func tapFish(_ index: Int) {
        let fish = any("tankFish_\(index)")
        XCTAssertTrue(fish.waitForExistence(timeout: 10), "缸裡要有第 \(index) 條小魚")
        fish.tap()
        if !any("tankFishCard").waitForExistence(timeout: 5) { fish.tap() }
        XCTAssertTrue(any("tankFishCard").waitForExistence(timeout: 10), "點小魚要出現資訊卡")
    }

    /// 購物缸這個月只有一筆（11/12，800）：點那條小魚，卡上是那一筆；按關閉收起來；再點出來後點缸裡空的地方也收起來。
    func testTapFishInside() {
        launch()
        openAquarium()
        openInside("購物")
        XCTAssertTrue(any("tankFish_0").label.contains("購物"), "小魚念得出是哪一筆")
        XCTAssertFalse(any("tankFish_1").exists, "一筆帳一條魚")

        tapFish(0)
        XCTAssertTrue(wait("tankFishCard", contains: "購物"))
        XCTAssertTrue(wait("tankFishCard", contains: "800 元"))
        XCTAssertTrue(wait("tankFishCard", contains: "11 月 12 日"))
        XCTAssertFalse(any("tankFishCard").label.contains("稀有色"), "沒帶 -rareFish，畫面測試裡沒有稀有色")
        XCTAssertFalse(any("tankFishHint").exists, "卡出來了，提示那一句收掉")
        XCTAssertTrue(any("tankInside").exists, "缸還在，沒被卡蓋掉")
        settledShot("279-缸內頁-點小魚")

        app.buttons["tankFishCardClose"].tap()
        XCTAssertTrue(disappears(any("tankFishCard")), "按關閉要收起來")
        XCTAssertTrue(any("tankFishHint").waitForExistence(timeout: 10))

        // 點缸裡空的地方也收起來。購物缸的水剩六成，最上面那一段沒有魚。
        tapFish(0)
        any("tankInside").coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.1)).tap()
        XCTAssertTrue(disappears(any("tankFishCard")), "點空的地方要收起來")
    }

    /// 深色。飲食缸退潮了，12 條擠在缸底：最新的一筆是今天的午餐 190；點別條，卡換成那一筆。
    func testTapFishInsideInDark() {
        launch(extra: ["-forceDark"])
        openAquarium()
        openInside("飲食")
        tapFish(0)
        XCTAssertTrue(wait("tankFishCard", contains: "190 元"))
        XCTAssertTrue(wait("tankFishCard", contains: "今天"))
        XCTAssertTrue(wait("tankFishCard", contains: "午餐"), "有備註就寫出來")
        settledShot("280-深色-缸內頁-點小魚")

        // 下一條是昨天的飲料 160（同一天裡晚記的排前面，跟明細一樣）。
        any("tankFish_1").tap()
        XCTAssertTrue(wait("tankFishCard", contains: "160 元"), "點別條，卡換成那一筆")
        XCTAssertTrue(wait("tankFishCard", contains: "昨天"))
    }

    /// 稀有色（帶 -rareFish 才有，照日期、分類、金額算）：購物缸那一筆（11/12，800）剛好是稀有色。
    /// 魚念得出是稀有色，點了資訊卡上也寫。
    func testTapRareFishInside() {
        launch(extra: ["-rareFish"])
        openAquarium()
        openInside("購物")
        XCTAssertTrue(any("tankFish_0").label.contains("稀有色"), "稀有色的小魚念得出來")
        tapFish(0)
        XCTAssertTrue(wait("tankFishCard", contains: "稀有色"), "資訊卡標稀有色")
        XCTAssertTrue(wait("tankFishCard", contains: "800 元"))
        settledShot("290-缸內頁-點稀有色小魚")
    }

    /// 魚照金額畫大小：房租那條比購物 800 的那條寬。
    /// 快花完的缸（居住剛好用完）只剩缸底一灘水；房租那一條是特大的。
    func testFishSizeFollowsAmount() {
        launch()
        openAquarium()
        openInside("居住")
        let huge = any("tankFish_0").frame.width
        settledShot("291-缸內頁-特大的魚與快花完")
        let named = app.navigationBars.buttons["BackButton"]
        let back = named.exists ? named : app.navigationBars.buttons.firstMatch
        back.tap()
        XCTAssertTrue(any("aquariumStatus").waitForExistence(timeout: 30), "退回水族館頁")
        openInside("購物")
        XCTAssertGreaterThan(huge, any("tankFish_0").frame.width, "花得多的那條畫得比較大")
    }

    func testPeekInLargeText() {
        launch(extra: largeText)
        openAquarium()
        openPeek("居住")
        XCTAssertTrue(wait("tankPeekName", contains: "居住缸"))
        settledShot("278-大字-點缸小卡")
        XCTAssertTrue(app.buttons["tankPeekEnter"].isHittable, "大字時進去看按得到")
    }
}
