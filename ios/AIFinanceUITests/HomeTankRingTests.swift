import XCTest

/// 主畫面的 3D 轉盤魚缸（多米 2026-12-23）。截圖編號 340 到 353。
/// 畫面測試裡魚缸停住不動，這裡驗的是換缸、點擊、捲動和底下的字。只有 testTankMoves 讓它動，連拍幾張看動態；順不順要看真機。
/// helper 照 AquariumFeelTests 抄（那邊是 private）。
///
/// 數字從 FinanceCore 的 DemoData 來，今天固定 11/25：
/// - byCategory：飲食 6,670／6,000（超出 670）、交通 5,450／6,000（還剩 550）、居住剛好用完、購物 800／2,000（還剩 1,200）。
///   超出的只有飲食，所以一打開看的是飲食。
/// - steady：只訂了總預算 24,000，花了 23,090，還能花 910，只有「這個月」一缸。
final class HomeTankRingTests: XCTestCase {
    private var app: XCUIApplication!

    override func setUp() {
        continueAfterFailure = false
        app = XCUIApplication()
        app.launchArguments = [
            "-memoryStore", "-slowToast", "-today", "2026-11-25",
            "-AppleLanguages", "(zh-Hant)", "-AppleLocale", "zh_TW",
            "-noAutoEntry", "-aquarium",
        ]
    }

    private func launch(demo: String = "byCategory", extra: [String] = []) {
        app.launchArguments += ["-demo", demo] + extra
        app.launch()
        XCTAssertTrue(any("homeTanks").waitForExistence(timeout: 60), "主畫面要有魚缸")
    }

