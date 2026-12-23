import XCTest

/// 圖鑑、造景（白菜水族館第二段，多米 2026-12-20）：水族館頁上的「圖鑑」「造景」兩個入口推進去的頁。
/// 截圖編號 235 到 244。helper 照 AchievementsTests、ReconcileTests 抄（那邊是 private），改那邊不影響這裡。
///
/// 資料：示範資料 byCategory（用了四個月，每天都有記），今天固定 11/25，水族館帶 -aquarium 才出現。
/// - 進水族館那天（今天）才開始算，還沒過完一晚，所以一種魚都還沒來過。
/// - 沒對過帳，珍珠是 0：造景點了會寫還差幾顆；哪天示範資料有珍珠了，就走確認那一條。
/// - 沒有存錢，儲蓄深海還沒打開。
final class AquariumDexTests: XCTestCase {
    private var app: XCUIApplication!

    private let fishIDs = [
        "D01", "D02", "D03", "D04", "D05", "D06", "D07", "D08", "D09", "D10", "D11", "D12",
        "F02", "F03", "V01", "V02", "V03", "F01", "S01", "S02", "S03",
    ]

    private let decorIDs = ["G01", "G02", "G03", "G04", "G05", "G06", "G07", "G08"]

    override func setUp() {
        continueAfterFailure = false
        app = XCUIApplication()
        app.launchArguments = [
            "-memoryStore", "-slowToast", "-today", "2026-11-25",
            "-AppleLanguages", "(zh-Hant)", "-AppleLocale", "zh_TW",
            "-noAutoEntry", "-demo", "byCategory", "-aquarium",
        ]
    }

    // MARK: - 小工具（照抄 AchievementsTests、ReconcileTests）

