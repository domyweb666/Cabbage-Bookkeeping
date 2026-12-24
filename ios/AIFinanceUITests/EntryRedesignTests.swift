import XCTest

/// 記一筆改版（多米 2026-12-15）：備註搬到最上面、打字時出現以前寫過的備註、連續記帳換成膠囊開關、
/// 「一次性」的按鈕拿掉、查某一天也能記一筆、主畫面的記一筆點了再取消還停在主畫面。
/// 截圖編號 120 起。helper 照 AIFinanceUITests 抄（那邊是 private），改那邊不影響這裡。
///
/// 備註建議用 DemoData.fresh（今天 11/25）：照最近用過的排是 外套、便當、影音月費、機車維修、加油、早餐。
final class EntryRedesignTests: XCTestCase {
    private var app: XCUIApplication!

    override func setUp() {
        continueAfterFailure = false
        app = XCUIApplication()
        app.launchArguments = [
            "-memoryStore", "-slowToast", "-today", "2026-11-25",
            "-AppleLanguages", "(zh-Hant)", "-AppleLocale", "zh_TW",
            // 開 app 不自動彈記一筆，每條從明細開始。
            "-noAutoEntry",
        ]
    }

    // MARK: - 小工具（照抄 AIFinanceUITests）

    private func launch(demo: String? = nil, extra: [String] = []) {
        if let demo { app.launchArguments += ["-demo", demo] }
        app.launchArguments += extra
        app.launch()
    }

    private func shot(_ name: String) {
        let attachment = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }

    /// 等鍵盤、選中的動畫跑完再拍。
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

    private func row(_ fragments: String...) -> XCUIElement {
        let format = fragments.map { _ in "label CONTAINS %@" }.joined(separator: " AND ")
        return app.buttons.containing(NSPredicate(format: format, argumentArray: fragments)).firstMatch
    }

    private func disappears(_ element: XCUIElement, timeout: TimeInterval = 30) -> Bool {
        let expectation = XCTNSPredicateExpectation(predicate: NSPredicate(format: "exists == false"), object: element)
        return XCTWaiter.wait(for: [expectation], timeout: timeout) == .completed
    }

    private func waitHittable(_ element: XCUIElement, timeout: TimeInterval = 10) -> Bool {
        let expectation = XCTNSPredicateExpectation(predicate: NSPredicate(format: "hittable == true"), object: element)
        return XCTWaiter.wait(for: [expectation], timeout: timeout) == .completed
    }

    // 主畫面 B（2026-12-15）：沒有分頁列。主畫面就是明細，左上選單、右上分析、底部記一筆。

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

    /// 打開左上選單，點一項（明細、分析、預算、成就、固定支出、常用分類、存錢、設定）。
    /// CI 的模擬器偶爾吃掉第一下，選單沒出來就再點，最多三次。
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

    /// 以前點分頁列的一頁，現在：明細就是回主畫面，其他從左上選單進去。
    private func showTab(_ label: String) {
        if label == "紀錄" { backToHome() } else { openMenu(label) }
    }

    /// 主畫面底部的「記一筆」。
    private var entryButton: XCUIElement { app.buttons["entryButton"] }

    /// 記一筆是彈出視窗：點主畫面底部的「記一筆」，等「記下」出現。
    private func openEntry() {
        backToHome()
        let add = entryButton
        XCTAssertTrue(add.waitForExistence(timeout: 30))
        add.tap()
        if !app.buttons["entrySave"].waitForExistence(timeout: 10), add.exists, add.isHittable { add.tap() }
        XCTAssertTrue(app.buttons["entrySave"].waitForExistence(timeout: 30))
        // 等視窗升完。這個檔會比位置，還在升的時候量到的不準。
        Thread.sleep(forTimeInterval: 1)
    }

    private func cancelEntry() {
        app.buttons["entryCancel"].tap()
        XCTAssertTrue(disappears(app.buttons["entrySave"]), "按取消要關掉記一筆")
    }

    private func press(_ keys: String...) {
        for key in keys { app.buttons["key_\(key)"].tap() }
    }

    private var largeText: [String] {
        ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityL"]
    }

    // MARK: - 這個檔自己的

    private var note: XCUIElement { app.textFields["entryNote"] }

    private func chip(_ text: String) -> XCUIElement {
        app.buttons["noteSuggestion_\(text)"]
    }

