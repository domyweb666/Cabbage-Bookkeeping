import XCTest

extension XCUIElement {
    /// 點一顆按鈕。慢的 CI 機器上，畫面明明停好了，isHittable 還是可能一直回報點不到；
    /// 這時直接按它的位置。真的被蓋住的話按了也沒用，後面等下一頁出來的那一條會紅。
    func tapMenuRow() {
        if isHittable {
            tap()
        } else {
            coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
        }
    }
}