    /// 等動畫跑完再拍。
    private func settledShot(_ name: String) {
        Thread.sleep(forTimeInterval: 1)
        let attachment = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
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

    private func isSelected(_ element: XCUIElement, timeout: TimeInterval = 10) -> Bool {
        let expectation = XCTNSPredicateExpectation(predicate: NSPredicate(format: "selected == true"), object: element)
        return XCTWaiter.wait(for: [expectation], timeout: timeout) == .completed
    }

    /// 在魚缸上從一點拖到另一點（都是魚缸裡的比例）。
    private func drag(from start: CGVector, to end: CGVector) {
        let tank = any("homeTanks")
        tank.coordinate(withNormalizedOffset: start)
            .press(forDuration: 0.05, thenDragTo: tank.coordinate(withNormalizedOffset: end))
    }

    // MARK: - 換缸

    /// 四缸都有名字可以點；一打開看超出的飲食；點交通就換成交通。
    func testNamesSwitchTank() {
        launch()
        for name in ["居住", "飲食", "交通", "購物"] {
            let chip = app.buttons["homeTank_\(name)"]
            XCTAssertTrue(chip.waitForExistence(timeout: 10), "\(name)要有名字可以點")
            XCTAssertTrue(chip.isHittable, "\(name)要按得到")
            XCTAssertGreaterThanOrEqual(chip.frame.height, 43.5, "\(name)要夠高才好按")
        }
        XCTAssertTrue(wait("homeTankNow", contains: "飲食 超出 670"), "一打開先看超出的那一缸")
        XCTAssertTrue(isSelected(app.buttons["homeTank_飲食"]))
        settledShot("340-轉盤魚缸-一打開")

        app.buttons["homeTank_交通"].tap()
        XCTAssertTrue(wait("homeTankNow", contains: "交通還能花 550"))
        XCTAssertTrue(isSelected(app.buttons["homeTank_交通"]))
        XCTAssertFalse(app.buttons["homeTank_飲食"].isSelected, "一次只選一缸")
        settledShot("341-轉盤魚缸-換到交通")
    }

    /// 左右滑魚缸換一缸，滑回來是原來那缸。
    func testSwipeSwitchesTank() {
        launch()
        XCTAssertTrue(wait("homeTankNow", contains: "飲食"))
        drag(from: CGVector(dx: 0.75, dy: 0.5), to: CGVector(dx: 0.25, dy: 0.5))
        let changed = XCTNSPredicateExpectation(
            predicate: NSPredicate(format: "NOT (label CONTAINS %@)", "飲食"), object: any("homeTankNow")
        )
        XCTAssertEqual(XCTWaiter.wait(for: [changed], timeout: 10), .completed, "左滑要換一缸")
        settledShot("342-轉盤魚缸-左滑之後")
        drag(from: CGVector(dx: 0.25, dy: 0.5), to: CGVector(dx: 0.75, dy: 0.5))
        XCTAssertTrue(wait("homeTankNow", contains: "飲食", timeout: 10), "右滑回來")
    }

    // MARK: - 不擋到別的

    /// 手指放在魚缸上往上推，頁面照樣捲。
    func testVerticalDragScrollsPage() {
        launch()
        let total = any("monthTotal")
        XCTAssertTrue(total.waitForExistence(timeout: 10))
        let before = total.frame.minY
        drag(from: CGVector(dx: 0.5, dy: 0.8), to: CGVector(dx: 0.5, dy: 0.1))
        Thread.sleep(forTimeInterval: 1)
        XCTAssertTrue(!total.exists || total.frame.minY < before - 50, "頁面要跟著往上捲")
        settledShot("343-轉盤魚缸-頁面捲動")
    }

    /// 點魚缸去水族館，回來還是同一缸。
    func testTapOpensAquariumAndBack() {
        launch()
        app.buttons["homeTank_交通"].tap()
        XCTAssertTrue(wait("homeTankNow", contains: "交通"))
        // CI 的模擬器偶爾吃掉第一下，沒過去就再點，最多三次。
        for _ in 0..<3 {
            if any("homeTanks").isHittable { any("homeTanks").tap() }
            if any("aquariumStatus").waitForExistence(timeout: 10) { break }
        }
        XCTAssertTrue(any("aquariumStatus").exists, "點魚缸要到水族館")

        let named = app.navigationBars.buttons["BackButton"]
        let back = named.exists ? named : app.navigationBars.buttons.firstMatch
        back.tap()
        XCTAssertTrue(any("homeTanks").waitForExistence(timeout: 30))
        XCTAssertTrue(wait("homeTankNow", contains: "交通還能花 550"), "回來還是剛才那一缸")
    }

    // MARK: - 記一筆

    /// 看著飲食時記一筆購物 500：轉到購物，還能花從 1,200 變 700。
    func testEntryTurnsToItsTank() {
        launch()
        XCTAssertTrue(wait("homeTankNow", contains: "飲食"))
        let add = app.buttons["entryButton"]
        XCTAssertTrue(add.waitForExistence(timeout: 30))
        for _ in 0..<3 {
            if add.exists, add.isHittable { add.tap() }
            if app.buttons["entrySave"].waitForExistence(timeout: 10) { break }
        }
        for key in ["5", "00"] { app.buttons["key_\(key)"].tap() }
        app.buttons["category_購物"].tap()
        app.buttons["entrySave"].tap()
        XCTAssertTrue(disappears(app.buttons["entrySave"]), "記下之後記一筆要收起來")

        XCTAssertTrue(wait("homeTankNow", contains: "購物還能花 700"), "要轉到購物，金額也變了")
        XCTAssertTrue(isSelected(app.buttons["homeTank_購物"]))
        settledShot("344-轉盤魚缸-記一筆購物")
    }

    // MARK: - 會動

    /// 魚真的在游：隔兩秒的魚缸畫面不一樣。再連拍轉缸和掉魚那兩下，給人看的。
    func testTankMoves() {
        launch(extra: ["-movingTanks"])
        XCTAssertTrue(wait("homeTankNow", contains: "飲食"))
        Thread.sleep(forTimeInterval: 2)
        let before = any("homeTanks").screenshot().pngRepresentation
        burst("349-會動-游", count: 1)
        Thread.sleep(forTimeInterval: 2)
        XCTAssertNotEqual(before, any("homeTanks").screenshot().pngRepresentation, "魚要在游")
        burst("350-會動-過兩秒", count: 1)

        app.buttons["homeTank_交通"].tap()
        burst("351-會動-轉缸", count: 4)

        app.buttons["entryButton"].tap()
        XCTAssertTrue(app.buttons["entrySave"].waitForExistence(timeout: 30))
        for key in ["5", "00"] { app.buttons["key_\(key)"].tap() }
        app.buttons["category_購物"].tap()
        app.buttons["entrySave"].tap()
        burst("352-會動-掉魚", count: 8)
        XCTAssertTrue(wait("homeTankNow", contains: "購物還能花 700"))
        settledShot("353-會動-掉完")
    }

    /// 不等畫面靜下來，連著拍。
    private func burst(_ name: String, count: Int) {
        for index in 1...count {
            let attachment = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
            attachment.name = count == 1 ? name : "\(name)-\(index)"
            attachment.lifetime = .keepAlways
            add(attachment)
        }
    }

    // MARK: - 只有一缸

    func testSingleTankHasNoNames() {
        launch(demo: "steady")
        XCTAssertTrue(wait("homeTankNow", contains: "這個月還能花 910"))
        let names = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH %@", "homeTank_"))
        XCTAssertEqual(names.count, 0, "只有一缸就沒有東西可以換")
        settledShot("345-轉盤魚缸-只有總預算")
    }

    // MARK: - 深色、大字

    func testInDark() {
        launch(extra: ["-forceDark"])
        XCTAssertTrue(wait("homeTankNow", contains: "飲食"))
        settledShot("346-深色-轉盤魚缸")
    }

    /// 大字時分類名會換行，每一個都在畫面裡、點得到。
    func testInLargeText() {
        launch(extra: ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityL"])
        settledShot("347-大字-轉盤魚缸")
        let window = app.windows.firstMatch.frame
        let entry = app.buttons["entryButton"]
        for name in ["居住", "飲食", "交通", "購物"] {
            let chip = app.buttons["homeTank_\(name)"]
            for _ in 0..<5 where !chip.exists || chip.frame.maxY > entry.frame.minY { app.swipeUp(velocity: .slow) }
            XCTAssertTrue(chip.exists, "\(name)要有名字可以點")
            XCTAssertGreaterThanOrEqual(chip.frame.minX, window.minX)
            XCTAssertLessThanOrEqual(chip.frame.maxX, window.maxX)
        }
        app.buttons["homeTank_購物"].tap()
        XCTAssertTrue(wait("homeTankNow", contains: "購物還能花 1,200"))
        settledShot("348-大字-轉盤魚缸的分類名")
    }
}
