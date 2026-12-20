import XCTest
@testable import UpdateNotice

final class AppVersionTests: XCTestCase {
    func testComparesEachPartAsNumber() {
        XCTAssertEqual(AppVersion.compare("1.10", "1.9"), .orderedDescending, "1.10 要大於 1.9")
        XCTAssertEqual(AppVersion.compare("1.9", "1.10"), .orderedAscending)
        XCTAssertEqual(AppVersion.compare("1.2", "1.2.0"), .orderedSame, "缺的段當 0")
        XCTAssertEqual(AppVersion.compare("1.2.1", "1.2"), .orderedDescending)
        XCTAssertEqual(AppVersion.compare("2.0", "1.99"), .orderedDescending)
        XCTAssertEqual(AppVersion.compare("0.2.0", "0.2.0"), .orderedSame)
        XCTAssertEqual(AppVersion.compare("10", "9.9.9"), .orderedDescending)
    }

    func testIsNewer() {
        XCTAssertTrue(AppVersion.isNewer("1.10", than: "1.9"))
        XCTAssertTrue(AppVersion.isNewer("1.2.1", than: "1.2"))
        XCTAssertTrue(AppVersion.isNewer("2.0", than: "1.99"))
        XCTAssertFalse(AppVersion.isNewer("1.2", than: "1.2.0"))
        XCTAssertFalse(AppVersion.isNewer("1.9", than: "1.10"))
    }

    func testNonNumericPartCannotBeCompared() {
        XCTAssertNil(AppVersion.compare("1.2b", "1.2"))
        XCTAssertNil(AppVersion.compare("1.2", "1.x"))
        XCTAssertNil(AppVersion.compare("", "1.0"))
        XCTAssertNil(AppVersion.compare("1..2", "1.2"))
        XCTAssertNil(AppVersion.compare("1.2-beta", "1.2"))
        XCTAssertFalse(AppVersion.isNewer("2.0-beta", than: "1.0"), "比不了就不提示")
    }

    func testSurroundingSpacesAreIgnored() {
        XCTAssertEqual(AppVersion.compare(" 1.3.0\n", "1.3"), .orderedSame)
    }

    func testBumped() {
        XCTAssertEqual(AppVersion.bumped("0.2.0"), "0.2.1")
        XCTAssertEqual(AppVersion.bumped("1.9"), "1.10")
        XCTAssertNil(AppVersion.bumped("abc"))
    }
}

final class UpdateNoticeLogicTests: XCTestCase {
    private let notes = ["1.3.0": ["第一條", "  ", "第二條"], "1.4.0": []]

    func testDayStampUsesTheGivenCalendar() {
        var taipei = Calendar(identifier: .gregorian)
        taipei.timeZone = TimeZone(identifier: "Asia/Taipei") ?? .gmt
        var utc = Calendar(identifier: .gregorian)
        utc.timeZone = .gmt
        // 2026-12-19 18:00 UTC 是台北的 12 月 20 日凌晨 2 點
        let date = Date(timeIntervalSince1970: 1_797_703_200)
        XCTAssertEqual(UpdateNoticeLogic.dayStamp(date, calendar: utc), "2026-12-19")
        XCTAssertEqual(UpdateNoticeLogic.dayStamp(date, calendar: taipei), "2026-12-20")
    }

    func testChecksOncePerDay() {
        XCTAssertTrue(UpdateNoticeLogic.shouldCheck(enabled: true, lastCheckDay: nil, today: "2026-12-20"))
        XCTAssertTrue(UpdateNoticeLogic.shouldCheck(enabled: true, lastCheckDay: "2026-12-19", today: "2026-12-20"))
        XCTAssertFalse(UpdateNoticeLogic.shouldCheck(enabled: true, lastCheckDay: "2026-12-20", today: "2026-12-20"))
        XCTAssertFalse(UpdateNoticeLogic.shouldCheck(enabled: false, lastCheckDay: nil, today: "2026-12-20"), "開關關掉不查")
    }

    func testPromptsOncePerVersion() {
        XCTAssertTrue(UpdateNoticeLogic.shouldPrompt(enabled: true, latest: "1.3.0", current: "1.2.0", prompted: nil))
        XCTAssertFalse(
            UpdateNoticeLogic.shouldPrompt(enabled: true, latest: "1.3.0", current: "1.2.0", prompted: "1.3.0"),
            "同一版只提示一次"
        )
        XCTAssertFalse(
            UpdateNoticeLogic.shouldPrompt(enabled: true, latest: "1.3", current: "1.2.0", prompted: "1.3.0"),
            "1.3 和 1.3.0 是同一版"
        )
        XCTAssertTrue(
            UpdateNoticeLogic.shouldPrompt(enabled: true, latest: "1.4.0", current: "1.2.0", prompted: "1.3.0"),
            "出了更新的版本再提示一次"
        )
        XCTAssertFalse(UpdateNoticeLogic.shouldPrompt(enabled: true, latest: "1.2.0", current: "1.2.0", prompted: nil))
        XCTAssertFalse(UpdateNoticeLogic.shouldPrompt(enabled: true, latest: "1.1.0", current: "1.2.0", prompted: nil))
        XCTAssertFalse(UpdateNoticeLogic.shouldPrompt(enabled: true, latest: nil, current: "1.2.0", prompted: nil))
        XCTAssertFalse(UpdateNoticeLogic.shouldPrompt(enabled: true, latest: "abc", current: "1.2.0", prompted: nil))
        XCTAssertFalse(
            UpdateNoticeLogic.shouldPrompt(enabled: false, latest: "1.3.0", current: "1.2.0", prompted: nil),
            "開關關掉不提示"
        )
    }

