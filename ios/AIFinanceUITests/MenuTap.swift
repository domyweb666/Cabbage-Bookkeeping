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

extension XCUIApplication {
    /// 水族館頁捲過頭，要點的東西上半截躲到「這週還沒對帳」那一條後面時，慢慢往下拉回來，露出整個再點。
    /// 只露出一截時 isHittable 也是 true，可是點中間會點到前面那一條。別的頁沒有那一條，就什麼都不做。
    func pullOutFromStatus(_ element: XCUIElement) {
        let status = buttons["aquariumStatus"]
        let bar = buttons["aquariumEntry"]
        for _ in 0..<3 {
            guard element.exists, status.exists, bar.exists else { return }
            let hidden = status.frame.maxY - element.frame.minY
            // 拉多少就露多少，不把它推到底部那排鈕後面。
            let room = bar.frame.minY - element.frame.maxY
            let distance = min(hidden + 12, room, 300)
            guard element.frame.midY < status.frame.maxY + 12, distance > 12 else { return }
            let start = coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.45))
            let end = start.withOffset(CGVector(dx: 0, dy: distance))
            start.press(forDuration: 0.05, thenDragTo: end, withVelocity: .slow, thenHoldForDuration: 0.3)
        }
    }
}
