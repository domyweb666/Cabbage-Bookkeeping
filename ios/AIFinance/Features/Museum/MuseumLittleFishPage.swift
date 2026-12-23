import FinanceCore
import SwiftUI

/// 記帳小魚 67 種，從圖鑑推進來（草稿 K2）。照分類的分組一組一張卡，一排四格（字放很大時兩格）。
/// 遇到哪幾種、記過幾筆由 SmallFishDex 算好，這裡只讀。
struct MuseumLittleFishPage: View {
    @Environment(LedgerModel.self) private var model
    @Environment(\.dynamicTypeSize) private var typeSize

    @State private var detail: MuseumFish?

    private var dex: SmallFishDex { .shared }

    private var columns: [GridItem] {
        let count: Int = typeSize.isAccessibilitySize
            ? Theme.Part.smallFishColumnsLarge : Theme.Part.smallFishColumns
        return Array(repeating: GridItem(.flexible(), spacing: Gap.item, alignment: .top), count: count)
    }

    /// 分類名用使用者改過的，找不到就用原本的。
    static func categoryName(_ number: Int, book: CategoryBook) -> String {
        guard let category = SmallFishCatalog.category(number: number) else { return "" }
        return book.find(category.id)?.name ?? category.name
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Gap.section) {
                header
                ForEach(SmallFishCatalog.groups) { group in
                    section(group)
                }
            }
            .padding(Gap.screenMargin)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .background(Theme.background.ignoresSafeArea())
        .navigationTitle(Words.SmallFish.title)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar(.visible, for: .navigationBar)
        // 通常主畫面出來時就算好了，這裡再對一次。
        .onAppear { dex.start(model) }
        .sheet(item: $detail) { MuseumDexCard(fish: $0) }
    }

    /// 標題已經在導覽列，這裡只放遇到幾種。
    private var header: some View {
        VStack(alignment: .leading, spacing: Gap.item) {
            Text(Words.SmallFish.score(dex.metCount))
                .font(Typo.title3.font.monospacedDigit())
                .foregroundStyle(Theme.primaryText)
                .accessibilityAddTraits(.isHeader)
                .accessibilityIdentifier("museum-dex-little-score")
            Text(Words.SmallFish.rareScore(dex.rareCount))
                .font(Typo.footnote.font.monospacedDigit())
                .foregroundStyle(Theme.secondaryText)
                .accessibilityIdentifier("museum-dex-little-rare")
            Text(Words.MuseumDex.littleHint())
                .font(Typo.footnote.font)
                .foregroundStyle(Theme.secondaryText)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private func section(_ group: SmallFishCatalog.Group) -> some View {
        let met: Int = group.items.filter { category in
            category.number.map { dex.hasMet($0) } ?? false
        }.count
        return VStack(alignment: .leading, spacing: Gap.item) {
            HStack(alignment: .firstTextBaseline, spacing: Gap.item) {
                Text(group.name)
                    .font(Typo.subheadline.font.weight(.medium))
                    .foregroundStyle(Theme.secondaryText)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityAddTraits(.isHeader)
                Spacer(minLength: Gap.item)
                Text(Words.SmallFish.groupScore(met, of: group.items.count))
                    .font(Typo.footnote.font.monospacedDigit())
                    .foregroundStyle(Theme.secondaryText)
            }
            LazyVGrid(columns: columns, spacing: Gap.cardPad) {
                ForEach(group.items) { category in
                    cell(category)
                }
            }
            .frame(maxWidth: .infinity)
            .card()
        }
    }

    @ViewBuilder
    private func cell(_ category: TxCategory) -> some View {
        if let number = category.number, let id = MuseumFish.littleID(of: category) {
            let met: Bool = dex.hasMet(number)
            let name: String = Words.Museum.fish(id)
            let categoryName: String = Self.categoryName(number, book: model.book)
            let count: Int = dex.count(number)
            let spoken: String = met
                ? Words.SmallFish.spokenMet(
                    name, category: categoryName, count: count, hasRare: dex.hasMetRare(number)
                )
                : Words.SmallFish.spokenUnmet(category: categoryName)
            Button {
                detail = MuseumFish.named(id)
            } label: {
                VStack(spacing: Gap.tight) {
                    MuseumDexTile(name: MuseumArt.fish(id), look: met ? .full : .unmet)
                    MuseumDexCellText(
                        name: met ? name : Words.SmallFish.unknown,
                        note: met ? categoryName : Words.SmallFish.howTo(categoryName),
                        isKnown: met, isStrong: false
                    )
                    if met {
                        // 一格只有七十幾點寬：放不下時字縮一點，不折成兩行。
                        Text(Words.SmallFish.countLine(count))
                            .font(Typo.caption.font.monospacedDigit())
                            .foregroundStyle(Theme.accentStrong)
                            .lineLimit(1)
                            .minimumScaleFactor(Theme.Part.smallFishNoteShrink)
                    }
                }
                .frame(maxWidth: .infinity, minHeight: Metric.touch, alignment: .top)
                .contentShape(Rectangle())
            }
            .buttonStyle(.press)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(spoken)
            .accessibilityAddTraits(.isButton)
            .accessibilityIdentifier("museum-dex-fish-\(id)")
        }
    }
}