    /// 打備註時導覽列右邊那顆收鍵盤的「完成」。備註欄有游標它才在，用它判斷是不是正在打備註
    /// （模擬器接著實體鍵盤時螢幕鍵盤不一定出來，不拿螢幕鍵盤當依據）。
    private var doneButton: XCUIElement { app.navigationBars.buttons["完成"].firstMatch }

    /// 螢幕鍵盤的上緣。沒出來就是 nil，跟鍵盤比位置的檢查就跳過。
    private var keyboardTop: CGFloat? {
        let keyboard = app.keyboards.firstMatch
        return keyboard.exists ? keyboard.frame.minY : nil
    }

    /// 點備註欄，等游標進去、鍵盤升完。
    private func focusNote() {
        XCTAssertTrue(note.waitForExistence(timeout: 10))
        note.tap()
        XCTAssertTrue(doneButton.waitForExistence(timeout: 10), "點備註要開始打字")
        Thread.sleep(forTimeInterval: 1)
    }

    /// 按導覽列的「完成」收鍵盤，等數字鍵盤的「記下」按得到。
    private func finishNote() {
        doneButton.tap()
        XCTAssertTrue(disappears(doneButton), "按完成要收鍵盤")
        Thread.sleep(forTimeInterval: 1)
        XCTAssertTrue(waitHittable(app.buttons["entrySave"]), "鍵盤收了，數字鍵盤在原位")
    }

    /// 鍵盤收好、「記下」按得到了才按。「記下」一直都在畫面上，只是打備註時被系統鍵盤蓋住。
    private func save() {
        XCTAssertTrue(waitHittable(app.buttons["entrySave"]))
        app.buttons["entrySave"].tap()
    }

    // MARK: - 版面

    /// 備註在最上面的白卡裡；沒有「一次性」的按鈕；點備註時上半部一個點都不動，數字鍵盤還在原位（被系統鍵盤蓋住）。
    func testNoteSitsOnTopAndNothingMoves() {
        launch()
        openEntry()
        XCTAssertFalse(app.buttons["entryOneOff"].exists, "一次性的按鈕拿掉了")
        XCTAssertTrue(app.buttons["entryContinuous"].exists)
        let grid = app.buttons["category_飲食"]
        XCTAssertLessThan(note.frame.maxY, grid.frame.minY, "備註在分類格上面")
        XCTAssertLessThan(any("entryAmount").frame.maxY, note.frame.minY, "金額在備註上面，同一張卡")
        XCTAssertFalse(any("noteSuggestions").exists, "沒寫過備註，不出建議")
        shot("120-記一筆-新版面")

        let amountBefore = any("entryAmount").frame
        let noteBefore = note.frame
        let gridBefore = grid.frame
        let saveBefore = app.buttons["entrySave"].frame
        focusNote()
        XCTAssertEqual(any("entryAmount").frame, amountBefore, "打備註時金額不動")
        XCTAssertEqual(note.frame.minY, noteBefore.minY, "打備註時備註欄不動")
        XCTAssertEqual(grid.frame, gridBefore, "沒有建議時，分類格也不動")
        XCTAssertEqual(app.buttons["entrySave"].frame, saveBefore, "數字鍵盤留在原位，不讓位")
        if let keyboardTop {
            XCTAssertLessThan(note.frame.maxY, keyboardTop, "備註欄在鍵盤上面")
            XCTAssertGreaterThan(saveBefore.maxY, keyboardTop, "系統鍵盤蓋住數字鍵盤")
        }
        shot("121-記一筆-打備註-鍵盤蓋住下半部")

        // 打了字，右邊出現清除鈕；按了整句清掉，鍵盤還在。
        XCTAssertFalse(app.buttons["entryNoteClear"].exists)
        note.typeText("早餐店")
        XCTAssertEqual(note.value as? String, "早餐店")
        XCTAssertTrue(app.buttons["entryNoteClear"].waitForExistence(timeout: 5))
        shot("122-記一筆-備註有字-清除鈕")
        app.buttons["entryNoteClear"].tap()
        XCTAssertTrue(disappears(app.buttons["entryNoteClear"]), "清掉之後清除鈕不見")
        XCTAssertNotEqual(note.value as? String, "早餐店")
        XCTAssertTrue(doneButton.exists, "清掉不收鍵盤，可以接著打")

        finishNote()
        XCTAssertEqual(any("entryAmount").frame, amountBefore)
        cancelEntry()
    }

