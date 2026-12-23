import FinanceCore
import XCTest

final class FullAccessTests: XCTestCase {
    func testInviteNeedsSubscriptionOnlyForNewShare() {
        XCTAssertTrue(FullAccess.needsPurchaseToInvite(.free, isShared: false))
        XCTAssertTrue(FullAccess.needsPurchaseToInvite(.unknown, isShared: false))
        XCTAssertTrue(FullAccess.needsPurchaseToInvite(.expired, isShared: false))
        XCTAssertFalse(FullAccess.needsPurchaseToInvite(.subscribed, isShared: false))
        // 到期之後，已經開的那本照常管，移得出人。
        XCTAssertFalse(FullAccess.needsPurchaseToInvite(.expired, isShared: true))
    }

    func testLongViewNeedsSubscription() {
        for status in [FullStatus.unknown, .free, .expired] {
            XCTAssertTrue(FullAccess.needsPurchaseForLongView(status))
        }
        XCTAssertFalse(FullAccess.needsPurchaseForLongView(.subscribed))
    }

    func testOnlyExpiredPausesOwnLedgers() {
        XCTAssertTrue(FullAccess.pausesOwnLedgers(.expired))
        XCTAssertFalse(FullAccess.pausesOwnLedgers(.unknown), "問不到照常同步")
        XCTAssertFalse(FullAccess.pausesOwnLedgers(.free), "沒訂過跟到期要分開")
        XCTAssertFalse(FullAccess.pausesOwnLedgers(.subscribed))
    }

    func testRecordsFromApple() {
        XCTAssertEqual(FullAccess.answer([]), .free)
        XCTAssertEqual(FullAccess.answer([.active]), .subscribed)
        XCTAssertEqual(FullAccess.answer([.ended]), .expired)
        XCTAssertEqual(FullAccess.answer([.ended, .active]), .subscribed, "有一筆還在就算訂閱中")
        XCTAssertEqual(FullAccess.answer([.unsure, .active]), .subscribed)
        XCTAssertNil(FullAccess.answer([.unsure]), "舊資料不能當成確定到期")
        XCTAssertNil(FullAccess.answer([.ended, .unsure]))
    }

    func testNoAnswerChangesNothing() {
        for status in [FullStatus.unknown, .free, .subscribed, .expired] {
            XCTAssertEqual(FullAccess.next(status, answer: nil), status)
        }
    }

    func testAnswerWins() {
        XCTAssertEqual(FullAccess.next(.subscribed, answer: .expired), .expired, "到期、退款要收回來")
        XCTAssertEqual(FullAccess.next(.expired, answer: .subscribed), .subscribed, "續訂自動接上")
        XCTAssertEqual(FullAccess.next(.unknown, answer: .free), .free)
    }
}
