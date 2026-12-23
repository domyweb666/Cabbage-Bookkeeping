import FinanceCore
import SwiftUI

// 喊價才會來的 13 種魚怎麼畫（多米 2026-12-23）。圖是 design/aquarium/export_bid_fish.py 放進 Assets 的。
// 跟晚上來的魚同一種轉身圖（PixelSprite.swift），差在格子大小照種類不同：小 32、中 48、大 64、藍鯨 96。
// 一顆像素固定畫成整數點，所以大小用倍數給，不能給任意寬度。

extension Motion {
    /// 原地轉一圈幾秒。
    static let bidSpin: Double = 3.2
    /// 往兩邊各游這麼遠以內，用原本的速度；更遠的照比例拉長時間，不會衝來衝去。
    static let bidSwimReach: Double = 28
}

/// 一條喊價的魚。透明底，不給讀螢幕念，名字由外面那一層念。
/// 減少動態、畫面測試（資料放記憶體）時一律靜止。
struct BidFishArt: View {
    enum Move: Hashable {
        /// 靜止，頭朝右。
        case still
        /// 停在原地擺尾。
        case wag
        /// 停在原地慢慢轉圈，揭曉和圖鑑詳情用。
        case spin
        /// 往左右各游 reach 點再掉頭。會游出自己的框，外面要留位子。
        case swim(reach: CGFloat)
    }

    let id: String
    let scale: Int
    /// 有給就整條壓成這個顏色的剪影，例如 Theme.fishShadow、Theme.disabled。
    let shade: Color?
    let move: Move

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    /// id 是魚的代號（B01 到 B13），scale 是一顆像素畫幾點。
    init(id: String, scale: Int = 1, shade: Color? = nil, move: Move = .still) {
        self.id = id
        self.scale = max(1, scale)
        self.shade = shade
        self.move = move
    }

    /// 畫出來的邊長（點）。
    static func side(_ id: String, scale: Int = 1) -> CGFloat {
        CGFloat(cell(id) * max(1, scale))
    }

    /// 放得進 side 這麼大的框，最大能畫幾倍。最少 1 倍（藍鯨 1 倍就要 96）。
    static func scale(_ id: String, fitting side: CGFloat) -> Int {
        max(1, Int(side) / cell(id))
    }

    private static func cell(_ id: String) -> Int {
        WeeklyBidFish.named(id)?.pixelCell ?? Theme.Part.pixelCell
    }

    private var side: CGFloat { Self.side(id, scale: scale) }

    private var moves: Bool { move != .still && !reduceMotion && !AppConfig.current.inMemory }

    var body: some View {
        Group {
            if moves {
                TimelineView(.periodic(from: .now, by: Motion.pixelTick)) { context in
                    moving(at: context.date.timeIntervalSinceReferenceDate)
                }
            } else {
                shaded(still)
            }
        }
        .frame(width: side, height: side)
        .accessibilityHidden(true)
    }

    private var still: some View {
        Image("Fish-" + id)
            .interpolation(.none)
            .resizable()
            .frame(width: side, height: side)
    }

    @ViewBuilder
    private func moving(at now: TimeInterval) -> some View {
        if let frames = PixelSheet.frames("FishSheet-" + id, cell: Self.cell(id)) {
            let current = place(at: now)
            shaded(PixelFrame(image: frames[current.row][current.turn], size: side))
                .offset(x: current.x)
        } else {
            shaded(still)
        }
    }

    @ViewBuilder
    private func shaded(_ picture: some View) -> some View {
        if let shade {
            shade
                .frame(width: side, height: side)
                .mask { picture }
        } else {
            picture
        }
    }

    /// 這一刻離原位多遠、朝哪一格、尾巴擺到哪。
    private struct Spot {
        var x: CGFloat = 0
        var turn = 0
        var row = 0
    }

    private func place(at now: TimeInterval) -> Spot {
        let row: Int = Int(now * Motion.swimWag) % Theme.Part.pixelRows
        switch move {
        case .still:
            return Spot()
        case .wag:
            return Spot(row: row)
        case .spin:
            let turns: Double = Double(Theme.Part.pixelTurns)
            return Spot(turn: Int(now / Motion.bidSpin * turns) % Theme.Part.pixelTurns, row: row)
        case .swim(let reach):
            let pose = SwimPose(now: now, index: 0, reach: reach, pace: max(1, Double(reach) / Motion.bidSwimReach))
            return Spot(x: pose.x, turn: pose.turn, row: pose.row)
        }
    }
}
