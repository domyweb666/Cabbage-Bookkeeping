import FinanceCore
import SwiftUI

// 水族館從外面看的樣子：還一期亮一塊（招牌、門口的燈、售票口、大廳的窗、外牆、屋頂）。
// 照試玩版 design/takeover-proto-1227/index.html 的 buildingSvg 畫，座標是它的 340×184，畫的時候整張等比放大。
// 放在欠款卡和前館長的信上面；立體的館只管整體明暗，哪一塊亮了靠這張圖交代。

extension Theme {
    /// 館外觀那張圖的顏色，照試玩版。是圖案，不帶意思，淺色深色都一樣。
    enum Building {
        private static func paint(_ hex: UInt32) -> Color { Color(domyLight: hex, domyDark: hex) }

        /// 天空，亮了幾塊就用第幾個，越還越藍。
        static let skies: [Color] = [
            paint(0xAEB8BA), paint(0xB4C4C8), paint(0xB9D2D8), paint(0xBDDEE6), paint(0xBFE6EF), paint(0xC2EDF6),
            paint(0xC6F2FA),
        ]
        static let groundDull = paint(0x868F91)
        static let ground = paint(0x7CCBB5)
        static let roofDull = paint(0x6A7274)
        static let teal = paint(0x17616D)
        static let ink = paint(0x12383F)
        static let gold = paint(0xF7BD2F)
        static let goldEdge = paint(0xB88400)
        static let goldInk = paint(0x3A2A00)
        static let glow = paint(0xFFE38A)
        static let bulb = paint(0xFFD24A)
        static let hole = paint(0x2F3537)
        static let wallDull = paint(0x8F9799)
        static let wall = paint(0xF6FCFA)
        static let wallBand = paint(0x3FA7A0)
        static let crack = paint(0x4A5254)
        static let doorDull = paint(0x3D4345)
        static let glassDull = paint(0x42494B)
        static let glass = paint(0x8FDDEB)
        static let bulbDull = paint(0x565E60)
        static let boothDull = paint(0x70787A)
        static let white = paint(0xFFFFFF)
        static let coral = paint(0xE85D75)
        static let orange = paint(0xF59E42)
        static let signDull = paint(0x7A8284)
        static let signInkDull = paint(0x5A6264)
    }
}

extension Theme.Part {
    /// 館外觀那張圖畫的時候用的座標大小。
    static let buildingArt = CGSize(width: 340, height: 184)
}

/// 館外觀的圖。lit 是亮了幾塊，0 到 6。
struct MuseumBuildingPicture: View {
    let lit: Int

    var body: some View {
        let art = Theme.Part.buildingArt
        Canvas { context, size in
            let scale = size.width / art.width
            context.scaleBy(x: scale, y: scale)
            MuseumBuildingArt(lit: lit).draw(in: &context)
        }
        .aspectRatio(art.width / art.height, contentMode: .fit)
        .clipShape(.rect(cornerRadius: Theme.keyRadius, style: .continuous))
        // 圖上的字跟著圖放大，不跟著系統字級，不然招牌的字會跑出招牌。
        .dynamicTypeSize(.large)
        .accessibilityElement()
        .accessibilityLabel(Words.Takeover.pictureSpoken(lit))
        .accessibilityAddTraits(.isImage)
        .accessibilityIdentifier("museum-building")
    }
}

/// 六塊的小標籤，亮了的後面寫「亮了」。一排放不下就換行。
struct MuseumPieceChips: View {
    let lit: Int

    var body: some View {
        MuseumFlow(spacing: Gap.item) {
            ForEach(MuseumPiece.allCases, id: \.rawValue) { piece in
                chip(piece, isOn: lit > piece.rawValue)
            }
        }
    }

    private func chip(_ piece: MuseumPiece, isOn: Bool) -> some View {
        Text(isOn ? Words.Takeover.pieceLit(piece) : Words.Takeover.piece(piece))
            .font(isOn ? Typo.footnote.font.weight(.semibold) : Typo.footnote.font)
            .foregroundStyle(isOn ? Theme.onAccentSoft : Theme.secondaryText)
            .padding(.horizontal, Gap.item)
            .padding(.vertical, Gap.tight)
            .background(isOn ? Theme.accentSoft : Theme.disabled, in: .capsule)
            .accessibilityIdentifier("museum-piece-\(piece.rawValue)")
    }
}

