import XCTest

/// 暫時的：走一遍支援對話並截圖。絕不按「傳送」，後面接的是正式資料庫。
final class SupportShots: XCTestCase {
    private let app = XCUIApplication()

    func testLight() { walk("light", extra: []) }
    func testDark() { walk("dark", extra: ["-forceDark"]) }
    func testLarge() {
        walk("large", extra: ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"])
    }

    private func shot(_ name: String) {
        Thread.sleep(forTimeInterval: 1.5)
        let item = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        item.name = name
        item.lifetime = .keepAlways
        add(item)
    }

    private func button(_ label: String) -> XCUIElement {
        app.buttons.matching(NSPredicate(format: "label CONTAINS %@", label)).firstMatch
    }

    /// 導覽列有標題、返回鍵按得到。壞了只記一筆，繼續截圖。
    private func checkBar(_ title: String, _ mode: String) {
        let bar = app.navigationBars[title]
        let found = bar.waitForExistence(timeout: 5)
        let back = bar.buttons.firstMatch
        print("導覽列 \(mode)「\(title)」在=\(found) 返回鍵=\(found && back.isHittable) 標籤=\(found && back.exists ? back.label : "無")")
        XCTAssertTrue(found, "\(mode)：「\(title)」的導覽列不見了")
        XCTAssertTrue(found && back.isHittable, "\(mode)：「\(title)」的返回鍵按不到")
    }

    /// 按返回鍵；沒有就從左邊緣往右滑。
    private func goBack() {
        let back = app.navigationBars.buttons.firstMatch
        if back.exists, back.isHittable {
            back.tap()
        } else {
            app.coordinate(withNormalizedOffset: CGVector(dx: 0, dy: 0.4))
                .press(forDuration: 0.1, thenDragTo: app.coordinate(withNormalizedOffset: CGVector(dx: 0.9, dy: 0.4)))
        }
    }

    private func walk(_ mode: String, extra: [String]) {
        continueAfterFailure = true
        app.launchArguments = [
            "-memoryStore", "-today", "2026-11-25", "-noAutoEntry",
            "-AppleLanguages", "(zh-Hant)", "-AppleLocale", "zh_TW",
        ] + extra
        app.launch()

        let menu = app.buttons["menuButton"]
        XCTAssertTrue(menu.waitForExistence(timeout: 30))
        let settings = app.buttons["menu_設定"]
        for _ in 0..<3 where !settings.exists {
            menu.tap()
            _ = settings.waitForExistence(timeout: 5)
        }
        let side = app.descendants(matching: .any)["sideMenu"].firstMatch
        for _ in 0..<4 where !settings.isHittable && side.exists { side.swipeUp(velocity: .slow) }
        settings.tap()
        XCTAssertTrue(app.buttons["ledgersRow"].waitForExistence(timeout: 30))

        let row = app.buttons["supportChatRow"]
        for _ in 0..<25 where !(row.exists && row.isHittable && row.frame.maxY < app.frame.height * 0.8) {
            app.swipeUp(velocity: .slow)
        }
        shot("\(mode)-1-settings")
        let new = button("回報新問題")
        for _ in 0..<3 where !new.exists {
            row.tap()
            _ = new.waitForExistence(timeout: 8)
        }
        guard new.exists else { return XCTFail("\(mode)：進不了我的回報") }
        shot("\(mode)-2-list")
        checkBar("支援對話", mode)
        if mode == "large" {
            app.swipeUp()
            shot("\(mode)-2b-list-bottom")
            app.swipeDown()
        }

        let field = app.descendants(matching: .any)
            .matching(NSPredicate(format: "elementType IN {49, 52}")).firstMatch
        for _ in 0..<3 where !field.exists {
            new.tap()
            _ = field.waitForExistence(timeout: 8)
        }
        guard field.exists else { return XCTFail("\(mode)：進不了對話頁") }
        shot("\(mode)-3-chat")
        checkBar("回報新問題", mode)
        if mode == "large" {
            app.swipeUp()
            shot("\(mode)-3b-chat-bottom")
            app.swipeDown()
        }

        field.tap()
        _ = app.keyboards.firstMatch.waitForExistence(timeout: 5)
        field.typeText("分析頁的圓餅圖顏色太接近，分不出來\n第二行")
        shot("\(mode)-4-typing")
        XCTAssertTrue(button("傳送").isEnabled, "有字就能送（只看狀態，不按）")
        XCTAssertTrue(button("附上截圖").exists)
        checkBar("回報新問題", mode)

        goBack()
        XCTAssertTrue(new.waitForExistence(timeout: 10), "\(mode)：從對話頁退不回清單")
        checkBar("支援對話", mode)
        goBack()
        XCTAssertTrue(row.waitForExistence(timeout: 10), "\(mode)：從清單退不回設定頁")
        shot("\(mode)-5-back")
        checkBar("設定", mode)
        goBack()
        XCTAssertTrue(menu.waitForExistence(timeout: 10), "\(mode)：退不回主畫面")
        shot("\(mode)-6-home")
    }
}
