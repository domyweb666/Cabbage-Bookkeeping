import XCTest

/// 魚缸主題（夜光），截圖 540–559。入口在看魚頁右上角。
/// 啟動參數：`-tankTheme glow` 一打開就是選了夜光；要配 `-fullVersion`（買過）才會真的換上。
final class TankThemeTests: MuseumUITestCase {
    private let bought = ["-fullVersion", "-tankTheme", "glow"]

    /// 等立體畫面補畫好再拍。
    private func shot(_ name: String) {
        Thread.sleep(forTimeInterval: 2)
        let attachment = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }

    /// 從館裡點一缸，進看魚頁。
    private func look(at tank: String) {
        openSite(tank, "museum-tank-close")
        tap("museum-look-open", opens: "museum-look-back")
    }

    private func openThemes() {
        tap("tank-theme-open", opens: "tank-theme-glow")
    }

    private func isOn(_ theme: String) -> Bool {
        poll(patience) { self.any("tank-theme-\(theme)").isSelected }
    }

    // MARK: - 買過、選了夜光

    func testGlow() {
        launch("rich", extra: bought)
        reach("museum-card")
        shot("540-夜光-主畫面卡片")
        enterMuseum()
        let star = site("今天的招牌")
        shot("541-夜光-館")
        look(at: star)
        shot("542-夜光-看魚")

        openThemes()
        XCTAssertTrue(isOn("glow"), "買過又選了夜光，小卡上要是夜光那一格")
        shot("543-夜光-主題小卡")
        any("tank-theme-original").tapMenuRow()
        XCTAssertTrue(isOn("original"), "點原本要換回原本")
        shot("544-主題小卡-換回原本")
        any("tank-theme-glow").tapMenuRow()
        XCTAssertTrue(isOn("glow"), "買過的人點夜光直接換，不出付費頁")
        XCTAssertFalse(any("fullBuy").exists)
        tapAway("tank-theme-close")
        shot("545-夜光-看魚-換回來")
    }

    /// 有背板的小缸、另一種缸。
    func testGlowOtherTanks() {
        launch("mid", extra: bought)
        enterMuseum()
        let tank = site("人氣")
        shot("546-夜光-館-第一館")
        look(at: tank)
        shot("547-夜光-看魚-第一缸")
        if any("museum-look-next").exists {
            tap("museum-look-next") { true }
            shot("548-夜光-看魚-下一缸")
        }
    }

    func testGlowDark() {
        launch("rich", extra: bought + ["-forceDark"])
        reach("museum-card")
        shot("549-深色-夜光-主畫面卡片")
        enterMuseum()
        let star = site("今天的招牌")
        shot("550-深色-夜光-館")
        look(at: star)
        shot("551-深色-夜光-看魚")
        openThemes()
        shot("552-深色-夜光-主題小卡")
    }

    // MARK: - 沒買

    func testLockedOpensPaywall() {
        launch("mid")
        enterMuseum()
        look(at: site("人氣"))
        openThemes()
        XCTAssertTrue(isOn("original"))
        XCTAssertTrue(label("tank-theme-glow").contains("要完整版"), "沒買的人，夜光那格要說要完整版")
        shot("553-沒買-主題小卡")

        tap("tank-theme-glow", opens: "fullReason")
        XCTAssertTrue(label("fullReason").contains("夜光"))
        shot("554-沒買-點夜光-付費頁")

        // 假商店買得成：付費頁自己關，接著換上夜光。
        tapAway("fullBuy")
        XCTAssertTrue(isOn("glow"), "買好要直接換成夜光")
        shot("555-買好-換成夜光")
    }

    /// 選過夜光、現在沒有完整版（例如退款）：畫面是原本的，小卡上夜光鎖著。
    func testPickedButNotBought() {
        launch("mid", extra: ["-tankTheme", "glow"])
        enterMuseum()
        look(at: site("人氣"))
        shot("556-選過沒買-看魚是原本")
        openThemes()
        XCTAssertTrue(isOn("original"), "沒有完整版就用原本的")
        XCTAssertTrue(label("tank-theme-glow").contains("要完整版"))
        shot("557-選過沒買-主題小卡")
    }
}
