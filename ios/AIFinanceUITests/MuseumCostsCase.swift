import XCTest

/// 開銷、空地、員工幾份畫面測試共用的動作：拍一張、開關設施的視窗、開關一樣設施、一塊空地、一位員工的視窗。
class MuseumCostsCase: MuseumUITestCase {
    let large = ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityL"]

    /// 等視窗升完、鏡頭停好再拍。只影響好不好看，不影響過不過。
    func shot(_ name: String) {
        Thread.sleep(forTimeInterval: 2)
        let attachment = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }

    /// 整個設施視窗：那一條旁邊的小圓鈕。那一條都做到底了就沒有小圓鈕，按那一條自己。
    func openFacility() {
        enterMuseum()
        let all = any("museum-facility-all").waitForExistence(timeout: 5)
        tap(all ? "museum-facility-all" : "museum-facility", opens: "museum-facility-close")
    }

    /// 設施視窗裡點一樣設施那一列，開它的視窗。
    func openDetail(_ facility: String) {
        reach("museum-facility-row-\(facility)")
        tap("museum-facility-row-\(facility)", opens: "museum-facility-detail-close")
    }

    func closeDetail() {
        tapAway("museum-facility-detail-close")
    }

    func closeFacility() {
        tapAway("museum-facility-close")
        XCTAssertTrue(any("museum-tickets").waitForExistence(timeout: patience))
    }

    // MARK: - 空地

    func openLot(_ hall: Int) {
        reach("museum-lot-row-\(hall)")
        tap("museum-lot-row-\(hall)", opens: "museum-lot-close")
    }

    func closeLot() {
        tapAway("museum-lot-close")
        XCTAssertTrue(any("museum-facility-close").waitForExistence(timeout: patience), "關掉空地要回到設施")
    }

    // MARK: - 員工

    func openStaff(_ kind: String) {
        reach("museum-staff-row-\(kind)")
        tap("museum-staff-row-\(kind)", opens: "museum-staff-close")
    }

    func closeStaff() {
        tapAway("museum-staff-close")
        XCTAssertTrue(any("museum-facility-close").waitForExistence(timeout: patience), "關掉員工要回到設施")
    }
}
