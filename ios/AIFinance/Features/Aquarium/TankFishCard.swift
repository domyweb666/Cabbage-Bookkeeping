import FinanceCore
import SwiftUI

// 缸內頁點一條魚，缸下面出現的資訊卡（多米 2026-12-22）。
// 記帳小魚：魚的圖、魚名（稀有色的旁邊多一個小標）、分類、日期、多大、金額、備註。孵出來的魚：圖、名字、圖鑑那句介紹。
// 放在缸的下面，不蓋住缸；不用系統的視窗，缸一直看得到。

/// 資訊卡要寫哪一條魚。
enum TankFishInfo {
    /// 一條記帳小魚：那一筆帳和它的分類。
    case entry(Txn, TxCategory)
    /// 孵出來的魚。
    case resident(Fish)
}

struct TankFishCard: View {
    @Environment(LedgerModel.self) private var model

    let info: TankFishInfo
    let onClose: () -> Void

    var body: some View {
        HStack(alignment: .top, spacing: Gap.item) {
            HStack(alignment: .top, spacing: Gap.group) {
                art
                words
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(spoken)
            .accessibilityIdentifier("tankFishCard")
            closeButton
        }
        .card()
    }

    // MARK: - 圖

    @ViewBuilder private var art: some View {
        switch info {
        case .entry(let row, let category):
            entryArt(category, isRare: SmallFishRules.isRare(row))
        case .resident(let fish):
            residentArt(fish)
        }
    }

    private var artShape: RoundedRectangle {
        RoundedRectangle(cornerRadius: Theme.badgeRadius, style: .continuous)
    }

    /// 記帳小魚：頭朝右的那一格，墊一塊水的顏色。沒有像素圖就放分類的色塊。
    /// 稀有色的用稀有色那張圖（Assets 裡還沒有就用一般的）。
    @ViewBuilder
    private func entryArt(_ category: TxCategory, isRare: Bool) -> some View {
        let own: String? = entrySheet(category, isRare: isRare)
        let sheet: String = own ?? AquariumArtMode.smallSheet
        if let frames = PixelSheet.frames(sheet, cell: Theme.Part.pixelCellSmall) {
            PixelFrame(image: frames[0][0], size: Theme.Part.tankCardSmallFish)
                .colorMultiply(own == nil ? Theme.tint(category.tint) : Color.white)
                .frame(width: Theme.Part.tankCardArt, height: Theme.Part.tankCardArt)
                .background(Theme.tankWater, in: artShape)
                .accessibilityHidden(true)
        } else {
            CategoryIcon(category: category)
                .frame(width: Theme.Part.tankCardArt, height: Theme.Part.tankCardArt)
        }
    }

    /// 這一條記帳小魚自己的轉身圖。沒有就回 nil，用共用的小魚。
    private func entrySheet(_ category: TxCategory, isRare: Bool) -> String? {
        guard let plain = AquariumArtMode.species(of: category) else { return nil }
        guard isRare, let rare = AquariumArtMode.rareSheet(of: plain) else { return plain }
        return rare
    }

    /// 孵出來的魚：有轉身圖用轉身圖，沒有就用圖鑑那張。
    @ViewBuilder
    private func residentArt(_ fish: Fish) -> some View {
        if let frames = PixelSheet.frames(AquariumArtMode.sheet(of: fish), cell: Theme.Part.pixelCell) {
            PixelFrame(image: frames[0][0], size: Theme.Part.tankCardArt)
                .background(Theme.tankWater, in: artShape)
                .accessibilityHidden(true)
        } else {
            FishArt(fish: fish, size: Theme.Part.tankCardArt)
                .background(Theme.tankWater, in: artShape)
                .accessibilityHidden(true)
        }
    }

    // MARK: - 字

    @ViewBuilder private var words: some View {
        switch info {
        case .entry(let row, let category):
            entryWords(row, category)
        case .resident(let fish):
            residentWords(fish)
        }
    }

    private func entryWords(_ row: Txn, _ category: TxCategory) -> some View {
        let name: String? = Words.Aquarium.fishName(category)
        let day: String = model.title(for: row.occurredOn)
        let isRare: Bool = SmallFishRules.isRare(row)
        let size: String = sizeLine(category)
        return VStack(alignment: .leading, spacing: Gap.tight) {
            if name != nil || isRare {
                HStack(alignment: .center, spacing: Gap.item) {
                    if let name {
                        Text(name)
                            .font(Typo.headline.font)
                            .foregroundStyle(Theme.primaryText)
                    }
                    if isRare { SmallFishRareBadge() }
                }
            }
            Text("\(category.name) · \(day)")
                .font(Typo.footnote.font)
                .foregroundStyle(Theme.secondaryText)
            if !size.isEmpty {
                Text(size)
                    .font(Typo.footnote.font)
                    .foregroundStyle(Theme.secondaryText)
            }
            AmountText(text: Money.format(row.amount), font: Typo.headline.font)
            if !row.note.isEmpty {
                Text(row.note)
                    .font(Typo.subheadline.font)
                    .foregroundStyle(Theme.primaryText)
            }
        }
        .multilineTextAlignment(.leading)
        .fixedSize(horizontal: false, vertical: true)
    }

    private func residentWords(_ fish: Fish) -> some View {
        VStack(alignment: .leading, spacing: Gap.tight) {
            Text(Words.AquariumDex.name(fish))
                .font(Typo.headline.font)
                .foregroundStyle(Theme.primaryText)
            Text(Words.AquariumDex.intro(fish))
                .font(Typo.subheadline.font)
                .foregroundStyle(Theme.secondaryText)
        }
        .multilineTextAlignment(.leading)
        .fixedSize(horizontal: false, vertical: true)
    }

    /// 這一類的魚現在多大、離下一階差幾筆（「中．再 12 筆長大」）。自己加的分類不會長大，回空的。
    private func sizeLine(_ category: TxCategory) -> String {
        guard let number = category.number, Words.SmallFish.name(number: number) != nil else { return "" }
        return Words.SmallFish.sizeLine(SmallFishDex.shared.count(number))
    }

    private var spoken: String {
        switch info {
        case .entry(let row, let category):
            return Words.Aquarium.fishSpoken(
                category: category, amount: row.amount, day: model.title(for: row.occurredOn), note: row.note,
                isRare: SmallFishRules.isRare(row), size: sizeLine(category)
            )
        case .resident(let fish):
            return Words.Aquarium.residentSpoken(fish)
        }
    }

    // MARK: - 關閉

    private var closeButton: some View {
        Button(action: onClose) {
            Image(systemName: "xmark")
                .font(Typo.subheadline.font.weight(.semibold))
                .foregroundStyle(Theme.secondaryText)
                .frame(width: Metric.touch, height: Metric.touch)
                .contentShape(Rectangle())
        }
        .buttonStyle(.press)
        .accessibilityLabel(Words.close)
        .accessibilityIdentifier("tankFishCardClose")
    }
}
