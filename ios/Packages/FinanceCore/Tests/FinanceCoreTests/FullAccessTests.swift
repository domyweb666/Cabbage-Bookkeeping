import FinanceCore
import XCTest

final class FullAccessTests: XCTestCase {
    private let all: [FullStatus] = [.unknown, .free, .owned, .revoked]

    func testOnlyOwnedIsUnlocked() {
        XCTAssertTrue(FullAccess.isUnlocked(.owned))
        for status in [FullStatus.unknown, .free, .revoked] {
            XCTAssertFalse(FullAccess.isUnlocked(status), "\(status)")
        }
    }

    func testInviteNeedsPurchaseOnlyForNewShare() {
        XCTAssertTrue(FullAccess.needsPurchaseToInvite(.free, isShared: false))
        XCTAssertTrue(FullAccess.needsPurchaseToInvite(.unknown, isShared: false))
        XCTAssertTrue(FullAccess.needsPurchaseToInvite(.revoked, isShared: false), "退款後不能再開新的")
        XCTAssertFalse(FullAccess.needsPurchaseToInvite(.owned, isShared: false))
        // 退款之後，已經開的那本照常管，移得出人。
        XCTAssertFalse(FullAccess.needsPurchaseToInvite(.revoked, isShared: true))
        XCTAssertFalse(FullAccess.needsPurchaseToInvite(.free, isShared: true))
    }

    func testRecordsFromApple() {
        XCTAssertEqual(FullAccess.answer(hasEntitlement: false, wasRevoked: false), .free)
        XCTAssertEqual(FullAccess.answer(hasEntitlement: true, wasRevoked: false), .owned)
        XCTAssertEqual(FullAccess.answer(hasEntitlement: false, wasRevoked: true), .revoked)
        XCTAssertEqual(FullAccess.answer(hasEntitlement: true, wasRevoked: true), .owned, "手上有算數的那一筆就是買了")
    }

    func testNoAnswerKeepsLastKnown() {
        for status in all {
            XCTAssertEqual(FullAccess.next(status, answer: nil), status)
        }
    }

    func testAnswerWins() {
        XCTAssertEqual(FullAccess.next(.owned, answer: .revoked), .revoked, "退款要收回來")
        XCTAssertEqual(FullAccess.next(.owned, answer: .free), .free)
        XCTAssertEqual(FullAccess.next(.revoked, answer: .owned), .owned, "再買一次就接上")
        XCTAssertEqual(FullAccess.next(.unknown, answer: .free), .free)
    }

    /// 存在手機上的字不能變，變了等於忘掉上次知道的。
    func testStoredNamesStay() {
        XCTAssertEqual(all.map(\.rawValue), ["unknown", "free", "owned", "revoked"])
    }
}
