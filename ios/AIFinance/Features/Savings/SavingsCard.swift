import FinanceCore
import SwiftUI

/// 存錢卡（K12）：第一行直接說還差多少，下面一條進度、已經存多少、哪天前多少，再一句「一個月存多少就到」。
/// 存到了或過了那天，第一行換成結果，按鈕換成「再存一次」。還沒開始存錢時是一列「開始存錢」。
/// 分析頁用這張，資料只看目前這本帳；同時存好幾個時這裡只放第一個，全部的在存錢那一頁。
/// 卡片本身在 SavingsGoalCard.swift。
struct SavingsCard: View {
    @Environment(LedgerModel.self) private var model

    @State private var editing: SavingsEditTarget?

    var body: some View {
        Group {
            // 數字跟存錢那一頁的第一張一樣（後面還有別的目標時只寫到存滿）。
            if let first = model.savingsRows.first {
                SavingsGoalCard(row: first)
            } else {
                startRow
            }
        }
        .sheet(item: $editing) { SavingsSheet(goal: $0.goal) }
    }

    private var startRow: some View {
        Button {
            editing = SavingsEditTarget(goal: nil)
        } label: {
            HStack(spacing: Gap.group) {
                VStack(alignment: .leading, spacing: Gap.tight) {
                    Text(Words.Saving.start)
                        .font(Typo.headline.font)
                        .foregroundStyle(Theme.accent)
                    Text(Words.Saving.startHint)
                        .font(Typo.footnote.font)
                        .foregroundStyle(Theme.secondaryText)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: Gap.item)
                Image(systemName: "chevron.right")
                    .font(Typo.footnote.font.weight(.semibold))
                    .foregroundStyle(Theme.tertiaryText)
                    .accessibilityHidden(true)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .card()
            .contentShape(Rectangle())
        }
        .buttonStyle(.row)
        .disabled(model.loadFailed)
        .accessibilityIdentifier("savingsStart")
    }
}

/// 要開的存錢畫面。goal 是 nil 代表開始一個新的。
struct SavingsEditTarget: Identifiable {
    let goal: SavingsGoal?
    /// 開始新的時要換掉哪一個（「再存一次」）。nil 是換掉這本原本進行中的那一個。
    var replacing: SavingsGoal?
    /// 原本的都留著，再加一個（完整版）。
    var adds = false

    var id: String { goal?.id.uuidString ?? (adds ? "add" : "new") }
}

extension Theme.Part {
    /// 存錢那一條右邊、存錢卡上的魚。
    static let savingsFish: CGFloat = 64
    /// 還沒開始存的那一列，矮一點。
    static let savingsFishSmall: CGFloat = 44
}

/// 記帳頁那一條（K11）：哪天前存到多少、還差多少，下面一條細的進度。點了打開存錢那一頁。
/// 水族館開著時改寫「存到就送皇帶魚」，右邊畫那條魚，哪天前存到多少移到進度下面。
struct SavingsBar: View {
    @Environment(LedgerModel.self) private var model

    let progress: SavingsProgress
    let action: () -> Void

    /// 設定頁一關水族館，魚要跟著不見。
    @AppStorage(GameLayer.storageKey) private var aquariumOn = true

    /// 會送哪一條魚。存到了、過了那天就不說。
    private var gift: String? {
        guard MuseumLayer.shows(aquariumOn), !progress.isReached, !progress.isOver(today: model.today) else { return nil }
        return model.savingsGift(for: model.savingsGoal)
    }

