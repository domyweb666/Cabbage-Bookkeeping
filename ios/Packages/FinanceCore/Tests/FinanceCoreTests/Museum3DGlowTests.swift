@testable import FinanceCore
import XCTest

/// 館的明暗：開館布置裝了幾樣對到多亮。
final class Museum3DGlowTests: XCTestCase {
    private let count = MuseumParams.standard.pieceTickets.count

    /// 一期都沒還最暗，每還一期亮一階，還完跟原本一樣。
    func testEveryPaymentIsBrighter() {
        XCTAssertEqual(count, 6)
        let steps = (0...count).map { Museum3DGlow(paid: $0, count: count) }
        for isNight in [false, true] {
            let lights = steps.map { $0.light(isNight: isNight) }
            XCTAssertEqual(lights.last, 1)
            for (one, two) in zip(lights, lights.dropFirst()) {
                XCTAssertGreaterThan(two - one, 0.025, "每一階都要看得出來")
            }
        }
        XCTAssertEqual(steps[0].light(isNight: false), Museum3DGlow.dimmest)
        XCTAssertEqual(steps[0].light(isNight: true), Museum3DGlow.nightDimmest)
        XCTAssertEqual(steps[0].color, Museum3DGlow.palest)
        XCTAssertEqual(steps[3].light(isNight: false), 0.88, accuracy: 1e-5)
        XCTAssertEqual(steps[3].color, 0.9, accuracy: 1e-5)
        XCTAssertEqual(steps[count], .bright)
        XCTAssertEqual(steps[count].color, 1)
    }

    /// 晚上本來就暗，最暗那一階壓得比白天少，空的缸也是。
    func testNightStaysVisible() {
        let start = Museum3DGlow(paid: 0, count: count)
        XCTAssertGreaterThan(start.light(isNight: true), start.light(isNight: false))
        XCTAssertGreaterThanOrEqual(start.light(isNight: true), 0.7)
        XCTAssertGreaterThan(Museum3DGlow.tint(worn: 1, isNight: true), Museum3DGlow.tint(worn: 1, isNight: false))
        XCTAssertEqual(Museum3DGlow.tint(worn: 0, isNight: false), 1)
        XCTAssertEqual(Museum3DGlow.tint(worn: 1, isNight: false), Museum3DGlow.dull, accuracy: 1e-6)
        XCTAssertEqual(Museum3DGlow.tint(worn: 0.5, isNight: false), 0.9, accuracy: 1e-5)
    }

    /// 存檔的數字怪怪的也不會超出去。
    func testOddNumbers() {
        XCTAssertEqual(Museum3DGlow(paid: -3, count: count).share, 0)
        XCTAssertEqual(Museum3DGlow(paid: 99, count: count), .bright)
        XCTAssertEqual(Museum3DGlow(paid: 0, count: 0), .bright, "沒有開館布置就是全亮")
        XCTAssertEqual(Museum3DGlow(share: 2).share, 1)
    }

    /// 還一期：0.8 秒亮到下一階，中間不會倒退；亮到一半又還一期，從現在的亮度接下去。
    func testFade() {
        var fade = Museum3DGlow.Fade()
        XCTAssertEqual(fade.glow, .bright)
        fade.head(to: Museum3DGlow(paid: 2, count: count), moves: false)
        XCTAssertEqual(fade.glow, Museum3DGlow(paid: 2, count: count))
        XCTAssertTrue(fade.isDone)

        fade.head(to: Museum3DGlow(paid: 3, count: count), moves: true)
        XCTAssertFalse(fade.isDone)
        XCTAssertEqual(fade.glow, Museum3DGlow(paid: 2, count: count))
        var last = fade.glow.share
        for _ in 0..<8 {
            fade.step(0.05)
            XCTAssertGreaterThan(fade.glow.share, last)
            last = fade.glow.share
        }
        // 同一個目標再說一次，不會從頭來。
        fade.head(to: Museum3DGlow(paid: 3, count: count), moves: true)
        XCTAssertEqual(fade.glow.share, last)
        fade.head(to: Museum3DGlow(paid: 4, count: count), moves: true)
        XCTAssertEqual(fade.glow.share, last, accuracy: 1e-6, "接著現在的亮度")
        for _ in 0..<20 { fade.step(0.05) }
        XCTAssertTrue(fade.isDone)
        XCTAssertEqual(fade.glow, Museum3DGlow(paid: 4, count: count))

        fade.head(to: Museum3DGlow(paid: 5, count: count), moves: true)
        fade.settle()
        XCTAssertEqual(fade.glow, Museum3DGlow(paid: 5, count: count))
    }
}
