import XCTest

/// 水族館的 3D 樣張（C 館，白天和晚上）。只拍圖，給人跟草稿並排看。截圖編號 400 起。
final class MuseumSampleTests: XCTestCase {
    private func open(hall: Int, dark: Bool, still: Bool = true) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = [
            "-memoryStore", "-noAutoEntry", "-AppleLanguages", "(zh-Hant)", "-AppleLocale", "zh_TW",
            "-museumSample", "\(hall)", "-today", "2026-12-23",
        ]
        if dark { app.launchArguments.append("-forceDark") }
        if still { app.launchArguments.append("-museumStill") }
        app.launch()
        XCTAssertTrue(app.staticTexts["今天校外教學要來"].waitForExistence(timeout: 60))
        Thread.sleep(forTimeInterval: 3)
        return app
    }

    private func shot(_ name: String) {
        let attachment = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }

    func testDay() {
        _ = open(hall: 0, dark: false)
        shot("400-淺海館-白天")
        _ = open(hall: 1, dark: false)
        shot("401-珊瑚館-白天")
    }

    func testNight() {
        _ = open(hall: 0, dark: true)
        shot("402-淺海館-晚上")
        _ = open(hall: 1, dark: true)
        shot("403-珊瑚館-晚上")
    }

    /// 動著的時候也畫得出來，切館和拖曳不會壞。
    func testMovesAndDrags() {
        let app = open(hall: 0, dark: false, still: false)
        shot("404-動著-一")
        Thread.sleep(forTimeInterval: 1)
        shot("405-動著-二")
        let middle = app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
        middle.press(forDuration: 0.1, thenDragTo: middle.withOffset(CGVector(dx: 80, dy: 60)))
        shot("406-拖過")
        app.buttons["museum-hall-1"].tap()
        Thread.sleep(forTimeInterval: 2)
        XCTAssertTrue(app.staticTexts["今天校外教學要來"].exists)
        shot("407-切到珊瑚館")
    }
}