    // MARK: - 備註字典

    /// 點備註出現以前寫過的；打字會篩；點一顆填進備註，還沒選分類就順便選上次的分類，然後收鍵盤。
    func testSuggestionFillsNoteAndCategory() {
        launch(demo: "fresh")
        openEntry()
        focusNote()
        XCTAssertTrue(any("noteSuggestions").waitForExistence(timeout: 10), "寫過備註，點備註欄就出建議")
        XCTAssertTrue(chip("外套").waitForExistence(timeout: 5), "最近寫的排最前面")
        XCTAssertTrue(chip("便當").exists)
        XCTAssertLessThan(chip("外套").frame.minX, chip("便當").frame.minX)
        XCTAssertLessThan(note.frame.maxY, chip("外套").frame.minY, "建議在白卡下面")
        if let keyboardTop {
            XCTAssertLessThan(chip("外套").frame.maxY, keyboardTop, "建議不會被鍵盤蓋住")
        }
        settledShot("123-備註建議-還沒打字")

        note.typeText("機")
        XCTAssertTrue(chip("機車維修").waitForExistence(timeout: 5))
        XCTAssertTrue(disappears(chip("外套")), "對不上的不列")
        settledShot("124-備註建議-打了字")

        chip("機車維修").tap()
        XCTAssertEqual(note.value as? String, "機車維修")
        XCTAssertTrue(disappears(doneButton), "點了建議就收鍵盤")
        XCTAssertTrue(disappears(any("noteSuggestions")), "沒在打備註，建議收起來")
        XCTAssertTrue(app.buttons["category_交通"].isSelected, "還沒選分類，順便選上次記的那一類")
        XCTAssertEqual(any("entryAmount").label, "0", "金額不動")
        settledShot("125-備註建議-點了之後")

        press("9", "0")
        save()
        XCTAssertTrue(disappears(app.buttons["entrySave"]), "記下之後收起來")
        XCTAssertTrue(row("機車維修", "交通", "NT$90").waitForExistence(timeout: 10))
    }

    /// 已經選了分類：那一類寫過的排前面；點別類的建議只填備註，分類不動。
    func testSuggestionKeepsThePickedCategory() {
        launch(demo: "fresh")
        openEntry()
        app.buttons["category_飲食"].tap()
        focusNote()
        XCTAssertTrue(chip("便當").waitForExistence(timeout: 10))
        XCTAssertTrue(chip("外套").exists)
        XCTAssertLessThan(chip("便當").frame.minX, chip("外套").frame.minX, "選了飲食，飲食寫過的排前面")
        settledShot("126-備註建議-選了分類")

        chip("外套").tap()
        XCTAssertEqual(note.value as? String, "外套")
        XCTAssertTrue(app.buttons["category_飲食"].isSelected, "已經選了分類就不動")
        XCTAssertFalse(app.buttons["category_購物"].isSelected)
        cancelEntry()
    }

    /// 收入只出收入寫過的。fresh 沒有收入的備註，所以切到收入就沒有建議。
    func testIncomeHasItsOwnSuggestions() {
        launch(demo: "fresh")
        openEntry()
        app.buttons["收錢"].tap()
        XCTAssertTrue(app.buttons["category_薪水"].waitForExistence(timeout: 10))
        focusNote()
        XCTAssertFalse(chip("外套").exists, "支出寫過的不出現在收入")
        XCTAssertFalse(any("noteSuggestions").exists)
        finishNote()
        cancelEntry()
    }

    // MARK: - 連續記帳

