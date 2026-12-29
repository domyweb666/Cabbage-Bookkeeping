import FinanceCore
import SwiftUI

// 水族館從外面看的樣子：裝一樣多一塊（招牌、門口的燈、售票口、大廳的窗、外牆、屋頂），深色模式是晚上。
// 圖是用館裡同一盒立體零件搭好拍的（多米 2026-12-29：平面畫的很醜，要用 3D 模型），一種進度一張。
// 要改樣子改 design/aquarium/museum-app/tools/building.js，跑 building-shoot.mjs 重拍。
// 還沒裝的部分像新館在施工，沒有破洞和裂痕（多米 2026-12-28「新開始」）。
// 放在開館布置那張卡和開場的卡上面；立體的館只管整體明暗，裝到哪靠這張圖交代。

/// 館外觀的圖。lit 是裝好幾樣，0 到 6。
struct MuseumBuildingPicture: View {
    let lit: Int

    private var step: Int { min(max(lit, 0), MuseumPiece.allCases.count) }

    var body: some View {
        Image(MuseumArt.building(step))
            .resizable()
            .interpolation(.high)
            .scaledToFit()
            .clipShape(.rect(cornerRadius: Theme.keyRadius, style: .continuous))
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
