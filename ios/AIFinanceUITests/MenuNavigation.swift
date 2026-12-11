import XCTest

/// 多米 2026-12-10 拿掉下面的分頁列，改成主畫面加側邊選單。畫面測試換頁都走這裡。
extension XCUIApplication {
    /// 側邊選單的一列。可以用頁的 id（home、analysis、budget、achievements、settings），
    /// 也可以用以前分頁列的字（明細、分析、設定），舊的測試不用改字。
    static func menuID(_ page: String) -> String {
        switch page {
        case "明細", "主畫面", "home": "home"
        case "分析", "analysis": "analysis"
        case "預算", "budget": "budget"
        case "成就", "achievements": "achievements"
        case "設定", "settings": "settings"
        default: page
        }
    }

    /// 打開側邊選單，點那一頁，等選單收起來。CI 的模擬器偶爾吃掉第一下，沒打開就再點，最多三次。
    func goTo(_ page: String) {
        let id = Self.menuID(page)
        // 已經在主畫面就不用開選單。
        if id == "home", buttons["homeEntry"].exists, !buttons["menuDim"].exists { return }
        let row = buttons["menu_\(id)"]
        let menu = buttons["menuButton"].firstMatch
        backToTopPage(menu)
        for _ in 0..<3 {
            if row.exists { break }
            XCTAssertTrue(menu.waitForExistence(timeout: 30), "每一頁左上角都要有選單鈕")
            menu.tap()
            if row.waitForExistence(timeout: 5) { break }
        }
        XCTAssertTrue(row.exists, "側邊選單要有\(page)")
        row.tap()
        let gone = XCTNSPredicateExpectation(predicate: NSPredicate(format: "exists == false"), object: row)
        XCTAssertEqual(XCTWaiter.wait(for: [gone], timeout: 10), .completed, "點了之後選單要收起來")
    }

    /// 選單鈕只在每一頁的最上層。推進去的頁（帳本清單、常用分類、存錢）先按左上角返回，最多四層。
    private func backToTopPage(_ menu: XCUIElement) {
        for _ in 0..<4 {
            if menu.waitForExistence(timeout: 2) { return }
            let back = navigationBars.buttons.element(boundBy: 0)
            guard back.exists else { return }
            back.tap()
        }
    }

    /// 主畫面最下面的大顆「記一筆」，點了等「記下」出現。
    func openEntryFromHome() {
        goTo("home")
        let add = buttons["homeEntry"]
        XCTAssertTrue(add.waitForExistence(timeout: 30))
        add.tap()
        // CI 的模擬器偶爾吃掉第一下，沒彈出來就再點一次。
        if !buttons["entrySave"].waitForExistence(timeout: 10), add.exists, add.isHittable { add.tap() }
        XCTAssertTrue(buttons["entrySave"].waitForExistence(timeout: 30))
    }
}
