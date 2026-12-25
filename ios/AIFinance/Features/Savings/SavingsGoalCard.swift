import FinanceCore
import SwiftUI

/// 一個存錢目標的卡（K12）：第一行直接說還差多少，下面一條進度、已經存多少、哪天前多少，再一句「一個月存多少就到」。
/// 存到了或過了那天，第一行換成結果，按鈕換成「再存一次」。
/// 同時存好幾個時每個目標一張（完整版）；完整版多一句「照最近的速度，大概幾月會存到」。
struct SavingsGoalCard: View {
    @Environment(LedgerModel.self) private var model

    let row: SavingsRow
    /// 第幾張，0 是第一張。第一張的識別字照舊，之後的後面接 -2、-3。
    var position = 0
    /// 要不要寫大概幾月會存到。
    var showsArrival = false

    @State private var editing: SavingsEditTarget?

    private var goal: SavingsGoal { row.goal }
    private var progress: SavingsProgress { row.progress }
    private var suffix: String { position == 0 ? "" : "-\(position + 1)" }

    var body: some View {
        let today = model.today
        let finished = progress.isReached || progress.isOver(today: today)
        return VStack(alignment: .leading, spacing: Gap.group) {
            HStack(spacing: Gap.group) {
                heading
                // 魚照存到的先後送，所以只有第一張說送哪一條。
                if position == 0, !finished, let fish = model.savingsGift(for: goal) {
                    MuseumFishImage(fish, size: Theme.Part.savingsFish)
                }
            }
            if progress.hasIncome {
                VStack(alignment: .leading, spacing: Gap.item) {
                    ProgressView(value: progress.fraction)
                        .tint(Theme.primaryText)
                        .accessibilityHidden(true)
                    ViewThatFits(in: .horizontal) {
                        HStack {
                            caption(SavingsText.saved(progress))
                            Spacer(minLength: Gap.group)
                            caption(SavingsText.deadline(progress))
                        }
                        VStack(alignment: .leading, spacing: Gap.tight) {
                            caption(SavingsText.saved(progress))
                            caption(SavingsText.deadline(progress))
                        }
                    }
                }
            } else {
                caption(SavingsText.deadline(progress))
            }
            if let plan = SavingsText.plan(progress, today: today) {
                Text(plan)
                    .font(Typo.subheadline.font)
                    .foregroundStyle(Theme.primaryText)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityIdentifier("savingsPlan" + suffix)
            }
            if showsArrival, let month = row.arrival {
                Text(SavingsBoardText.arrival(month, today: today))
                    .font(Typo.footnote.font)
                    .foregroundStyle(Theme.secondaryText)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityIdentifier("savingsArrival" + suffix)
            }
            RowDivider()
            Button {
                editing = finished ? SavingsEditTarget(goal: nil, replacing: goal) : SavingsEditTarget(goal: goal)
            } label: {
                HStack {
                    Text(finished ? Words.Saving.again : Words.Saving.edit)
                    Spacer(minLength: Gap.item)
                    Image(systemName: "chevron.right")
                        .font(Typo.footnote.font.weight(.semibold))
                        .accessibilityHidden(true)
                }
                .font(Typo.subheadline.font)
                .foregroundStyle(Theme.accent)
                .frame(minHeight: Metric.touch)
                .contentShape(Rectangle())
            }
            .buttonStyle(.row)
            .disabled(model.loadFailed)
            .accessibilityIdentifier((finished ? "savingsAgain" : "savingsEdit") + suffix)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .card()
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("savingsCard" + suffix)
        .sheet(item: $editing) { SavingsSheet(goal: $0.goal, replacing: $0.replacing) }
    }

    private var heading: some View {
        VStack(alignment: .leading, spacing: Gap.tight) {
            Text(goal.name.isEmpty ? Words.Saving.title : "\(Words.Saving.title)・\(goal.name)")
                .font(Typo.subheadline.font)
                .foregroundStyle(Theme.secondaryText)
            Text(SavingsText.headline(progress, today: model.today))
                .font(Typo.headline.font)
                .foregroundStyle(Theme.primaryText)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityIdentifier("savingsHeadline" + suffix)
            if position == 0, !progress.isReached, !progress.isOver(today: model.today),
               let fish = model.savingsGift(for: goal) {
                Text(Words.LedgerDay.gift(fish))
                    .font(Typo.footnote.font)
                    .foregroundStyle(Theme.secondaryText)
                    .accessibilityIdentifier("savingsGift")
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func caption(_ text: String) -> some View {
        Text(text)
            .font(Typo.footnote.font.monospacedDigit())
            .foregroundStyle(Theme.secondaryText)
    }
}

/// 存錢頁最下面的「再加一筆」。沒買完整版先開付費頁，買好接著開新增那一頁。
/// 已經存到上限就換成一句話，不放按鈕。
struct SavingsAddRow: View {
    @Environment(LedgerModel.self) private var model

    /// 現在同時存幾個。
    let count: Int

    @State private var gate = FullGate()
    @State private var adding: SavingsEditTarget?

    var body: some View {
        Group {
            if count >= SavingsBoard.maxGoals {
                Text(Words.SavingMore.limit(SavingsBoard.maxGoals))
                    .font(Typo.footnote.font)
                    .foregroundStyle(Theme.secondaryText)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityIdentifier("savingsAddLimit")
            } else {
                button
            }
        }
        .sheet(item: $adding) { _ in SavingsSheet(goal: nil, adds: true) }
    }

    private var button: some View {
        Button {
            gate.run { adding = SavingsEditTarget(goal: nil, adds: true) }
        } label: {
            HStack(spacing: Gap.group) {
                VStack(alignment: .leading, spacing: Gap.tight) {
                    Text(Words.SavingMore.add)
                        .font(Typo.headline.font)
                        .foregroundStyle(Theme.accent)
                    Text(Words.SavingMore.addHint)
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
        .accessibilityIdentifier("savingsAdd")
        .fullVersionGate($gate, reason: Words.SavingMore.needsFull)
    }
}
