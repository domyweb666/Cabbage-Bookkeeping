import XCTest

/// 換材料（2026-12-27 接手水族館）：3 份同一種換 1 份自選材料，自己按才換。從資源列點材料進去，館和帳本都有。
/// 截圖 697 到 699。資料用 -museumDemo mid：海藻 6、礁石 3、珊瑚 1、貝殼 0、自選材料 0。
final class MuseumSwapUITests: MuseumUITestCase {
    /// 等視窗升完再拍。
    private func shot(_ name: String) {
        Thread.sleep(forTimeInterval: 2)
        let attachment = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }

    /// 海藻 6 份換兩次、礁石 3 份換一次，自選材料多 3 份；珊瑚只有 1 份，按鈕不能按。
    func testSwapThreeForOne() throws {
        launch("mid")
        let free = try held("自選材料")
        XCTAssertEqual(try held("海藻"), 6)
        XCTAssertEqual(try held("礁石"), 3)
        XCTAssertEqual(try held("珊瑚"), 1)

        openSwap()
        XCTAssertTrue(app.staticTexts["換材料"].exists, "視窗標題")
        XCTAssertTrue(text("3 份同一種，換 1 份自選材料").exists, "要說幾份換幾份")
        expect("museum-swap-free", free, "最上面寫自選材料現在有幾份")
        expect("museum-swap-held-food", 6, "每一種寫你有幾份")
        XCTAssertTrue(any("museum-swap-food").isEnabled)
        XCTAssertTrue(any("museum-swap-ride").isEnabled)
        XCTAssertFalse(any("museum-swap-fun").isEnabled, "珊瑚只有 1 份，不夠換")
        XCTAssertFalse(any("museum-swap-shop").isEnabled, "貝殼一份都沒有")
        shot("697-換材料")

        tap("museum-swap-food") { number("museum-swap-held-food") == 3 }
        expect("museum-swap-free", free + 1, "換一次多 1 份自選材料")
        tap("museum-swap-food") { number("museum-swap-held-food") == 0 }
        expect("museum-swap-free", free + 2, "海藻 6 份可以換兩次")
        XCTAssertFalse(any("museum-swap-food").isEnabled, "海藻換光了")

        tap("museum-swap-ride") { number("museum-swap-held-ride") == 0 }
        expect("museum-swap-free", free + 3, "礁石 3 份可以換一次")
        XCTAssertFalse(any("museum-swap-ride").isEnabled)
        expect("museum-swap-held-fun", 1, "沒按的不會動")
        shot("698-換材料-換完")

        tapAway("museum-swap-done")
        expectHeld("自選材料", free + 3, "換到的要進口袋")
        expectHeld("海藻", 0, "海藻用掉 6 份")
        expectHeld("礁石", 0, "礁石用掉 3 份")
        expectHeld("珊瑚", 1, "珊瑚沒動")
    }

    /// 關掉不會換；帳本上那一條也進得去，換了館裡跟著變。
    func testOpensFromLedgerToo() throws {
        launch("mid")
        let food = try held("海藻")
        openSwap()
        tapAway("museum-swap-close")
        expectHeld("海藻", food, "只打開、沒按，不會換")

        backToHome()
        openSwap()
        shot("699-帳本-換材料")
        tap("museum-swap-food") { number("museum-swap-held-food") == food - 3 }
        tapAway("museum-swap-done")
        expectHeld("海藻", food - 3, "在帳本換的，館裡一樣少 3 份")
    }
}
