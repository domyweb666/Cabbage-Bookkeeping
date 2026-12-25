import XCTest

/// 掃發票要完整版。模擬器沒有相機，用啟動參數 -invoiceQR 塞一串當作掃到的內容；
/// 沒帶 -invoiceQR 就會走到「這台裝置沒有相機」那一頁。截圖編號 440–459。
final class InvoiceScanGateTests: XCTestCase {
    private var app: XCUIApplication!

    /// 自己編的左邊 QR 碼：民國 115 年 10 月 20 日，總計額 0x6E = 110，第一個品名拿鐵。
    private static let invoiceQR = "AB12345678" + "1151020" + "1234" + "00000064" + "0000006E"
        + "00000000" + "12345678" + "ABCDEFGHIJKLMNOPQRSTUVWX" + ":**********:1:1:1:拿鐵:1:110"

    private static let largeText = ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityL"]

    override func setUp() {
        continueAfterFailure = false
        app = XCUIApplication()
        app.launchArguments = [
            "-memoryStore", "-slowToast", "-today", "2026-11-25", "-noAutoEntry",
            "-AppleLanguages", "(zh-Hant)", "-AppleLocale", "zh_TW",
        ]
    }

    private func shot(_ name: String) {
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

    /// 打開 app，從主畫面底部按「記一筆」，等「記下」出現。
    private func launchAndOpenEntry(_ extra: [String]) {
        app.launchArguments += extra
        app.launch()
        openEntry()
    }

    private func openEntry() {
        let add = app.buttons["entryButton"]
        XCTAssertTrue(add.waitForExistence(timeout: 30))
        add.tap()
        if !app.buttons["entrySave"].waitForExistence(timeout: 10), add.exists, add.isHittable { add.tap() }
        XCTAssertTrue(app.buttons["entrySave"].waitForExistence(timeout: 30))
    }

    /// 買了：一按就掃，金額、日期、備註帶進來，分類自己選，不會自己存。
    func testOwnerScansAndFills() {
        launchAndOpenEntry(["-fullVersion", "-invoiceQR", Self.invoiceQR])
        app.buttons["scanInvoice"].tap()
        XCTAssertTrue(wait("entryAmount", contains: "110"), "金額填總計額")
        XCTAssertEqual(app.textFields["entryNote"].value as? String, "拿鐵")
        XCTAssertFalse(app.buttons["fullBuy"].exists, "買了不出付費頁")
        XCTAssertTrue(app.buttons["entrySave"].exists, "不會自己存，記一筆還開著")
        XCTAssertFalse(app.buttons["entrySave"].isEnabled, "分類還沒選")
        shot("440-掃發票-帶進記一筆")
    }

    func testFilledInDark() {
        launchAndOpenEntry(["-fullVersion", "-forceDark", "-invoiceQR", Self.invoiceQR])
        app.buttons["scanInvoice"].tap()
        XCTAssertTrue(wait("entryAmount", contains: "110"))
        shot("441-掃發票-帶進記一筆-深色")
    }

    func testFilledInLargeText() {
        launchAndOpenEntry(["-fullVersion", "-invoiceQR", Self.invoiceQR] + Self.largeText)
        XCTAssertTrue(app.buttons["scanInvoice"].isHittable, "放大字時掃描鈕還按得到")
        shot("442-記一筆-掃描鈕-大字")
        app.buttons["scanInvoice"].tap()
        XCTAssertTrue(wait("entryAmount", contains: "110"))
        shot("443-掃發票-帶進記一筆-大字")
    }

    /// 沒買：按了出付費頁，最上面說為什麼；按「先不用」回記一筆，什麼都沒填。
    func testNotOwnedShowsOffer() {
        launchAndOpenEntry(["-invoiceQR", Self.invoiceQR])
        app.buttons["scanInvoice"].tap()
        XCTAssertTrue(app.buttons["fullBuy"].waitForExistence(timeout: 30))
        XCTAssertEqual(any("fullReason").label, "掃發票要完整版。")
        shot("444-掃發票-沒買出付費頁")

        let close = app.buttons["fullClose"]
        close.tap()
        XCTAssertTrue(disappears(close))
        XCTAssertTrue(app.buttons["entrySave"].waitForExistence(timeout: 30), "回到記一筆")
        XCTAssertFalse(any("entryAmount").label.contains("110"), "沒買就不填")
    }

    func testOfferInDarkLargeText() {
        launchAndOpenEntry(["-forceDark", "-invoiceQR", Self.invoiceQR] + Self.largeText)
        app.buttons["scanInvoice"].tap()
        XCTAssertTrue(app.buttons["fullBuy"].waitForExistence(timeout: 30))
        XCTAssertTrue(any("fullReason").exists)
        shot("445-掃發票-沒買出付費頁-深色大字")
    }

    /// 同一張掃第二次要提醒。
    func testSameInvoiceTwiceWarns() {
        launchAndOpenEntry(["-fullVersion", "-invoiceQR", Self.invoiceQR])
        app.buttons["scanInvoice"].tap()
        XCTAssertTrue(wait("entryAmount", contains: "110"))
        app.buttons["category_飲食"].tap()
        app.buttons["entrySave"].tap()
        XCTAssertTrue(disappears(app.buttons["entrySave"]))

        openEntry()
        app.buttons["scanInvoice"].tap()
        let alert = app.alerts["這張發票記過了"]
        XCTAssertTrue(alert.waitForExistence(timeout: 10))
        XCTAssertTrue(alert.buttons["還是要記"].exists)
        shot("446-掃發票-這張記過了")
        alert.buttons["取消"].tap()
        XCTAssertTrue(disappears(alert))
        XCTAssertFalse(any("entryAmount").label.contains("110"), "按取消就不填")
    }

    /// 模擬器沒有相機：說一句，給一顆回去自己打的按鈕。
    func testNoCameraOffersManual() {
        launchAndOpenEntry(["-fullVersion"])
        app.buttons["scanInvoice"].tap()
        let manual = app.buttons["scanManual"]
        XCTAssertTrue(manual.waitForExistence(timeout: 30))
        XCTAssertEqual(manual.label, "改成自己輸入")
        XCTAssertTrue(any("scanMessage").exists)
        shot("447-掃發票-沒有相機")
        manual.tap()
        XCTAssertTrue(disappears(manual))
        XCTAssertTrue(app.buttons["entrySave"].waitForExistence(timeout: 30), "回到記一筆")
    }

    func testNoCameraInDarkLargeText() {
        launchAndOpenEntry(["-fullVersion", "-forceDark"] + Self.largeText)
        app.buttons["scanInvoice"].tap()
        XCTAssertTrue(app.buttons["scanManual"].waitForExistence(timeout: 30))
        shot("448-掃發票-沒有相機-深色大字")
    }
}
