import XCTest

extension XCUIElement {
    /// 點側選單裡的一列。慢的 CI 機器上，選單明明整個打開了，isHittable 還是可能一直回報點不到；
    /// 這時直接按那一列的位置。真的被蓋住的話按了也沒用，後面「選單要收起來」那一條會紅。
    func tapMenuRow() {
        if isHittable {
            tap()
        } else {
            coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
        }
    }
}
