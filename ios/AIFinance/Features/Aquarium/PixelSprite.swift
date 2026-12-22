import SwiftUI
import UIKit

// 像素魚（多米 2026-12-22：要像素畫風，魚要像立體的能轉一圈）。
// 圖是 design/aquarium/make_assets.py 算出來的：每種魚一張「轉身圖」FishSheet-代號，
// 兩列、每列 24 格，一格一個方向（第 0 格頭朝右、第 6 格朝鏡頭、第 12 格朝左、第 18 格背對）；
// 第 0 列尾巴在中間，第 1 列尾巴擺到一邊，同一個方向的兩格輪流播就是擺尾。
// Assets 裡沒有轉身圖的時候，缸裡照舊用程式畫的色塊（TankView 會自己退回去）。

extension Theme.Part {
    /// 轉身圖一列幾格（一圈分成幾個方向）。
    static let pixelTurns = 24
    /// 轉身圖幾列（擺尾的兩個樣子）。
    static let pixelRows = 2
    /// 住下來的魚的轉身圖一格幾顆像素。
    static let pixelCell = 32
    /// 記帳小魚的轉身圖一格幾顆像素。
    static let pixelCellSmall = 16
    /// 住下來的魚往兩邊各游多遠。
    static let tankReach: CGFloat = 14
    /// 記帳的小魚往兩邊各游多遠。大的魚離缸邊近，會再縮（TankView 的 room）。
    static let tankSmallReach: CGFloat = 9
    /// 記帳的小魚離缸邊至少多遠：缸的外框（mapTankFrame）蓋住的那一圈。
    static let tankFishEdge: CGFloat = 4
}

extension Motion {
    /// 像素魚多久換一格。像素動畫一秒十格就夠，再快只是費電。
    static let pixelTick: TimeInterval = 0.1
    /// 游一個來回最少幾秒；每條魚再各自多一點，不會整缸同時掉頭。
    static let swimLap: Double = 7
    static let swimLapSpread: Double = 0.9
    /// 每條魚在一個來回裡錯開多少秒。
    static let swimOffset: Double = 1.3
    /// 一個來回裡，游過去佔多少、掉頭佔多少（兩趟加兩次掉頭剛好是 1）。
    static let swimGlide: Double = 0.4
    static let swimTurn: Double = 0.1
    /// 一秒擺幾次尾。
    static let swimWag: Double = 3
}

/// 轉身圖切好的每一格。只切一次，之後從這裡拿。只在畫面那條線上用。
enum PixelSheet {
    private static var cache: [String: [[CGImage]]] = [:]
    private static var missing: Set<String> = []

    /// 一張轉身圖的每一格：[列][方向]。Assets 裡沒有這張圖、或大小不對，回傳 nil。
    static func frames(_ name: String, cell: Int) -> [[CGImage]]? {
        if let ready = cache[name] { return ready }
        if missing.contains(name) { return nil }
        guard let sheet = UIImage(named: name)?.cgImage,
              sheet.width >= cell * Theme.Part.pixelTurns, sheet.height >= cell * Theme.Part.pixelRows
        else {
            missing.insert(name)
            return nil
        }
        var rows: [[CGImage]] = []
        for row in 0..<Theme.Part.pixelRows {
            var line: [CGImage] = []
            for turn in 0..<Theme.Part.pixelTurns {
                let box = CGRect(x: turn * cell, y: row * cell, width: cell, height: cell)
                guard let piece = sheet.cropping(to: box) else {
                    missing.insert(name)
                    return nil
                }
                line.append(piece)
            }
            rows.append(line)
        }
        cache[name] = rows
        return rows
    }
}

/// 轉身圖的一格，放大時保持一顆一顆的，不抹平。
struct PixelFrame: View {
    let image: CGImage
    let size: CGFloat

    var body: some View {
        Image(decorative: image, scale: 1)
            .interpolation(.none)
            .resizable()
            .frame(width: size, height: size)
    }
}

/// 一條魚這一刻在哪、朝哪、尾巴擺到哪。
/// 一個來回：往右游 → 在右邊掉頭（轉過正面）→ 往左游 → 在左邊掉頭（轉過背面）。
struct SwimPose {
    /// 離原位往右多少（負的是往左）。
    let x: CGFloat
    /// 轉身圖的第幾格。
    let turn: Int
    /// 轉身圖的第幾列（擺尾）。
    let row: Int

    /// now 是 nil 就停在原位、頭朝右（減少動態、畫面測試）。pace 是一個來回要花幾倍的時間，游得遠的要大一點。
    init(now: TimeInterval?, index: Int, reach: CGFloat, pace: Double = 1) {
        guard let now else {
            x = 0
            turn = 0
            row = 0
            return
        }
        let half: Int = Theme.Part.pixelTurns / 2
        let lap: Double = (Motion.swimLap + Double(index % 4) * Motion.swimLapSpread) * pace
        var phase: Double = (now + Double(index) * Motion.swimOffset) / lap + (index % 2 == 0 ? 0 : 0.5)
        phase -= phase.rounded(.down)
        row = Int(now * Motion.swimWag + Double(index)) % Theme.Part.pixelRows

        let glide: Double = Motion.swimGlide
        let spin: Double = Motion.swimTurn
        if phase < glide {
            x = reach * CGFloat(Self.ease(phase / glide) * 2 - 1)
            turn = 0
        } else if phase < glide + spin {
            x = reach
            turn = min(half, Int((phase - glide) / spin * Double(half)))
        } else if phase < glide * 2 + spin {
            x = reach * CGFloat(1 - Self.ease((phase - glide - spin) / glide) * 2)
            turn = half
        } else {
            x = -reach
            let step: Int = Int((phase - glide * 2 - spin) / spin * Double(half))
            turn = (half + min(half, step)) % Theme.Part.pixelTurns
        }
    }

    /// 慢慢起步、慢慢停。
    private static func ease(_ t: Double) -> Double {
        t * t * (3 - 2 * t)
    }
}
