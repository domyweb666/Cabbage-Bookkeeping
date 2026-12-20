import XCTest

/// 圖鑑、孵化、造景（白菜水族館第二段，多米 2026-12-20）：水族館頁上的「圖鑑」「造景」兩個入口推進去的頁。
/// 截圖編號 235 到 244。helper 照 AchievementsTests、ReconcileTests 抄（那邊是 private），改那邊不影響這裡。
///
/// 資料：示範資料 byCategory（用了四個月，每天都有記），今天固定 11/25，水族館帶 -aquarium 才出現。
/// - 進水族館那天（今天）才開始算，所以條件早就做到的魚（孔雀魚、小丑魚）遇到的日期是 2026/11/25。
/// - 飼料也是從今天起算，手上大概是 0 或 3 份，孔雀魚要 5 份：測試不假設孵得起，按鈕能按就孵、不能按就看「還差幾份」。
/// - 沒對過帳，珍珠是 0：造景點了會寫還差幾顆；哪天示範資料有珍珠了，就走確認那一條。
/// - 沒有存錢，儲蓄深海的魚都還沒遇到，進度 0%。
final class AquariumDexTests: XCTestCase {
    private var app: XCUIApplication!

    private let fishIDs = [
        "D01", "D02", "D03", "D04", "D05", "D06", "D07", "D08", "D09", "D10", "D11", "D12",
        "F01", "F02", "F03", "S01", "S02", "S03",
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
        for _ in 0..<6 where !(element.exists && element.isHittable) || isUnderBottomBar(element) {
            app.swipeUp(velocity: .slow)
        }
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
        item.tap()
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
        enter("aquariumDex", lands: "dexFeed")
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

    // MARK: - 圖鑑、詳情、孵化

    /// 圖鑑 18 格都在；條件早就做到的已經遇到，點開有條件和遇到的日期；還沒遇到的寫條件和數到哪。
    func testDexPageAndDetails() {
        launch()
        openDex()
        XCTAssertTrue(wait("dexFeed", contains: "飼料"))
        XCTAssertTrue(wait("fish_D01", contains: "孔雀魚"))
        XCTAssertTrue(wait("fish_D01", contains: "遇到了"), "記過帳，孔雀魚已經遇到")
        XCTAssertTrue(wait("fish_D02", contains: "小丑魚"))
        XCTAssertTrue(wait("fish_D02", contains: "遇到了"), "記了四個月，小丑魚已經遇到")
        settledShot("235-圖鑑")

        // 遇到了的：條件、哪天遇到，下面有孵化鈕。飼料夠不夠看當天，兩種都驗。
        openDetail("D01")
        XCTAssertTrue(wait("fishName", contains: "孔雀魚"))
        XCTAssertTrue(wait("fishCondition", contains: "記下第一筆"))
        XCTAssertTrue(wait("fishMetDay", contains: "2026/11/25 遇到"))
        let hatch = app.buttons["fishHatch"]
        XCTAssertTrue(hatch.waitForExistence(timeout: 10), "遇到了、日常缸的魚要有孵化鈕")
        XCTAssertTrue(hatch.label.contains("5 份飼料"), "按鈕寫要幾份，現在是「\(hatch.label)」")
        settledShot("236-圖鑑-詳情-遇到了")
        if hatch.isEnabled {
            hatch.tap()
            XCTAssertTrue(any("fishHatchedDay").waitForExistence(timeout: 30), "孵出來當場寫哪天孵的")
            XCTAssertTrue(wait("fishStatus", contains: "在日常缸裡游"))
            XCTAssertTrue(disappears(hatch), "孵出來之後沒有孵化鈕")
        } else {
            XCTAssertTrue(wait("fishStatus", contains: "還差"), "飼料不夠要寫還差幾份")
            XCTAssertTrue(wait("fishStatus", contains: "份飼料"))
        }
        closeDetail()

        // 18 格都在。格子是捲到才畫的，一路往下捲著看。
        for id in fishIDs {
            scrollTo(app.buttons["fish_\(id)"])
        }

        // 還沒遇到的：名字和條件照樣明寫，寫數到哪，沒有孵化鈕。
        XCTAssertTrue(wait("fish_S03", contains: "皇帶魚"))
        XCTAssertTrue(wait("fish_S03", contains: "還沒遇到"))
        openDetail("S03")
        XCTAssertTrue(wait("fishName", contains: "皇帶魚"))
        XCTAssertTrue(wait("fishCondition", contains: "儲蓄深海到過 100%"))
        XCTAssertTrue(wait("fishProgress", contains: "0%／100%"))
        XCTAssertTrue(wait("fishStatus", contains: "還沒遇到"))
        XCTAssertFalse(app.buttons["fishHatch"].exists, "還沒遇到不放孵化鈕")
        settledShot("237-圖鑑-詳情-還沒遇到")
        closeDetail()

        // 最下面是訪客簿。
        let visitors = any("dexVisitorTitle")
        scrollTo(visitors)
        XCTAssertTrue(visitors.label.contains("訪客簿"))
        settledShot("238-圖鑑-下半-訪客簿")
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
        // 確認框上的按鈕用字找：系統的確認框不一定帶得到 identifier。
        let byID = app.buttons["decorBuy"]
        let confirm = byID.waitForExistence(timeout: 3) ? byID : app.buttons["放進缸裡"]
        if confirm.waitForExistence(timeout: 3) {
            confirm.tap()
            XCTAssertTrue(wait("decor_G01", contains: "放進缸裡了"), "買了之後那一格寫放進缸裡了")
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
        XCTAssertTrue(wait("fishCondition", contains: "記下第一筆"))
        settledShot("244-大字-圖鑑-詳情")
        XCTAssertTrue(app.buttons["fishClose"].isHittable, "大字時關閉按得到")
        closeDetail()
    }
}