    private func launch(extra: [String] = []) {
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

    /// 打開左上選單，點一項。CI 的模擬器偶爾吃掉第一下，選單沒出來就再點，最多三次。
    private func openMenu(_ label: String) {
        backToHome()
        let item = app.buttons["menu_\(label)"]
        for _ in 0..<3 {
            menuButton.tap()
            if item.waitForExistence(timeout: 5) { break }
        }
        XCTAssertTrue(item.waitForExistence(timeout: 10), "選單裡要有「\(label)」")
        // 字很大時選單一頁放不下，下面幾項要捲上來才點得到。
        let menu = app.descendants(matching: .any)["sideMenu"].firstMatch
        for _ in 0..<4 where !item.isHittable && menu.exists { menu.swipeUp(velocity: .slow) }
        item.tapMenuRow()
        XCTAssertTrue(disappears(item), "點了選單要收起來")
    }

    // MARK: - 這個檔自己的

    /// 水族館頁上的一個入口點進去，等那一頁最上面的數字出來。第一下被吃掉就再點一次。
    private func enter(_ entryID: String, lands landmark: String) {
        let entry = any(entryID)
        XCTAssertTrue(entry.waitForExistence(timeout: 30), "水族館頁要有入口 \(entryID)")
        scrollTo(entry)
        entry.tap()
        let landed = any(landmark)
        if !landed.waitForExistence(timeout: 10), entry.exists, entry.isHittable { entry.tap() }
        XCTAssertTrue(landed.waitForExistence(timeout: 30), "點 \(entryID) 要進到那一頁")
    }

    /// 選單「水族館」→ 頁上的「圖鑑」。
    private func openDex() {
        openMenu("水族館")
        enter("aquariumDex", lands: "dexTotal")
    }

    /// 選單「水族館」→ 頁上的「造景」。
    private func openDecor() {
        openMenu("水族館")
        enter("aquariumDecor", lands: "decorPearls")
    }

    /// 從圖鑑、造景退回水族館頁（按左上角的返回一次）。
    private func backToAquarium() {
        let named = app.navigationBars.buttons["BackButton"]
        let back = named.exists ? named : app.navigationBars.buttons.firstMatch
        XCTAssertTrue(back.waitForExistence(timeout: 10))
        back.tap()
        XCTAssertTrue(any("aquariumDex").waitForExistence(timeout: 30), "退回水族館頁")
    }

    /// 點圖鑑的一格，等詳情出來。
    private func openDetail(_ id: String) {
        let cell = app.buttons["fish_\(id)"]
        scrollTo(cell)
        cell.tap()
        XCTAssertTrue(any("fishName").waitForExistence(timeout: 30), "點一格要出詳情")
    }

    private func closeDetail() {
        let close = app.buttons["fishClose"]
        XCTAssertTrue(close.waitForExistence(timeout: 10))
        close.tap()
        XCTAssertTrue(disappears(any("fishName")), "按關閉要收起詳情")
    }

    // MARK: - 圖鑑、詳情

    /// 圖鑑 21 格都在。今天才開始，一種都還沒來過：點開看得到牠喜歡什麼，還不知道的留空格。
    func testDexPageAndDetails() {
        launch()
        openDex()
        XCTAssertTrue(wait("dexTotal", contains: "見過 0／21 種"))
        XCTAssertTrue(wait("fish_D04", contains: "海龜"))
        XCTAssertTrue(wait("fish_D04", contains: "還沒來過"))
        settledShot("235-圖鑑")

        // 日常缸的魚：三條都還不知道，留空格。
        openDetail("D04")
        XCTAssertTrue(wait("fishName", contains: "海龜"))
        XCTAssertTrue(wait("fishWish_tank", contains: "只去"))
        XCTAssertTrue(wait("fishWish_water", contains: "水剩什麼才來"), "空格念成什麼")
        XCTAssertTrue(wait("fishWish_decor", contains: "旁邊要有什麼"))
        XCTAssertTrue(wait("fishCluesHint", contains: "過一晚會補一條"))
        XCTAssertFalse(any("fishTimes").exists, "沒來過就沒有來過幾次")
        settledShot("236-圖鑑-詳情-線索留空")
        closeDetail()

        // 21 格都在。格子是捲到才畫的，一路往下捲著看。
        for id in fishIDs {
            scrollTo(app.buttons["fish_\(id)"])
        }

        // 儲蓄深海的條件一開始就寫出來。
        openDetail("S03")
        XCTAssertTrue(wait("fishName", contains: "皇帶魚"))
        XCTAssertTrue(wait("fishWish_depth", contains: "儲蓄深海到過 100%"))
        XCTAssertTrue(app.staticTexts["儲蓄深海打開之後牠才會來"].exists)
        settledShot("237-圖鑑-詳情-深海")
        closeDetail()
        settledShot("238-圖鑑-下半")
    }

    // MARK: - 造景

    /// 造景 8 格、手上的珍珠；點一格：珍珠不夠寫還差幾顆，夠就問一次再放進缸裡。
    func testDecorShop() {
        launch()
        openDecor()
        XCTAssertTrue(wait("decorPearls", contains: "珍珠"))
        for id in decorIDs {
            XCTAssertTrue(app.buttons["decor_\(id)"].waitForExistence(timeout: 10), "造景要有 \(id)")
        }
        XCTAssertTrue(wait("decor_G01", contains: "水草"))
        XCTAssertTrue(wait("decor_G01", contains: "15 顆"))
        XCTAssertTrue(wait("decor_G08", contains: "燈塔"))
        settledShot("239-造景")

        let cell = app.buttons["decor_G01"]
        scrollTo(cell)
        cell.tap()
        // 確認框上一缸一顆按鈕，用字找。
        let confirm = app.buttons["放進飲食缸"].firstMatch
        if confirm.waitForExistence(timeout: 3) {
            confirm.tap()
            XCTAssertTrue(wait("decor_G01", contains: "在飲食缸"), "買了之後那一格寫在哪一缸")
        } else {
            XCTAssertTrue(wait("decor_G01", contains: "還差"), "珍珠不夠，那一格要寫還差幾顆")
        }
        settledShot("240-造景-點一格")
    }

    // MARK: - 深色、大字

    func testDexAndDecorInDark() {
        launch(extra: ["-forceDark"])
        openDex()
        XCTAssertTrue(wait("fish_D01", contains: "孔雀魚"))
        settledShot("241-深色-圖鑑")
        backToAquarium()
        enter("aquariumDecor", lands: "decorPearls")
        XCTAssertTrue(wait("decor_G01", contains: "水草"))
        settledShot("242-深色-造景")
    }

    func testDexInLargeText() {
        launch(extra: largeText)
        openDex()
        XCTAssertTrue(wait("fish_D01", contains: "孔雀魚"))
        settledShot("243-大字-圖鑑")
        openDetail("D01")
        XCTAssertTrue(wait("fishWish_water", contains: "水剩"))
        settledShot("244-大字-圖鑑-詳情")
        XCTAssertTrue(app.buttons["fishClose"].isHittable, "大字時關閉按得到")
        closeDetail()
    }

    // MARK: - 記帳小魚（多米 2026-12-22：每個支出分類一種，67 種）。截圖編號 283 到 286。
    //
    // 示範資料 byCategory 記過飲食、交通、購物、日用、居住、訂閱（固定支出到期自動記的另外算），
    // 所以那一頁是一部分遇到、一部分剪影。沒記過宵夜、娛樂。

    /// 往下捲到看得到這個東西。記帳小魚格子多，捲的次數比 scrollTo 多。
    private func scrollDown(to element: XCUIElement) {
        for _ in 0..<14 where !(element.exists && element.isHittable) {
            app.swipeUp(velocity: .slow)
        }
        XCTAssertTrue(element.exists && element.isHittable, "捲到底還是看不到")
    }

    /// 進圖鑑，點進記帳小魚那一頁，停在看得到遇到的和剪影的地方。
    private func openSmallFish() {
        openDex()
        let link = any("dexSmallFish")
        XCTAssertTrue(link.waitForExistence(timeout: 10), "圖鑑要有記帳小魚那一列")
        link.tap()
        if !any("smallFishSection").waitForExistence(timeout: 10), link.exists, link.isHittable { link.tap() }
        XCTAssertTrue(any("smallFishSection").waitForExistence(timeout: 30), "點了要進到記帳小魚那一頁")
        XCTAssertTrue(wait("smallFishSection", contains: "記帳小魚"))
        XCTAssertTrue(wait("smallFishScore", contains: "／67"), "標題右邊寫遇到幾種，一共 67 種")
        scrollDown(to: any("smallFish_104"))
    }

    /// 圖鑑點進去的記帳小魚：記過的分類是魚名和分類名，沒記過的是剪影、寫記一筆哪一類。
    func testSmallFishSection() {
        launch()
        openSmallFish()
        XCTAssertTrue(wait("smallFish_1", contains: "金魚"), "記過飲食，遇到金魚")
        XCTAssertTrue(wait("smallFish_1", contains: "遇到了"))
        XCTAssertTrue(wait("smallFish_1", contains: "飲食"))
        XCTAssertTrue(wait("smallFish_104", contains: "還沒遇到"), "沒記過宵夜")
        XCTAssertTrue(wait("smallFish_104", contains: "記一筆宵夜"))
        XCTAssertFalse(any("smallFish_104").label.contains("出目金"), "還沒遇到的不寫魚名")
        settledShot("283-圖鑑-記帳小魚")
        // 下一組的第一格也在：交通記過，遇到劍尾魚。
        scrollDown(to: any("smallFish_2"))
        XCTAssertTrue(wait("smallFish_2", contains: "劍尾魚"))
    }

    func testSmallFishSectionInDark() {
        launch(extra: ["-forceDark"])
        openSmallFish()
        XCTAssertTrue(wait("smallFish_1", contains: "金魚"))
        settledShot("284-深色-圖鑑-記帳小魚")
    }

    /// 字放很大時一排兩格。
    func testSmallFishSectionInLargeText() {
        launch(extra: largeText)
        openDex()
        let link = any("dexSmallFish")
        XCTAssertTrue(link.waitForExistence(timeout: 10), "圖鑑要有記帳小魚那一列")
        link.tap()
        if !any("smallFishSection").waitForExistence(timeout: 10), link.exists, link.isHittable { link.tap() }
        XCTAssertTrue(any("smallFishSection").waitForExistence(timeout: 30), "點了要進到記帳小魚那一頁")
        scrollDown(to: any("smallFish_101"))
        XCTAssertTrue(wait("smallFish_1", contains: "金魚"))
        XCTAssertTrue(wait("smallFish_101", contains: "記一筆早餐"))
        settledShot("285-大字-圖鑑-記帳小魚")
    }

    /// 點主畫面底部的「記一筆」，選一個分類、打 100、按記下，等視窗收掉（照 AquariumFeelTests 抄）。
    private func record(_ category: String) {
        let add = app.buttons["entryButton"]
        XCTAssertTrue(add.waitForExistence(timeout: 30))
        let save = app.buttons["entrySave"]
        for _ in 0..<3 {
            if add.exists, add.isHittable { add.tap() }
            if save.waitForExistence(timeout: 10) { break }
        }
        XCTAssertTrue(save.waitForExistence(timeout: 30))
        for key in ["1", "0", "0"] { app.buttons["key_\(key)"].tap() }
        let cell = app.buttons["category_\(category)"]
        XCTAssertTrue(cell.waitForExistence(timeout: 10), "記一筆要有「\(category)」")
        cell.tap()
        save.tap()
        XCTAssertTrue(disappears(save), "記下之後記一筆要收起來")
    }

    /// 第一次記娛樂：記一筆收掉之後升起小卡「遇到鬥魚」；按好收掉。同一類再記一次不會再跳。
    func testSmallFishMetCard() {
        launch()
        XCTAssertTrue(menuButton.waitForExistence(timeout: 30))
        record("娛樂")
        XCTAssertTrue(any("smallFishMetTitle").waitForExistence(timeout: 30), "第一次記娛樂要跳小卡")
        XCTAssertTrue(wait("smallFishMetTitle", contains: "遇到鬥魚"))
        XCTAssertTrue(wait("smallFishMetNote", contains: "第一次記娛樂"))
        settledShot("286-記帳小魚-第一次遇到小卡")
        let okay = app.buttons["smallFishMetOK"]
        XCTAssertTrue(okay.waitForExistence(timeout: 10))
        okay.tap()
        XCTAssertTrue(disappears(any("smallFishMetTitle")), "按好要收掉小卡")

        record("娛樂")
        XCTAssertFalse(any("smallFishMetTitle").waitForExistence(timeout: 5), "同一類第二次記不再跳")
    }

    // MARK: - 記過幾筆、稀有色（多米 2026-12-22）。截圖編號 287 到 289（缸內頁那張 290 在 AquariumTests）。
    //
    // 示範資料到 11/25：飲食 174 筆、交通 39 筆、日用 15 筆、購物 4 筆。
    // 稀有色帶 -rareFish 才有，照日期、分類、金額算（SmallFishRules.testKey），每次跑都一樣：
    // 示範資料裡飲食、交通、購物各遇過，日用沒有；今天記一筆日用 100 剛好是稀有色。

    /// 圖鑑的格子寫那一類記過幾筆；遇過稀有色的那一格多一句；標題右邊多一行稀有色遇過幾種。
    func testSmallFishCountAndRare() {
        launch(extra: ["-rareFish"])
        openSmallFish()
        XCTAssertTrue(wait("smallFishRareScore", contains: "稀有色 3／67"), "飲食、交通、購物遇過稀有色")
        XCTAssertTrue(wait("smallFish_1", contains: "記過 174 筆"), "飲食記了一百多筆")
        XCTAssertTrue(wait("smallFish_1", contains: "遇過稀有色"))
        XCTAssertFalse(any("smallFish_104").label.contains("記過"), "還沒遇到的不寫幾筆")
        settledShot("287-圖鑑-記帳小魚-幾筆與稀有色")

        scrollDown(to: any("smallFish_4"))
        XCTAssertTrue(wait("smallFish_4", contains: "斑馬鰍"))
        XCTAssertTrue(wait("smallFish_4", contains: "記過 15 筆"), "日用記了 15 筆")
        XCTAssertFalse(any("smallFish_4").label.contains("稀有色"), "日用還沒遇過稀有色")
        scrollDown(to: any("smallFish_3"))
        XCTAssertTrue(wait("smallFish_3", contains: "記過 4 筆"), "購物記了 4 筆")
        XCTAssertTrue(wait("smallFish_3", contains: "遇過稀有色"))
        settledShot("288-圖鑑-記帳小魚-日用和購物")
    }

    /// 沒帶 -rareFish 的畫面測試沒有稀有色：別的測試不會多跳一張小卡。
    func testNoRareWithoutFlag() {
        launch()
        openSmallFish()
        XCTAssertTrue(wait("smallFishRareScore", contains: "稀有色 0／67"))
        XCTAssertFalse(any("smallFish_1").label.contains("稀有色"))
    }

    /// 第一次遇到某一種的稀有色：記一筆收掉之後升起小卡「遇到稀有色的斑馬鰍」；按好收掉。再記一筆一樣的不會再跳。
    func testSmallFishRareCard() {
        launch(extra: ["-rareFish"])
        XCTAssertTrue(menuButton.waitForExistence(timeout: 30))
        record("日用")
        XCTAssertTrue(any("smallFishMetTitle").waitForExistence(timeout: 30), "第一次遇到日用的稀有色要跳小卡")
        XCTAssertTrue(wait("smallFishMetTitle", contains: "遇到稀有色的斑馬鰍"))
        XCTAssertTrue(wait("smallFishMetNote", contains: "每 20 條有一條"))
        settledShot("289-記帳小魚-第一次遇到稀有色小卡")
        let okay = app.buttons["smallFishMetOK"]
        XCTAssertTrue(okay.waitForExistence(timeout: 10))
        okay.tap()
        XCTAssertTrue(disappears(any("smallFishMetTitle")), "按好要收掉小卡")

        record("日用")
        XCTAssertFalse(any("smallFishMetTitle").waitForExistence(timeout: 5), "同一種的稀有色第二次不再跳")
    }
}