    var body: some View {
        let gift = self.gift
        Button(action: action) {
            HStack(spacing: Gap.group) {
                bar(gift)
                if let gift { MuseumFishImage(gift, size: Theme.Part.savingsFish) }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.row)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(
            [SavingsText.spoken(progress, today: model.today), gift.map { Words.LedgerDay.gift($0) }]
                .compactMap { $0 }.joined(separator: "，")
        )
        .accessibilityAddTraits(.isButton)
        .accessibilityIdentifier("savingsBar")
    }

    private func bar(_ gift: String?) -> some View {
        VStack(alignment: .leading, spacing: Gap.item) {
            ViewThatFits(in: .horizontal) {
                HStack(spacing: Gap.item) {
                    title(gift).fixedSize(horizontal: true, vertical: false)
                    Spacer(minLength: Gap.item)
                    amount.fixedSize(horizontal: true, vertical: false)
                }
                VStack(alignment: .leading, spacing: Gap.tight) {
                    title(gift)
                    amount
                }
            }
            ProgressView(value: progress.fraction)
                .tint(Theme.accent)
            if gift != nil {
                Text(SavingsText.barTitle(progress))
                    .font(Typo.footnote.font.monospacedDigit())
                    .foregroundStyle(Theme.secondaryText)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    @ViewBuilder
    private func title(_ gift: String?) -> some View {
        if let gift {
            Text(Words.LedgerDay.gift(gift))
                .font(Typo.subheadline.font.weight(.semibold))
                .foregroundStyle(Theme.primaryText)
                .lineLimit(1)
        } else {
            Label(SavingsText.barTitle(progress), systemImage: "banknote")
                .font(Typo.subheadline.font)
                .foregroundStyle(Theme.secondaryText)
                .lineLimit(1)
        }
    }

    private var amount: some View {
        Text(SavingsText.short(progress, today: model.today))
            .font(Typo.subheadline.font.weight(.semibold).monospacedDigit())
            .foregroundStyle(Theme.primaryText)
            .lineLimit(1)
    }
}

/// 還沒開始存錢時，帳本上的入口。點了打開存錢那一頁。
struct SavingsEntryRow: View {
    @Environment(LedgerModel.self) private var model

    let action: () -> Void

    @AppStorage(GameLayer.storageKey) private var aquariumOn = true

    var body: some View {
        let gift = MuseumLayer.shows(aquariumOn) ? model.savingsGift(for: nil) : nil
        Button(action: action) {
            HStack(spacing: Gap.item) {
                VStack(alignment: .leading, spacing: Gap.tight) {
                    Label(Words.Saving.title, systemImage: "banknote")
                        .foregroundStyle(Theme.primaryText)
                    if let gift {
                        Text(Words.LedgerDay.gift(gift))
                            .font(Typo.footnote.font)
                            .foregroundStyle(Theme.secondaryText)
                    }
                }
                Spacer(minLength: Gap.item)
                if let gift { MuseumFishImage(gift, size: Theme.Part.savingsFishSmall) }
                Image(systemName: "chevron.right")
                    .font(Typo.footnote.font)
                    .foregroundStyle(Theme.accent)
                    .accessibilityHidden(true)
            }
            .font(Typo.subheadline.font)
            .frame(maxWidth: .infinity, alignment: .leading)
            .contentShape(Rectangle())
        }
        .buttonStyle(.row)
        // 存錢那一頁裡的「開始存錢」已經叫 savingsStart，這裡不能同名。
        .accessibilityIdentifier("savingsEntry")
    }
}

/// 存錢那一頁：帳本點那一條到這裡。還沒開始時說怎麼開始。
/// 每個目標一張卡，先開始的在上面；最下面是「再加一筆」（完整版，最多 SavingsBoard.maxGoals 個）。
struct SavingsPage: View {
    @Environment(LedgerModel.self) private var model

    var body: some View {
        let rows = model.savingsRows
        // 買了才寫大概幾月會存到。退款之後卡都留著，這一句收起來。
        let showsArrival = FullVersion.shared.isUnlocked
        return ScrollView {
            VStack(alignment: .leading, spacing: Gap.section) {
                if rows.isEmpty {
                    VStack(alignment: .leading, spacing: Gap.item) {
                        Text(Words.Saving.emptyTitle)
                            .font(Typo.title3.font)
                            .foregroundStyle(Theme.primaryText)
                        Text(Words.Saving.emptyMessage)
                            .font(Typo.subheadline.font)
                            .foregroundStyle(Theme.secondaryText)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    SavingsCard()
                } else {
                    ForEach(Array(rows.enumerated()), id: \.element.id) { position, row in
                        SavingsGoalCard(row: row, position: position, showsArrival: showsArrival)
                    }
                    if rows.count > 1 {
                        Text(Words.SavingMore.order)
                            .font(Typo.footnote.font)
                            .foregroundStyle(Theme.secondaryText)
                            .fixedSize(horizontal: false, vertical: true)
                            .accessibilityIdentifier("savingsOrder")
                    }
                    SavingsAddRow(count: rows.count)
                }
                if model.savingsGift(for: nil) != nil { SavingsGiftsCard() }
            }
            .padding(Gap.screenMargin)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .background(Theme.background.ignoresSafeArea())
        .navigationTitle(Words.Saving.title)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar(.visible, for: .navigationBar)
    }
}

/// 存錢那一頁最下面：存到會送的三種魚，和送了之後去哪裡放。水族館開著才有。
private struct SavingsGiftsCard: View {
    var body: some View {
        VStack(alignment: .leading, spacing: Gap.item) {
            Text(Words.LedgerDay.gifts)
                .font(Typo.headline.font)
                .foregroundStyle(Theme.secondaryText)
                .accessibilityAddTraits(.isHeader)
            VStack(alignment: .leading, spacing: Gap.group) {
                HStack(alignment: .top, spacing: Gap.item) {
                    ForEach(MuseumRules.savingsFish, id: \.self) { fish in
                        VStack(spacing: Gap.tight) {
                            MuseumFishImage(fish, size: Theme.Part.savingsFish)
                            Text(Words.Museum.fish(fish))
                                .font(Typo.footnote.font)
                                .foregroundStyle(Theme.primaryText)
                                .multilineTextAlignment(.center)
                        }
                        .frame(maxWidth: .infinity)
                    }
                }
                Text(Words.LedgerDay.giftsNote)
                    .font(Typo.subheadline.font)
                    .foregroundStyle(Theme.primaryText)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .card()
        }
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("savingsGifts")
    }
}