// MARK: - 畫

/// 一塊一塊畫。每一塊亮了和沒亮各有一個樣子。
private struct MuseumBuildingArt {
    private typealias Ink = Theme.Building

    let lit: Int

    private func isOn(_ piece: MuseumPiece) -> Bool { lit > piece.rawValue }

    func draw(in context: inout GraphicsContext) {
        sky(&context)
        roof(&context)
        wall(&context)
        windows(&context)
        lamps(&context)
        booth(&context)
        sign(&context)
    }

    // MARK: 形狀

    private func box(_ x: CGFloat, _ y: CGFloat, _ width: CGFloat, _ height: CGFloat, round: CGFloat = 0) -> Path {
        Path(roundedRect: CGRect(x: x, y: y, width: width, height: height), cornerSize: CGSize(width: round, height: round))
    }

    private func line(_ points: [CGPoint], closes: Bool = false) -> Path {
        var path = Path()
        path.addLines(points)
        if closes { path.closeSubpath() }
        return path
    }

    private func dot(_ x: CGFloat, _ y: CGFloat, _ radiusX: CGFloat, _ radiusY: CGFloat? = nil) -> Path {
        let tall = radiusY ?? radiusX
        return Path(ellipseIn: CGRect(x: x - radiusX, y: y - tall, width: radiusX * 2, height: tall * 2))
    }

