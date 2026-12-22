import FinanceCore
import SwiftUI

/// 圖鑑（白菜水族館，多米 2026-12-20；2026-12-22 改成晚上放飼料的玩法）：上面一行見過幾種，記帳小魚另開一頁，
/// 下面照缸分三區的格子，一排三條（字放很大時兩條）。還沒來過的是灰色剪影，點一格看牠喜歡什麼。
/// 從水族館頁推進來。版面照成就頁（AchievementsView）。
struct FishDexView: View {
    @Environment(LedgerModel.self) private var model
    @Environment(\.dynamicTypeSize) private var typeSize

    @State private var detail: Fish?

    private var state: AquariumState { model.aquarium }

    private var columns: [GridItem] {
        let count = typeSize.isAccessibilitySize ? 2 : 3
        return Array(repeating: GridItem(.flexible(), spacing: Gap.group, alignment: .top), count: count)
    }

    var body: some View {
        // 今晚的樣子一頁算一次，格子和詳情共用。
        let night: Night = model.tonight
        return ScrollView {
            VStack(alignment: .leading, spacing: Gap.section) {
                summary
                smallFishRow
                ForEach(Fish.Tank.allCases, id: \.self) { tank in
                    section(tank, night: night)
                }
            }
            .padding(Gap.screenMargin)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .background(Theme.background.ignoresSafeArea())
        .navigationTitle(Words.AquariumDex.title)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar(.visible, for: .navigationBar)
        .sheet(item: $detail) { FishDetailView(fish: $0, night: night) }
    }

    /// 見過幾種，下面一句怎麼來。
    private var summary: some View {
        let met: Int = Fish.all.filter { state.hasMet($0) }.count
        return VStack(alignment: .leading, spacing: Gap.item) {
            Text(Words.AquariumDex.total(met))
                .font(Typo.title2.font.monospacedDigit())
                .foregroundStyle(Theme.primaryText)
                .accessibilityAddTraits(.isHeader)
                .accessibilityIdentifier("dexTotal")
            Text(Words.AquariumDex.hint(homeAt: AquariumParams.standard.homeAt))
                .font(Typo.footnote.font)
                .foregroundStyle(Theme.secondaryText)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    /// 記帳小魚 67 種格子多，自己一頁。
    private var smallFishRow: some View {
        NavigationLink {
            SmallFishPage()
        } label: {
            HStack(spacing: Gap.item) {
                Text(Words.SmallFish.title)
                    .font(Typo.headline.font)
                    .foregroundStyle(Theme.primaryText)
                    .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: Gap.item)
                Image(systemName: "chevron.right")
                    .font(Typo.footnote.font)
                    .foregroundStyle(Theme.secondaryText)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .card()
            .contentShape(Rectangle())
        }
        .buttonStyle(.press)
        .accessibilityLabel(Words.SmallFish.title)
        .accessibilityIdentifier("dexSmallFish")
    }

    /// 一種缸：標題、見過幾種，下面一張卡放格子。
    private func section(_ tank: Fish.Tank, night: Night) -> some View {
        let items = Fish.of(tank)
        let met = items.filter { state.hasMet($0) }.count
        return VStack(alignment: .leading, spacing: Gap.item) {
            HStack(alignment: .firstTextBaseline, spacing: Gap.item) {
                Text(Words.AquariumDex.tankTitle(tank))
                    .font(Typo.title3.font)
                    .foregroundStyle(Theme.primaryText)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityAddTraits(.isHeader)
                Spacer(minLength: Gap.item)
                Text(Words.AquariumDex.metScore(met, of: items.count))
                    .font(Typo.footnote.font.monospacedDigit())
                    .foregroundStyle(Theme.secondaryText)
            }
            LazyVGrid(columns: columns, spacing: Gap.cardPad) {
                ForEach(items) { fish in
                    cell(fish, night: night)
                }
            }
            .frame(maxWidth: .infinity)
            .card()
        }
    }

    /// 一格：魚、名字、一行小字（來過幾次、住下來了、線索幾條）。
    private func cell(_ fish: Fish, night: Night) -> some View {
        let look = DexLook(fish, in: state)
        let note: String = self.note(fish, look: look, night: night)
        let hasMet: Bool = look != .unmet
        let spoken: String = Words.AquariumDex.spoken(
            fish, note: note == Words.AquariumDex.notMet ? "" : note, hasMet: hasMet
        )
        return Button {
            detail = fish
        } label: {
            VStack(spacing: Gap.item) {
                DexFishArt(fish: fish, look: look)
                Text(Words.AquariumDex.name(fish))
                    .font(Typo.footnote.font)
                    .foregroundStyle(hasMet ? Theme.primaryText : Theme.secondaryText)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
                Text(note)
                    .font(Typo.caption.font.monospacedDigit())
                    .foregroundStyle(look == .home ? Theme.accentStrong : Theme.secondaryText)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .frame(maxWidth: .infinity, minHeight: Metric.touch, alignment: .top)
            .contentShape(Rectangle())
        }
        .buttonStyle(.press)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(spoken)
        .accessibilityAddTraits(.isButton)
        .accessibilityIdentifier("fish_\(fish.id)")
    }

    private func note(_ fish: Fish, look: DexLook, night: Night) -> String {
        switch look {
        case .home:
            return Words.AquariumDex.livesHere
        case .met:
            return Words.AquariumDex.times(state.times(fish))
        case .unmet:
            // 一條都還沒補的只寫還沒來過，補了才寫幾條。
            let hidden: Int = night.wishes(of: fish).filter { !$0.isOpen }.count
            let known: Int = state.clues[fish.id]?.count ?? 0
            guard hidden > 0, known > 0 else { return Words.AquariumDex.notMet }
            return Words.AquariumDex.clues(min(known, hidden), of: hidden)
        }
    }
}

/// 記帳小魚自己一頁，從圖鑑推進來。
struct SmallFishPage: View {
    var body: some View {
        ScrollView {
            SmallFishSection()
                .padding(Gap.screenMargin)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
        .background(Theme.background.ignoresSafeArea())
        .navigationTitle(Words.SmallFish.title)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar(.visible, for: .navigationBar)
    }
}