    func testNotesDropBlankLinesAndMatchByNumber() {
        XCTAssertEqual(UpdateNoticeLogic.notes(for: "1.3.0", in: notes), ["第一條", "第二條"])
        XCTAssertEqual(UpdateNoticeLogic.notes(for: "1.3", in: notes), ["第一條", "第二條"], "1.3 找得到寫成 1.3.0 的")
        XCTAssertNil(UpdateNoticeLogic.notes(for: "1.4.0", in: notes), "空的當沒寫")
        XCTAssertNil(UpdateNoticeLogic.notes(for: "1.5.0", in: notes))
    }

    func testWhatsNewAfterUpdate() {
        XCTAssertEqual(
            UpdateNoticeLogic.whatsNew(lastOpened: "1.2.0", current: "1.3.0", notes: notes, hasExistingData: true),
            ["第一條", "第二條"]
        )
        XCTAssertNil(
            UpdateNoticeLogic.whatsNew(lastOpened: "1.3.0", current: "1.3.0", notes: notes, hasExistingData: true),
            "同一版第二次打開不顯示"
        )
        XCTAssertNil(
            UpdateNoticeLogic.whatsNew(lastOpened: "1.3.0", current: "1.4.0", notes: notes, hasExistingData: true),
            "這一版沒寫內容不顯示"
        )
        XCTAssertNil(
            UpdateNoticeLogic.whatsNew(lastOpened: "1.4.0", current: "1.3.0", notes: notes, hasExistingData: true),
            "版本比上次舊不顯示"
        )
    }

    func testWhatsNewWithoutRecord() {
        XCTAssertNil(
            UpdateNoticeLogic.whatsNew(lastOpened: nil, current: "1.3.0", notes: notes, hasExistingData: false),
            "全新安裝不顯示"
        )
        XCTAssertEqual(
            UpdateNoticeLogic.whatsNew(lastOpened: nil, current: "1.3.0", notes: notes, hasExistingData: true),
            ["第一條", "第二條"],
            "沒有紀錄但已經有資料，是從舊版更新上來的"
        )
    }
}

final class UpdateNoticeLookupTests: XCTestCase {
    func testLookupURL() {
        XCTAssertEqual(
            UpdateNoticeLookup.url(bundleID: "org.domyweb.baicai", country: "tw")?.absoluteString,
            "https://itunes.apple.com/lookup?bundleId=org.domyweb.baicai&country=tw"
        )
    }

    func testParsesVersionAndStoreURL() {
        let json = """
        {"resultCount":1,"results":[{"version":"1.3.0","trackId":123,
        "trackViewUrl":"https://apps.apple.com/tw/app/baicai/id123?uo=4"}]}
        """
        let listing = UpdateNoticeLookup.parse(Data(json.utf8), country: "tw")
        XCTAssertEqual(listing?.version, "1.3.0")
        XCTAssertEqual(listing?.url.absoluteString, "https://apps.apple.com/tw/app/baicai/id123?uo=4")
    }

    func testFallsBackToTrackID() {
        let json = #"{"resultCount":1,"results":[{"version":"1.3.0","trackId":123}]}"#
        let listing = UpdateNoticeLookup.parse(Data(json.utf8), country: "tw")
        XCTAssertEqual(listing?.url.absoluteString, "https://apps.apple.com/tw/app/id123")
    }

    func testNotOnStoreOrBrokenResponseIsNil() {
        XCTAssertNil(UpdateNoticeLookup.parse(Data(#"{"resultCount":0,"results":[]}"#.utf8), country: "tw"), "還沒上架")
        XCTAssertNil(UpdateNoticeLookup.parse(Data("<html>".utf8), country: "tw"), "格式不對")
        XCTAssertNil(UpdateNoticeLookup.parse(Data(#"{"resultCount":1,"results":[{"trackId":1}]}"#.utf8), country: "tw"))
        XCTAssertNil(
            UpdateNoticeLookup.parse(Data(#"{"resultCount":1,"results":[{"version":"1.0"}]}"#.utf8), country: "tw"),
            "沒有網址也沒有 trackId"
        )
        XCTAssertNil(
            UpdateNoticeLookup.parse(Data(#"{"resultCount":1,"results":[{"version":"beta","trackId":1}]}"#.utf8), country: "tw"),
            "版本號看不懂"
        )
    }
}