    /// 連續記帳是日期右邊的膠囊開關。開著連記兩筆：剛記的那句備註，下一筆馬上選得到。
    func testContinuousCapsuleAndFreshNote() {
        launch()
        openEntry()
        let keep = app.buttons["entryContinuous"]
        XCTAssertTrue(keep.waitForExistence(timeout: 10))
        XCTAssertFalse(keep.isSelected, "預設沒開")
        XCTAssertGreaterThan(keep.frame.midX, app.windows.firstMatch.frame.midX, "在右半邊，日期的右邊")
        XCTAssertLessThan(keep.frame.maxY, app.buttons["key_1"].frame.minY, "在數字鍵盤上面")
        XCTAssertGreaterThanOrEqual(keep.frame.height, 44, "觸控區至少 44")
        keep.tap()
        XCTAssertTrue(keep.isSelected)
        settledShot("127-連續記帳-膠囊開了")

        focusNote()
        note.typeText("珍奶")
        finishNote()
        press("6", "5")
        app.buttons["category_飲食"].tap()
        save()
        XCTAssertTrue(wait("entrySavedText", contains: "記好了。飲食這個月共 NT$65"))
        XCTAssertTrue(app.buttons["entrySave"].exists, "開著連續記帳，記下之後不收")
        XCTAssertNotEqual(note.value as? String, "珍奶", "備註清掉了")
        settledShot("128-連續記帳-記下後-提示只蓋金額列")

        // 下一筆：點備註，剛記的那句就在建議裡；點了順便選回飲食。
        focusNote()
        XCTAssertTrue(chip("珍奶").waitForExistence(timeout: 10), "剛記的備註馬上選得到")
        settledShot("129-連續記帳-剛記的備註選得到")
        chip("珍奶").tap()
        XCTAssertEqual(note.value as? String, "珍奶")
        XCTAssertTrue(app.buttons["category_飲食"].isSelected)
        XCTAssertTrue(disappears(any("entrySavedText")), "開始填下一筆，提示讓開")
        press("7", "0")
        save()
        XCTAssertTrue(wait("entrySavedText", contains: "記好了。飲食這個月共 NT$135"))

        cancelEntry()
        XCTAssertTrue(wait("monthTotal", contains: "NT$135"))
        // 關掉開關，下一條測試（同一台模擬器）才不會受影響；資料放記憶體時開 app 也會清。
        openEntry()
        XCTAssertTrue(app.buttons["entryContinuous"].isSelected, "下次開還開著")
        app.buttons["entryContinuous"].tap()
        XCTAssertFalse(app.buttons["entryContinuous"].isSelected)
        cancelEntry()
    }

    /// 改一筆：備註一樣在最上面，沒有連續記帳，收據照片在日期下面。
    /// 原本是一次性的改完還是一次性：畫面上沒有地方改，欄位照原樣存回去（明細那一列的小字看截圖 131）。
    func testEditLayout() {
        launch(demo: "fresh")
        showTab("紀錄")
        XCTAssertTrue(row("機車維修", "NT$4,650").waitForExistence(timeout: 30))
        row("機車維修", "NT$4,650").tap()
        XCTAssertTrue(app.buttons["entryDelete"].waitForExistence(timeout: 30))
        XCTAssertFalse(app.buttons["entryContinuous"].exists, "改一筆沒有連續記帳")
        XCTAssertFalse(app.buttons["entryOneOff"].exists)
        XCTAssertEqual(note.value as? String, "機車維修", "備註在最上面，打開就是原本那句")
        XCTAssertTrue(app.buttons["category_交通"].isSelected, "打開就選著原本的分類")
        XCTAssertTrue(any("receiptAdd").waitForExistence(timeout: 10), "收據照片還在日期下面")
        settledShot("130-改一筆-新版面")
        press("back", "back", "back", "back", "5", "0", "0", "0")
        save()
        XCTAssertTrue(row("機車維修", "NT$5,000").waitForExistence(timeout: 30))
        settledShot("131-改一筆-存回去還是一次性")
    }

    // MARK: - 查某一天

