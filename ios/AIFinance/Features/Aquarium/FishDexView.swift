import FinanceCore
import SwiftUI

/// 圖鑑（白菜水族館第二段，多米 2026-12-20）：上面一行手上的飼料，下面照缸分三區的格子，一排三條（字放很大時兩條），
/// 再來是訪客簿，最下面是記帳小魚 67 種（SmallFishViews.swift）。還沒遇到的是灰色剪影，條件全部明寫；遇到了可以用飼料孵化。點一格出詳情，孵化在詳情裡。
/// 從水族館頁推進來。版面照成就頁（AchievementsView）。
struct FishDexView: View {
    @Environment(LedgerModel.self) private var model
    @Environment(\.dynamicTypeSize) private var typeSize

    /// 數到的數字（記了幾天、對了幾次帳）。頁面出現、資料變了才重算，不在每次重畫時算。
    @State private var snapshot = AquariumSnapshot()
    @State private var detail: Fish?

    private var state: AquariumState { model.aquarium }

    private var columns: [GridItem] {
        let count = typeSize.isAccessibilitySize ? 2 : 3
        return Array(repeating: GridItem(.flexible(), spacing: Gap.group, alignment: .top), count: count)
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Gap.section) {
                summary
                ForEach(Fish.Tank.allCases, id: \.self) { tank in
                    section(tank)
                }
                visitors
                // 記帳小魚 67 種放最下面：格子多，放訪客簿上面的話訪客簿要捲很久才看得到。
                SmallFishSection()
            }
            .padding(Gap.screenMargin)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .background(Theme.background.ignoresSafeArea())
        .navigationTitle(Words.AquariumDex.title)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar(.visible, for: .navigationBar)
        .sheet(item: $detail) { FishDetailView(fish: $0, snapshot: snapshot) }
        .onAppear(perform: recount)
        // 停在這一頁時資料會變的情況：過了半夜換日、固定支出到期自動記了一筆。孵化不影響這些數字。
        .onChange(of: model.today) { _, _ in recount() }
        .onChange(of: model.allTransactions.count) { _, _ in recount() }
    }

    /// 手上的飼料，孵化之後數字滾下去；下面一句怎麼拿。
    private var summary: some View {
        VStack(alignment: .leading, spacing: Gap.item) {
            AmountText(text: Words.AquariumDex.feed(state.feed), value: state.feed, font: Typo.title2.font)
                .accessibilityAddTraits(.isHeader)
                .accessibilityIdentifier("dexFeed")
            Text(Words.AquariumDex.feedHint(AquariumParams.standard.feedPerDay))
                .font(Typo.footnote.font)
                .foregroundStyle(Theme.secondaryText)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    /// 一種缸：標題、遇到幾種，下面一張卡放格子。
    private func section(_ tank: Fish.Tank) -> some View {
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
                    cell(fish)
                }
            }
            .frame(maxWidth: .infinity)
            .card()
        }
    }

    /// 一格：魚、名字、一行小字（數到哪、遇到了、可以孵化）。
    private func cell(_ fish: Fish) -> some View {
        let look = DexLook(fish, in: state)
        let canHatch = AquariumRules.hatchProblem(fish, state: state) == nil
        let progress = AquariumRules.progress(of: fish, in: snapshot)
        let spoken = Words.AquariumDex.spoken(
            fish, isMet: look != .unmet, isHatched: look == .hatched, canHatch: canHatch, progress: progress
        )
        return Button {
            detail = fish
        } label: {
            VStack(spacing: Gap.item) {
                DexFishArt(fish: fish, look: look)
                Text(Words.AquariumDex.name(fish))
                    .font(Typo.footnote.font)
                    .foregroundStyle(look == .unmet ? Theme.secondaryText : Theme.primaryText)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
                DexCellNote(fish: fish, look: look, canHatch: canHatch, progress: progress)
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

    /// 最下面的訪客簿。第二段只有標題和一句說明，留下來的訪客第三段畫在 VisitorBook 裡。
    private var visitors: some View {
        VStack(alignment: .leading, spacing: Gap.item) {
            Text(Words.AquariumDex.visitorTitle)
                .font(Typo.title3.font)
                .foregroundStyle(Theme.primaryText)
                .accessibilityAddTraits(.isHeader)
                .accessibilityIdentifier("dexVisitorTitle")
            Text(Words.AquariumDex.visitorHint)
                .font(Typo.footnote.font)
                .foregroundStyle(Theme.secondaryText)
                .fixedSize(horizontal: false, vertical: true)
            VisitorBook()
        }
    }

    /// 把全部帳本的資料數一遍。資料讀不出來時不算，免得把壞掉的數字當真。
    /// 數完順手把剛做到條件的記成遇到（水族館頁進來時通常已經記過，這裡再對一次，圖鑑才不會還是剪影）。
    /// 水族館還沒開始的話 AquariumRules.refresh 什麼都不動。
    private func recount() {
        guard !model.loadFailed else { return }
        let day = model.today
        let counted = AquariumSnapshot(
            transactions: model.allTransactions, budgets: model.allBudgets, fixed: model.allFixed,
            reconciliations: model.allReconciliations, goals: model.allGoals, state: model.aquarium,
            book: model.book, today: day, days: model.days, own: model.myTransactions
        )
        snapshot = counted
        // 沒存成就照舊，下次進來再記；這裡不跳提示。
        _ = model.updateAquarium { next in
            _ = AquariumRules.refresh(&next, snapshot: counted, on: day)
        }
    }
}
