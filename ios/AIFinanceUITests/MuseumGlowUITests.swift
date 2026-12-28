import UIKit
import XCTest

/// 接手水族館：館裡空的缸、整館跟著開館布置變亮，截圖 700–709。
/// 都帶 -museumStill，館停住，明暗直接是結果，拍到的不會是亮到一半的樣子。
final class MuseumGlowUITests: MuseumUITestCase {
    /// 館在畫面的哪一段（從上面算幾成）。上面是資源列，下面是今天卡和分頁列，只取中間。
    private static let band = 0.3...0.6
    private static let side = 48

    private static let intros = ["museum-letter-go", "museum-veteran-go"]

    /// 打開 app 走到館。一打開的信或舊玩家說明可能蓋住整個畫面，所以不用 launch 等門票，自己等、有就收掉。
    private func open(_ demo: String, extra: [String] = []) {
        app.launchArguments = [
            "-memoryStore", "-noAutoEntry", "-museumStill",
            "-AppleLanguages", "(zh-Hant)", "-AppleLocale", "zh_TW",
            "-museumDemo", demo,
        ] + extra
        app.launch()
        let isUp = poll(patience) { (Self.intros + ["museum-tickets"]).contains { any($0).exists } }
        XCTAssertTrue(isUp, "\(demo) 打開後要看到館或是信")
        for id in Self.intros where any(id).waitForExistence(timeout: 3) {
            tapAway(id)
        }
        XCTAssertTrue(any("museum-tickets").waitForExistence(timeout: patience), "\(demo) 收掉信以後要看到館")
        enterMuseum()
        collectIfDue()
    }

    /// 等立體畫面補畫好再拍，回傳館那一段平均多亮（0…1）。
    private func brightness(_ name: String) throws -> Double {
        Thread.sleep(forTimeInterval: 2)
        let shot = XCUIScreen.main.screenshot()
        let attachment = XCTAttachment(screenshot: shot)
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)

        let image = try XCTUnwrap(shot.image.cgImage)
        let side = Self.side
        var pixels = [UInt8](repeating: 0, count: side * side * 4)
        let isDrawn = pixels.withUnsafeMutableBytes { raw -> Bool in
            guard let context = CGContext(
                data: raw.baseAddress, width: side, height: side, bitsPerComponent: 8, bytesPerRow: side * 4,
                space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
            ) else { return false }
            context.interpolationQuality = .medium
            context.draw(image, in: CGRect(x: 0, y: 0, width: side, height: side))
            return true
        }
        XCTAssertTrue(isDrawn, "截圖縮不了")
        // 記憶體裡第一列是畫面最上面那一列。
        let rows = Int(Double(side) * Self.band.lowerBound)..<Int(Double(side) * Self.band.upperBound)
        var sum = 0.0
        for row in rows {
            for column in 0..<side {
                let at = (row * side + column) * 4
                sum += 0.299 * Double(pixels[at]) + 0.587 * Double(pixels[at + 1]) + 0.114 * Double(pixels[at + 2])
            }
        }
        return sum / Double(rows.count * side) / 255
    }

    /// 這一館有幾個缸位寫著這幾個字。
    private func sites(_ words: String) -> Int {
        let rule = NSPredicate(format: "identifier BEGINSWITH %@ AND label CONTAINS %@", "museum-site-", words)
        return app.descendants(matching: .any).matching(rule).count
    }

    // MARK: - 整館的明暗

    /// 剛開始（一樣都沒裝）的館，比裝完六樣的暗很多。
    func testNewMuseumIsDimmer() throws {
        open("start")
        let start = try brightness("700-剛開始-館是暗的")
        open("rich")
        let rich = try brightness("701-裝完六樣-館是亮的")
        XCTAssertLessThan(start, rich * 0.97, "剛開始 \(start)，還完 \(rich)：暗和亮起來要一眼看得出來")
    }

    /// 深色模式最暗那一階也看得到館，不是一片黑。
    func testDimmestNightIsStillVisible() throws {
        open("start", extra: ["-forceDark"])
        let start = try brightness("702-深色-剛開始")
        XCTAssertGreaterThan(start, 0.06, "深色剛開始 \(start)：太黑了，看不到館")
        XCTAssertEqual(sites("空的缸"), 5, "深色一樣標得出五個空的缸")
    }

    /// 裝一樣，館亮一階。
    func testPayingMakesItBrighter() throws {
        open("veteran")
        let before = try brightness("703-裝之前")
        tap("museum-stars", opens: "museum-setup-go")
        reach("museum-setup-go")
        tap("museum-setup-go") { label("museum-setup-progress").contains("裝好 1") }
        tapAway("museum-stars-close")
        let after = try brightness("704-裝一樣後")
        XCTAssertGreaterThan(after, before * 1.005, "裝之前 \(before)，裝之後 \(after)：裝一樣要亮一階")
    }

    // MARK: - 空的缸

    /// 剛開始有五個空的缸，都點得到；布置好一個，那一格變成有水的缸。
    func testBrokenTanksCanBeMended() throws {
        open("start")
        XCTAssertEqual(sites("空的缸"), 5, "淺海館六個缸位，五個是空的")
        _ = try brightness("705-五個空的缸")

        let broken = site("空的缸")
        openSite(broken, "museum-build-go")
        pickTank("food")
        // 開局的材料都是自選，要自己按才會拿去補。
        if !any("museum-build-go").isEnabled, any("museum-build-fill").exists {
            reach("museum-build-fill")
            tap("museum-build-fill") { any("museum-build-go").isEnabled }
        }
        tap("museum-build-go", opens: "museum-tank-close")
        closeTank()
        XCTAssertTrue(wait(broken, contains: "海藻林"), "布置好的那一格是海藻林")
        XCTAssertEqual(sites("空的缸"), 4)
        _ = try brightness("706-布置好一缸")
    }
}
