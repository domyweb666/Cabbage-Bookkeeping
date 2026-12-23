import FinanceCore
import SwiftUI

/// 點圖鑑一格升起的介紹卡：大的魚、名字、一句介紹、喜歡哪種缸、占幾格、去哪裡買、你有幾條。
/// 記帳小魚也用這張：介紹換成分類名和記過幾筆；還沒遇到的只寫怎麼遇到。
struct MuseumDexCard: View {
    @Environment(LedgerModel.self) private var model
    @Environment(\.dismiss) private var dismiss

    let fish: MuseumFish

    private var dex: SmallFishDex { .shared }

    /// 記帳小魚的分類編號。圖鑑的魚是 nil。
    private var number: Int? {
        fish.source == .met ? Int(fish.id.dropFirst()) : nil
    }

    var body: some View {
        let record: MuseumDexRecord = MuseumDexRecord.all(
            museum: model.museum, aquarium: model.aquarium
        )[fish.id] ?? MuseumDexRecord()
        // 還沒遇到的小魚，名字先不寫出來。館裡已經有的一定遇到過。
        let isHidden: Bool = number.map { !dex.hasMet($0) && record.owned == 0 } ?? false
        return ScrollView {
            VStack(spacing: Gap.group) {
                MuseumDexTile(
                    name: MuseumArt.fish(fish.id), look: isHidden || (number == nil && !record.isMet) ? .unmet : .full,
                    radius: Theme.Part.museumDexLargeRadius
                )
                .frame(maxWidth: Theme.Part.museumDexLarge)
                .padding(.bottom, Gap.item)
                Text(isHidden ? Words.SmallFish.unknown : Words.Museum.fish(fish.id))
                    .font(Typo.title2.font)
                    .foregroundStyle(Theme.primaryText)
                    .accessibilityAddTraits(.isHeader)
                    .accessibilityIdentifier("museum-dex-name")
                if let number {
                    little(number, isHidden: isHidden)
                } else {
                    Text(Words.MuseumDex.intro(fish))
                        .font(Typo.body.font)
                        .foregroundStyle(Theme.secondaryText)
                        .accessibilityIdentifier("museum-dex-intro")
                }
                if !isHidden {
                    facts
                        .padding(.top, Gap.tight)
                    if record.isMet { history(record) }
                }
            }
            .multilineTextAlignment(.center)
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity)
            .padding(.horizontal, Gap.screenMargin)
            .padding(.top, Gap.pageTop)
            .padding(.bottom, Gap.section)
        }
        .background(Theme.background.ignoresSafeArea())
        .safeAreaInset(edge: .bottom, spacing: 0) {
            Button {
                dismiss()
            } label: {
                ReconcileButtonLabel(title: Words.close)
            }
            .buttonStyle(.press)
            .accessibilityIdentifier("museum-dex-close")
            .padding(.horizontal, Gap.screenMargin)
            .padding(.vertical, Gap.group)
            .background(Theme.background)
        }
        .presentationDetents([.large])
        .presentationDragIndicator(.visible)
    }

    /// 記帳小魚的那幾行：哪一類、記過幾筆、遇過稀有色沒有。
    @ViewBuilder
    private func little(_ number: Int, isHidden: Bool) -> some View {
        let category: String = MuseumLittleFishPage.categoryName(number, book: model.book)
        if isHidden {
            Text(Words.SmallFish.spokenUnmet(category: category))
                .font(Typo.body.font)
                .foregroundStyle(Theme.secondaryText)
                .accessibilityIdentifier("museum-dex-intro")
        } else {
            Text(category)
                .font(Typo.body.font)
                .foregroundStyle(Theme.secondaryText)
                .accessibilityIdentifier("museum-dex-intro")
            Text(Words.SmallFish.countLine(dex.count(number)))
                .font(Typo.headline.font.monospacedDigit())
                .foregroundStyle(Theme.accentStrong)
                .accessibilityIdentifier("museum-dex-count")
            if dex.hasMetRare(number) {
                Text(Words.SmallFish.rareMetTag)
                    .font(Typo.footnote.font)
                    .foregroundStyle(Theme.secondaryText)
            }
        }
    }

    private var facts: some View {
        VStack(alignment: .leading, spacing: Gap.item) {
            Text(Words.MuseumDex.likes)
                .font(Typo.footnote.font)
                .foregroundStyle(Theme.secondaryText)
                .accessibilityAddTraits(.isHeader)
            Text(Words.MuseumDex.home(fish.home))
                .font(Typo.headline.font)
                .foregroundStyle(Theme.primaryText)
                .accessibilityIdentifier("museum-dex-home")
            line(Words.MuseumDex.room(fish), id: "museum-dex-room")
            line(Words.MuseumDex.price(fish), id: "museum-dex-price")
        }
        .modifier(DexFactCard())
    }

    /// 你有幾條、在哪裡；舊水族館哪天第一次來、哪天住下來的也留著。
    private func history(_ record: MuseumDexRecord) -> some View {
        VStack(alignment: .leading, spacing: Gap.item) {
            Text(record.note)
                .font(Typo.headline.font.monospacedDigit())
                .foregroundStyle(Theme.accentStrong)
                .accessibilityIdentifier("museum-dex-own")
            if record.owned > 0 {
                line(
                    Words.MuseumDex.whereabouts(inTanks: record.inTanks, stored: record.stored),
                    id: "museum-dex-where"
                )
            }
            if let visit = model.aquarium.visits[fish.id] {
                line(Words.AquariumDex.firstMet(visit.first), id: "museum-dex-first")
            }
            if let day = model.aquarium.settled[fish.id] {
                line(Words.AquariumDex.settledOn(day), id: "museum-dex-settled")
            }
        }
        .modifier(DexFactCard())
    }

    private func line(_ text: String, id: String) -> some View {
        Text(text)
            .font(Typo.subheadline.font.monospacedDigit())
            .foregroundStyle(Theme.secondaryText)
            .accessibilityIdentifier(id)
    }
}

/// 介紹卡裡靠左排的一張小卡。
private struct DexFactCard: ViewModifier {
    func body(content: Content) -> some View {
        content
            .multilineTextAlignment(.leading)
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading)
            .card()
    }
}
