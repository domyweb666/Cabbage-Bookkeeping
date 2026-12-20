import XCTest
@testable import UpdateNotice

/// 數連出去幾次、下一次要回什麼。
private final class FakeStore: @unchecked Sendable {
    private let lock = NSLock()
    private var count = 0
    private var body: Data?

    var calls: Int {
        lock.lock()
        defer { lock.unlock() }
        return count
    }

    /// nil 就是連不上
    func respond(_ json: String?) {
        lock.lock()
        defer { lock.unlock() }
        body = json.map { Data($0.utf8) }
    }

    func fetch() throws -> Data {
        lock.lock()
        defer { lock.unlock() }
        count += 1
        guard let body else { throw URLError(.notConnectedToInternet) }
        return body
    }
}

/// 可以往後撥的時鐘。
private final class FakeClock: @unchecked Sendable {
    var date = Date(timeIntervalSince1970: 1_797_703_200)
}

@MainActor
final class UpdateNoticeCenterTests: XCTestCase {
    private var suite = ""
    private var defaults = UserDefaults.standard
    private var remote = FakeStore()
    private var clock = FakeClock()

    private let notes = ["1.3.0": ["第一條", "第二條"]]

    override func setUp() async throws {
        suite = "UpdateNoticeTests.\(UUID().uuidString)"
        defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        remote = FakeStore()
        clock = FakeClock()
    }

    override func tearDown() async throws {
        defaults.removePersistentDomain(forName: suite)
    }

    /// 開一次 app：同一份存檔，新的一個 center。
    private func launch(version: String, online: Bool = true) -> UpdateNoticeCenter {
        let remote = self.remote
        let clock = self.clock
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = .gmt
        return UpdateNoticeCenter(
            config: UpdateNoticeConfig(
                bundleID: "org.example.app", country: "tw", appName: "測試", keyPrefix: "test.updateNotice", whatsNew: notes
            ),
            currentVersion: version,
            defaults: defaults,
            checksOnline: online,
            fetch: { _ in try remote.fetch() },
            now: { clock.date },
            calendar: calendar
        )
    }

    private func listing(_ version: String) -> String {
        #"{"resultCount":1,"results":[{"version":"\#(version)","trackViewUrl":"https://apps.apple.com/tw/app/id1"}]}"#
    }

    private var store: UpdateNoticeStore { UpdateNoticeStore(defaults: defaults, prefix: "test.updateNotice") }

    // MARK: - 有新版本

    func testNewerVersionPromptsOnce() async {
        remote.respond(listing("1.3.0"))
        let first = launch(version: "1.2.0")
        first.start(hasExistingData: false)
        await first.checkIfDue()
        XCTAssertEqual(first.take(), .update(version: "1.3.0", url: URL(string: "https://apps.apple.com/tw/app/id1")!))
        XCTAssertNil(first.take())

        // 隔天再開：會再查，但同一版不再跳
        clock.date.addTimeInterval(86_400)
        let second = launch(version: "1.2.0")
        second.start(hasExistingData: true)
        await second.checkIfDue()
        XCTAssertEqual(remote.calls, 2)
        XCTAssertNil(second.take(), "同一版只提示一次")

        // 再隔一天出了 1.4.0：再提示一次
        clock.date.addTimeInterval(86_400)
        remote.respond(listing("1.4.0"))
        let third = launch(version: "1.2.0")
        third.start(hasExistingData: true)
        await third.checkIfDue()
        XCTAssertEqual(third.take(), .update(version: "1.4.0", url: URL(string: "https://apps.apple.com/tw/app/id1")!))
    }

    func testChecksAtMostOncePerDay() async {
        remote.respond(listing("1.2.0"))
        let first = launch(version: "1.2.0")
        first.start(hasExistingData: false)
        await first.checkIfDue()
        await first.checkIfDue()
        let second = launch(version: "1.2.0")
        second.start(hasExistingData: true)
        await second.checkIfDue()
        XCTAssertEqual(remote.calls, 1, "同一天只連出去一次")
        XCTAssertNil(second.take(), "版本一樣不提示")

        clock.date.addTimeInterval(86_400)
        await second.checkIfDue()
        XCTAssertEqual(remote.calls, 2, "隔天再查")
    }

