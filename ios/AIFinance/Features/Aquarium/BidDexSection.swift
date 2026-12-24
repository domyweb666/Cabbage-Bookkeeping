import FinanceCore
import SwiftUI

/// 圖鑑裡「喊價來的魚」那一區，13 種（多米 2026-12-23）。上面「見過幾種」的總數不算這一區。
/// 魚都畫 1 倍，大小照喊的那一級，貼齊下緣；藍鯨 96 點放不進一般的格子，自己一排。
struct BidDexSection: View {
    @Environment(LedgerModel.self) private var model

    /// 跟圖鑑其他區同一組欄位。
    let columns: [GridItem]

    var body: some View {
        let items: [WeeklyBidCatch] = model.bidCatches
        VStack(alignment: .leading, spacing: Gap.item) {
            DexSectionHead(
                title: Words.Bid.dexTitle, met: items.filter { $0.hasMet }.count, total: items.count
            )
            VStack(spacing: Gap.cardPad) {
                LazyVGrid(columns: columns, spacing: Gap.cardPad) {
                    ForEach(items.filter { $0.fish.level != nil }) { cell($0) }
                }
                ForEach(items.filter { $0.fish.level == nil }) { cell($0) }
            }
            .frame(maxWidth: .infinity)
            .card()
        }
    }

    /// 來過的寫幾次，沒來過的寫怎麼來。沒有詳情，不能點。
    private func cell(_ item: WeeklyBidCatch) -> some View {
        VStack(spacing: Gap.item) {
            BidFishArt(id: item.id, shade: item.hasMet ? nil : Theme.disabled)
                .frame(minHeight: Theme.Part.stamp, alignment: .bottom)
            Text(Words.Bid.fishName(item.id))
                .font(Typo.footnote.font)
                .foregroundStyle(item.hasMet ? Theme.primaryText : Theme.secondaryText)
            Text(item.hasMet ? Words.Bid.dexNote(item) : Words.Bid.how(item.fish))
                .font(Typo.caption.font.monospacedDigit())
                .foregroundStyle(Theme.secondaryText)
        }
        .multilineTextAlignment(.center)
        .fixedSize(horizontal: false, vertical: true)
        .frame(maxWidth: .infinity, alignment: .top)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Words.Bid.dexSpoken(item))
        .accessibilityIdentifier("bidDex_\(item.id)")
    }
}
