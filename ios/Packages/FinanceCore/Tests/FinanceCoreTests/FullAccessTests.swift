import FinanceCore
import XCTest

final class FullAccessTests: XCTestCase {
    func testAdsOnlyWhenSurelyFree() {
        XCTAssertTrue(FullAccess.showsAds(.free))
        XCTAssertFalse(FullAccess.showsAds(.owned))
        XCTAssertFalse(FullAccess.showsAds(.unknown), "還沒問到先不放廣告")
    }

    func testInviteNeedsPurchaseOnlyForNewShare() {
        XCTAssertTrue(FullAccess.needsPurchaseToInvite(.free, isShared: false))
        XCTAssertTrue(FullAccess.needsPurchaseToInvite(.unknown, isShared: false))
        XCTAssertFalse(FullAccess.needsPurchaseToInvite(.owned, isShared: false))
        // 退款之後，已經開的那本照常管。
        XCTAssertFalse(FullAccess.needsPurchaseToInvite(.free, isShared: true))
    }

    func testNoAnswerKeepsOwnedButNeverGrants() {
        XCTAssertEqual(FullAccess.next(.owned, answer: nil), .owned)
        XCTAssertEqual(FullAccess.next(.unknown, answer: nil), .free)
        XCTAssertEqual(FullAccess.next(.free, answer: nil), .free)
    }

    func testAnswerWins() {
        XCTAssertEqual(FullAccess.next(.owned, answer: false), .free, "退款要收回來")
        XCTAssertEqual(FullAccess.next(.free, answer: true), .owned)
    }
}