    func testFailureIsSilentAndNotRetriedToday() async {
        remote.respond(nil)
        let center = launch(version: "1.2.0")
        center.start(hasExistingData: false)
        await center.checkIfDue()
        XCTAssertNil(center.take(), "連不上什麼都不顯示")
        remote.respond(listing("1.3.0"))
        await center.checkIfDue()
        XCTAssertEqual(remote.calls, 1, "失敗也算今天查過")
        XCTAssertNil(center.take())
    }

    func testNotOnStoreShowsNothing() async {
        remote.respond(#"{"resultCount":0,"results":[]}"#)
        let center = launch(version: "1.2.0")
        center.start(hasExistingData: false)
        await center.checkIfDue()
        XCTAssertNil(center.take())
    }

    func testSwitchOffNeverGoesOnline() async {
        store.isEnabled = false
        remote.respond(listing("1.3.0"))
        let center = launch(version: "1.2.0")
        center.start(hasExistingData: false)
        await center.checkIfDue()
        XCTAssertEqual(remote.calls, 0, "開關關掉不連網")
        XCTAssertNil(center.take())
    }

    func testSwitchedOffWhileWaitingDropsThePrompt() async {
        remote.respond(listing("1.3.0"))
        let center = launch(version: "1.2.0")
        center.start(hasExistingData: false)
        await center.checkIfDue()
        XCTAssertTrue(center.hasPending)
        store.isEnabled = false
        XCTAssertNil(center.take(), "排著的時候關掉開關就不跳")
    }

    func testOfflineCenterNeverGoesOnline() async {
        remote.respond(listing("1.3.0"))
        let center = launch(version: "1.2.0", online: false)
        center.start(hasExistingData: false)
        await center.checkIfDue()
        XCTAssertEqual(remote.calls, 0)
    }

    /// 查到了，但提示還沒出來 app 就被關掉：下次打開不用連網也會提示。
    func testFoundButNotShownIsOfferedNextLaunch() async {
        remote.respond(listing("1.3.0"))
        let first = launch(version: "1.2.0")
        first.start(hasExistingData: false)
        await first.checkIfDue()
        XCTAssertTrue(first.hasPending)

        let second = launch(version: "1.2.0")
        second.start(hasExistingData: true)
        XCTAssertEqual(remote.calls, 1)
        XCTAssertEqual(second.take(), .update(version: "1.3.0", url: URL(string: "https://apps.apple.com/tw/app/id1")!))

        // 更新到 1.3.0 之後不再提示
        let third = launch(version: "1.3.0")
        third.start(hasExistingData: true)
        if case .update = third.take() {
            XCTFail("已經是最新版不提示")
        }
    }

    // MARK: - 新功能頁

    func testFreshInstallShowsNothingAndRemembersVersion() {
        let center = launch(version: "1.3.0")
        center.start(hasExistingData: false)
        XCTAssertNil(center.take(), "全新安裝不顯示新功能")
        XCTAssertEqual(store.lastOpenedVersion, "1.3.0")
    }

    func testWhatsNewShowsOnceAfterUpdate() {
        let old = launch(version: "1.2.0")
        old.start(hasExistingData: false)
        XCTAssertNil(old.take())

        let updated = launch(version: "1.3.0")
        updated.start(hasExistingData: true)
        XCTAssertEqual(updated.take(), .whatsNew(version: "1.3.0", lines: ["第一條", "第二條"]))
        XCTAssertNil(updated.take())

        let again = launch(version: "1.3.0")
        again.start(hasExistingData: true)
        XCTAssertNil(again.take(), "第二次打開不再出現")
    }

    /// 排好了但還沒顯示 app 就被關掉：下次打開再給一次。
    func testWhatsNewNotShownYetIsOfferedAgain() {
        store.lastOpenedVersion = "1.2.0"
        let first = launch(version: "1.3.0")
        first.start(hasExistingData: true)
        XCTAssertTrue(first.hasPending)

        let second = launch(version: "1.3.0")
        second.start(hasExistingData: true)
        XCTAssertEqual(second.take(), .whatsNew(version: "1.3.0", lines: ["第一條", "第二條"]))
    }

    func testVersionWithoutNotesShowsNothing() {
        store.lastOpenedVersion = "1.3.0"
        let center = launch(version: "1.4.0")
        center.start(hasExistingData: true)
        XCTAssertNil(center.take(), "這一版沒寫內容不顯示")
        XCTAssertEqual(store.lastOpenedVersion, "1.4.0")
    }

    func testUpgradeFromVersionBeforeThisModule() {
        let center = launch(version: "1.3.0")
        center.start(hasExistingData: true)
        XCTAssertEqual(center.take(), .whatsNew(version: "1.3.0", lines: ["第一條", "第二條"]), "沒有紀錄但有資料，當成舊版更新上來")
    }

    func testWhatsNewComesBeforeUpdatePrompt() async {
        store.lastOpenedVersion = "1.2.0"
        remote.respond(listing("1.4.0"))
        let center = launch(version: "1.3.0")
        center.start(hasExistingData: true)
        await center.checkIfDue()
        XCTAssertEqual(center.take(), .whatsNew(version: "1.3.0", lines: ["第一條", "第二條"]))
        XCTAssertEqual(center.take(), .update(version: "1.4.0", url: URL(string: "https://apps.apple.com/tw/app/id1")!))
    }

    // MARK: - 測試開關、清除

    func testSimulationsShowImmediatelyAndLeaveNoRecord() async {
        let center = launch(version: "1.3.0")
        center.start(hasExistingData: false)
        let before = center.serial

        center.simulateUpdate()
        XCTAssertGreaterThan(center.serial, before)
        guard case .update(let version, _) = center.take() else {
            return XCTFail("要排一張有新版本")
        }
        XCTAssertEqual(version, "1.3.1")
        XCTAssertNil(store.promptedVersion, "模擬的不記下來")

        center.simulateWhatsNew()
        XCTAssertEqual(center.take(), .whatsNew(version: "1.3.0", lines: ["第一條", "第二條"]))

        // 這一版沒寫文字時用示範文字
        let bare = launch(version: "9.0")
        bare.simulateWhatsNew()
        XCTAssertEqual(bare.take(), .whatsNew(version: "9.0", lines: UpdateNoticeText.sampleLines))
        XCTAssertEqual(remote.calls, 0)
    }

    func testClearRecordsAllowsCheckingAgain() async {
        remote.respond(listing("1.3.0"))
        let center = launch(version: "1.2.0")
        center.start(hasExistingData: false)
        await center.checkIfDue()
        _ = center.take()
        center.clearRecords()
        await center.checkIfDue()
        XCTAssertEqual(remote.calls, 2)
        XCTAssertNotNil(center.take(), "紀錄清掉後同一版會再提示")
    }

    func testResetGoesBackToDefaults() async {
        store.isEnabled = false
        store.promptedVersion = "1.3.0"
        let center = launch(version: "1.2.0")
        center.reset()
        XCTAssertTrue(store.isEnabled, "開關回到開著")
        XCTAssertNil(store.promptedVersion)
        XCTAssertEqual(store.lastOpenedVersion, "1.2.0", "清完資料後不會突然跳新功能")
    }

    func testNoticeClosedBumpsSerialOnlyWhenMoreAreWaiting() async {
        store.lastOpenedVersion = "1.2.0"
        remote.respond(listing("1.4.0"))
        let center = launch(version: "1.3.0")
        center.start(hasExistingData: true)
        await center.checkIfDue()
        _ = center.take()
        let waiting = center.serial
        center.noticeClosed()
        XCTAssertGreaterThan(center.serial, waiting, "後面還有一張")
        _ = center.take()
        let empty = center.serial
        center.noticeClosed()
        XCTAssertEqual(center.serial, empty)
    }
}
