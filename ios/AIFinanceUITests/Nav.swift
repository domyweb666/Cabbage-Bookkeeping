import XCTest

/// 全部畫面測試共用的找路（2026-12-25 底部三格：水族館、記一筆、帳本）。
/// 找路的方法變了只改這裡，各檔自己的 backToHome、openMenu 都叫它。
/// CI 的模擬器偶爾吃掉第一下，所以點了沒反應會再點，最多三次。
extension XCUIApplication {
    /// 分頁列的「帳本」。兩個根頁都有，推進去的頁沒有，點得到就是停在根頁。
    var ledgerTab: XCUIElement { buttons["tab-ledger"] }

    var isAtRoot: Bool { ledgerTab.exists && ledgerTab.isHittable }

    private func anything(_ id: String) -> XCUIElement {
        descendants(matching: .any)[id].firstMatch
    }

    /// 關得掉視窗、退得出全螢幕的按鈕。
    private static let closers = [
        "savingsDone", "categoriesDone", "budgetCancel", "entryCancel", "reconcileClose", "reconcileCancel",
        "museum-dex-close", "museum-tank-close", "museum-build-close", "museum-star-close",
        "museum-look-back", "ledgerSwitchDone", "dayLookupDone",
    ]

    /// 退回根頁：推進去的頁按返回、開著的視窗關掉，一層一層來。
    func popToRoot() {
        for _ in 0..<8 {
            if isAtRoot { return }
            let named = buttons["BackButton"].firstMatch
            if named.exists, named.isHittable {
                named.tap()
            } else if let id = Self.closers.first(where: { anything($0).exists && anything($0).isHittable }) {
                anything(id).tap()
            } else {
                let bar = navigationBars.buttons.firstMatch
                if bar.exists, bar.isHittable { bar.tap() }
            }
            _ = ledgerTab.waitForExistence(timeout: 3)
            Thread.sleep(forTimeInterval: 0.5)
        }
        XCTAssertTrue(ledgerTab.waitForExistence(timeout: 30), "要回到有分頁列的那一頁")
    }

    func goLedger() {
        popToRoot()
        guard !buttons["monthTitle"].exists else { return }
        tapUntil("tab-ledger", shows: "monthTitle")
    }

    /// 新的館。舊水族館（-oldAquarium）用 open("水族館")。
    /// 資源列（museum-tickets）帳本上也有，所以拿館才有的「收藏」認。
    func goMuseum() {
        popToRoot()
        guard !anything("museum-dex").exists else { return }
        tapUntil("tab-museum", shows: "museum-dex")
    }

    /// 舊選單的十個名字，各自對到現在的入口。
    func open(_ label: String) {
        switch label {
        case "明細", "帳本": goLedger()
        case "水族館": openAquariumTab()
        case "分析": fromLedger("analysisButton", shows: "analysisMode")
        case "設定": fromLedger("settingsButton", shows: "ledgersRow")
        case "預算": openBudget()
        case "對帳":
            open("設定")
            tapUntil("reconcileRow", shows: "reconcileIntro")
        case "成就", "貼紙": openAchievements()
        case "固定支出":
            openBudget()
            tapUntil("budgetFixed", shows: "fixedAdd")
        case "常用分類":
            fromLedger("entryButton", shows: "entrySave")
            tapUntil("editCategories", shows: "categoriesDone")
        case "存錢":
            goLedger()
            tapUntil(anything("savingsBar").exists ? "savingsBar" : "savingsEntry", shows: "savingsDone")
        default: XCTFail("不知道「\(label)」要從哪裡進")
        }
    }

    private func openAquariumTab() {
        popToRoot()
        guard buttons["monthTitle"].exists else { return }
        tapUntil("tab-museum", shows: arguments("-oldAquarium") ? "aquariumStatus" : "museum-dex")
    }

    private func openBudget() {
        goLedger()
        tapUntil(anything("homeBudgetEdit").exists ? "homeBudgetEdit" : "homeBudgetButton", shows: "budgetHint")
    }

    /// 有館的從收藏進，沒有館的在設定頁。
    private func openAchievements() {
        popToRoot()
        if buttons["tab-museum"].exists, !arguments("-oldAquarium") {
            goMuseum()
            tapUntil("museum-dex", shows: "collection-tab-stickers")
            tapUntil("collection-tab-stickers", shows: "achievementsSummary")
        } else {
            open("設定")
            tapUntil("achievementsRow", shows: "achievementsSummary")
        }
    }

    private func arguments(_ name: String) -> Bool { launchArguments.contains(name) }

    private func fromLedger(_ id: String, shows landmark: String) {
        goLedger()
        tapUntil(id, shows: landmark)
    }

    /// 點到 landmark 出來為止。在畫面外就先捲到按得到。
    private func tapUntil(_ id: String, shows landmark: String) {
        let button = anything(id)
        XCTAssertTrue(button.waitForExistence(timeout: 30), "找不到 \(id)")
        for _ in 0..<4 where !button.isHittable { swipeUp(velocity: .slow) }
        for _ in 0..<6 where !button.isHittable { swipeDown(velocity: .slow) }
        for _ in 0..<3 {
            if button.exists { button.tapMenuRow() }
            if anything(landmark).waitForExistence(timeout: 10) { return }
        }
        XCTFail("點了 \(id)，\(landmark) 沒有出來")
    }
}
