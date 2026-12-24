import XCTest

/// 支援對話的同意：沒問過就是沒同意、同意了會記住、每款 app 分開記，框裡要寫明交給誰。
/// 這款沒有單元測試 target，SupportChatConsent.swift 直接編進這個測試 target，不開 App
final class SupportChatConsentTests: XCTestCase {
    private let suite = "SupportChatConsentTests"

    override func setUp() {
        super.setUp()
        UserDefaults().removePersistentDomain(forName: suite)
    }

    override func tearDown() {
        UserDefaults().removePersistentDomain(forName: suite)
        super.tearDown()
    }

    func testAsksUntilGivenThenRemembers() throws {
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        let consent = SupportChatConsent(appSlug: "baicai", defaults: defaults)
        XCTAssertFalse(consent.given)
        consent.give()
        XCTAssertTrue(SupportChatConsent(appSlug: "baicai", defaults: defaults).given)
        XCTAssertFalse(SupportChatConsent(appSlug: "doujian", defaults: defaults).given)
    }

    func testSaysWhoGetsTheWords() {
        for name in ["domyweb.org", "Anthropic", "Claude", "AI"] {
            XCTAssertTrue(SupportChatConsent.message.contains(name), name)
        }
    }
}