    /// 查某一天 → 點前一天 → 記在這天 → 記一筆 → 回來清單就有那一筆。
    func testAddFromDayLookup() {
        launch()
        let title = app.buttons["monthTitle"]
        XCTAssertTrue(title.waitForExistence(timeout: 30))
        title.tap()
        XCTAssertTrue(app.buttons["dayLookupDone"].waitForExistence(timeout: 30), "要跳出查某一天")
        let add = app.buttons["dayLookupAdd"]
        XCTAssertTrue(add.waitForExistence(timeout: 10), "清單最上面有「記在這天」")
        XCTAssertTrue(any("dayLookupEmpty").exists, "這天沒有紀錄那句照舊")
        shot("133-查某一天-記在這天")

        // 點月曆上的 24 號（標籤依語系不同，找含「24」的那顆）。找不到就記在今天，流程一樣驗得到。
        var pickedYesterday = false
        // 明細總額卡和預算鈕的字裡也可能有「24」（預算 NT$24,000），它們在視窗後面點不到，所以排除掉。
        let day24 = app.buttons.matching(
            NSPredicate(
                format: "label CONTAINS %@ AND NOT (label CONTAINS %@) AND NOT (label CONTAINS %@)",
                "24", "這個月花了", "預算"
            )
        ).firstMatch
        if day24.waitForExistence(timeout: 5), day24.isHittable {
            day24.tap()
            pickedYesterday = wait("dayLookupHeader", contains: "昨天", timeout: 5)
        }

        for _ in 0..<3 where !(add.exists && add.isHittable) { app.swipeUp(velocity: .slow) }
        add.tap()
        XCTAssertTrue(app.buttons["entrySave"].waitForExistence(timeout: 30), "要彈出記一筆")
        XCTAssertTrue(app.buttons["scanInvoice"].exists, "是記新的，不是改一筆")
        settledShot("134-查某一天-記一筆")
        press("6", "0")
        app.buttons["category_飲食"].tap()
        save()
        XCTAssertTrue(disappears(app.buttons["entrySave"]), "記下之後收起來，回到查某一天")

        XCTAssertTrue(app.buttons["dayLookupDone"].waitForExistence(timeout: 10))
        XCTAssertTrue(wait("dayLookupHeader", contains: "1 筆，花了 60"), "選的那天多了一筆")
        if pickedYesterday {
            XCTAssertTrue(wait("dayLookupHeader", contains: "昨天"), "記完回來還停在選的那天，而且記在那天")
        }
        XCTAssertTrue(disappears(any("dayLookupEmpty")))
        settledShot("135-查某一天-記完回來")

        app.buttons["dayLookupDone"].tap()
        XCTAssertTrue(disappears(app.buttons["dayLookupDone"]))
        XCTAssertTrue(row("飲食", "NT$60").waitForExistence(timeout: 10), "明細也有")
    }

    // MARK: - 主畫面的記一筆

    /// 主畫面點記一筆再取消：停在主畫面，沒有被切走；再點一次照樣彈得出來。
    /// 去過設定頁再回來也一樣（以前分頁列的記一筆會讓分頁先切過去，2026-12-15 換成主畫面 B 後沒有分頁了）。
    func testEntryTabNeverTakesSelection() {
        launch()
        showTab("設定")
        XCTAssertTrue(app.navigationBars["設定"].waitForExistence(timeout: 30), "從選單進得了設定")
        openEntry()
        cancelEntry()
        XCTAssertTrue(menuButton.waitForExistence(timeout: 10), "取消之後停在主畫面")
        XCTAssertTrue(menuButton.isHittable)
        // 再點一次照樣彈得出來。
        entryButton.tap()
        XCTAssertTrue(app.buttons["entrySave"].waitForExistence(timeout: 30))
        cancelEntry()
    }

    // MARK: - 深色、大字

    func testEntryInDark() {
        launch(demo: "fresh", extra: ["-forceDark"])
        openEntry()
        app.buttons["entryContinuous"].tap()
        settledShot("136-深色-記一筆")
        focusNote()
        XCTAssertTrue(chip("外套").waitForExistence(timeout: 10))
        settledShot("137-深色-備註建議")
        finishNote()
        app.buttons["entryContinuous"].tap()
        cancelEntry()
    }

    /// 大字：白卡（金額、備註）固定在上面，分類、日期、連續記帳一起捲；打備註時白卡和建議都在鍵盤上面。
    func testEntryInLargeText() {
        launch(demo: "fresh", extra: largeText)
        openEntry()
        XCTAssertTrue(note.waitForExistence(timeout: 10))
        XCTAssertTrue(note.isHittable, "大字時備註欄也在最上面，不用捲")
        shot("138-大字-記一筆")
        focusNote()
        XCTAssertTrue(chip("外套").waitForExistence(timeout: 10))
        if let keyboardTop {
            XCTAssertLessThan(note.frame.maxY, keyboardTop, "備註欄在鍵盤上面")
        }
        settledShot("139-大字-備註建議")
        finishNote()
        // 日期和連續記帳在分類下面，捲得到。
        let keep = app.buttons["entryContinuous"]
        for _ in 0..<6 where !(keep.exists && keep.isHittable) { app.swipeUp(velocity: .slow) }
        XCTAssertTrue(keep.exists, "大字時連續記帳捲得到")
        shot("140-大字-記一筆-捲到日期")
        cancelEntry()
    }
}