    private func point(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: x, y: y) }

    // MARK: 每一塊

    private func sky(_ context: inout GraphicsContext) {
        let art = Theme.Part.buildingArt
        let step = min(max(lit, 0), Ink.skies.count - 1)
        context.fill(box(0, 0, art.width, art.height), with: .color(Ink.skies[step]))
        // 售票口亮了，門口的地也跟著綠起來。
        context.fill(box(0, 160, art.width, 24), with: .color(isOn(.booth) ? Ink.ground : Ink.groundDull))
    }

    private func roof(_ context: inout GraphicsContext) {
        let isLit = isOn(.roof)
        let shape = line([point(46, 72), point(186, 26), point(326, 72)], closes: true)
        context.fill(shape, with: .color(isLit ? Ink.teal : Ink.roofDull))
        if isLit {
            context.stroke(line([point(186, 26), point(186, 8)]), with: .color(Ink.ink), lineWidth: 2)
            context.fill(line([point(186, 8), point(204, 13), point(186, 18)], closes: true), with: .color(Ink.gold))
        } else {
            context.fill(dot(96, 60, 10, 4), with: .color(Ink.hole))
            context.fill(dot(262, 62, 12, 4), with: .color(Ink.hole))
            context.stroke(line([point(150, 40), point(160, 52), point(152, 62)]), with: .color(Ink.hole), lineWidth: 2)
        }
    }

    private func wall(_ context: inout GraphicsContext) {
        let isLit = isOn(.wall)
        context.fill(box(56, 72, 260, 88), with: .color(isLit ? Ink.wall : Ink.wallDull))
        if isLit {
            context.fill(box(56, 148, 260, 12), with: .color(Ink.wallBand))
        } else {
            let left = line([point(64, 72), point(76, 96), point(68, 118), point(82, 140)])
            let right = line([point(310, 84), point(298, 104), point(308, 128), point(296, 150)])
            context.stroke(left, with: .color(Ink.crack), lineWidth: 2.5)
            context.stroke(right, with: .color(Ink.crack), lineWidth: 2.5)
            context.stroke(line([point(150, 76), point(158, 92)]), with: .color(Ink.crack), lineWidth: 2)
        }
        context.fill(box(166, 112, 40, 48, round: 3), with: .color(isLit ? Ink.teal : Ink.doorDull))
    }

    private func windows(_ context: inout GraphicsContext) {
        let isLit = isOn(.windows)
        for (index, x) in [CGFloat(76), CGFloat(236)].enumerated() {
            let frame = box(x, 90, 60, 44, round: 4)
            context.fill(frame, with: .color(isLit ? Ink.glass : Ink.glassDull))
            context.stroke(frame, with: .color(isLit ? Ink.teal : Ink.hole), lineWidth: 2)
            if isLit {
                fish(&context, x: x + 32, y: 112, color: index == 0 ? Ink.orange : Ink.coral, flips: index == 1)
                context.fill(box(x, 90, 60, 8), with: .color(Ink.white.opacity(0.5)))
            } else {
                let long = line([point(x + 8, 92), point(x + 26, 112), point(x + 18, 132)])
                context.stroke(long, with: .color(Ink.wallDull), lineWidth: 1.5)
                context.stroke(line([point(x + 26, 112), point(x + 50, 104)]), with: .color(Ink.wallDull), lineWidth: 1.5)
            }
        }
    }

    /// 窗裡的小魚：尾巴、身體、眼睛。flips 是頭朝左。
    private func fish(_ context: inout GraphicsContext, x: CGFloat, y: CGFloat, color: Color, flips: Bool) {
        let wide: CGFloat = 9
        let tall: CGFloat = 5
        let side: CGFloat = flips ? 1 : -1
        let tail = line(
            [
                point(x + side * wide, y), point(x + side * (wide + 6), y - tall),
                point(x + side * (wide + 6), y + tall),
            ],
            closes: true
        )
        context.fill(tail, with: .color(color))
        context.fill(dot(x, y, wide, tall), with: .color(color))
        context.fill(dot(x - side * wide / 2, y - 1, 1.2), with: .color(Ink.ink))
    }

    private func lamps(_ context: inout GraphicsContext) {
        let isLit = isOn(.lamps)
        for x in [CGFloat(156), CGFloat(216)] {
            let bulb = dot(x, 100, 6)
            if isLit {
                context.fill(dot(x, 100, 15), with: .color(Ink.glow.opacity(0.45)))
                context.fill(bulb, with: .color(Ink.bulb))
                context.stroke(bulb, with: .color(Ink.goldEdge), lineWidth: 1)
            } else {
                context.fill(bulb, with: .color(Ink.bulbDull))
                context.stroke(bulb, with: .color(Ink.doorDull), lineWidth: 1)
            }
        }
    }

    private func booth(_ context: inout GraphicsContext) {
        let isLit = isOn(.booth)
        let frame = box(8, 112, 44, 48)
        context.fill(frame, with: .color(isLit ? Ink.white : Ink.boothDull))
        context.stroke(frame, with: .color(isLit ? Ink.teal : Ink.crack), lineWidth: 2)
        if isLit {
            let awning = line([point(4, 112), point(56, 112), point(50, 100), point(10, 100)], closes: true)
            context.fill(awning, with: .color(Ink.coral))
            context.fill(box(16, 120, 28, 18), with: .color(Ink.glass))
            let words = Text(Words.Takeover.boothText)
                .font(Typo.caption.font.weight(.bold))
                .foregroundStyle(Ink.teal)
            context.draw(words, at: point(30, 150))
        } else {
            context.stroke(line([point(10, 116), point(50, 156)]), with: .color(Ink.doorDull), lineWidth: 4)
            context.stroke(line([point(50, 116), point(10, 156)]), with: .color(Ink.doorDull), lineWidth: 4)
        }
    }

    private func sign(_ context: inout GraphicsContext) {
        if isOn(.sign) {
            context.fill(box(122, 38, 128, 34, round: 8), with: .color(Ink.glow.opacity(0.6)))
            let board = box(126, 42, 120, 26, round: 6)
            context.fill(board, with: .color(Ink.gold))
            context.stroke(board, with: .color(Ink.goldEdge), lineWidth: 2)
            let words = Text(Words.Takeover.signText)
                .font(Typo.callout.font.weight(.heavy))
                .foregroundStyle(Ink.goldInk)
            context.draw(words, at: point(186, 55))
        } else {
            // 沒亮的招牌歪一邊，還掉了一個字。
            var tilted = context
            tilted.translateBy(x: 186, y: 55)
            tilted.rotate(by: .degrees(-7))
            tilted.translateBy(x: -186, y: -55)
            let board = box(126, 44, 120, 26, round: 6)
            tilted.fill(board, with: .color(Ink.signDull))
            tilted.stroke(board, with: .color(Ink.crack), lineWidth: 2)
            let words = Text(Words.Takeover.signBroken)
                .font(Typo.callout.font.weight(.heavy))
                .foregroundStyle(Ink.signInkDull)
            tilted.draw(words, at: point(186, 57))
        }
    }
}
