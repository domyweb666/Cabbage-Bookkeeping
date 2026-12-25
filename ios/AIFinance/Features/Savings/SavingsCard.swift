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

/// 記帳頁那一條（K11）：哪天前存到多少、還差多少，下面一條細的進度。點了打開存錢那一頁。
struct SavingsBar: View {
    @Environment(LedgerModel.self) private var model

    let progress: SavingsProgress
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            VStack(alignment: .leading, spacing: Gap.item) {
                ViewThatFits(in: .horizontal) {
                    HStack(spacing: Gap.item) {
                        title
                        Spacer(minLength: Gap.item)
                        amount
                    }
                    VStack(alignment: .leading, spacing: Gap.tight) {
                        title
                        amount
                    }
                }
                ProgressView(value: progress.fraction)
                    .tint(Theme.primaryText)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .contentShape(Rectangle())
        }
        .buttonStyle(.row)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(SavingsText.spoken(progress, today: model.today))
        .accessibilityAddTraits(.isButton)
        .accessibilityIdentifier("savingsBar")
    }

    private var title: some View {
        Label(SavingsText.barTitle(progress), systemImage: "banknote")
            .font(Typo.subheadline.font)
            .foregroundStyle(Theme.secondaryText)
            .lineLimit(1)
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
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: Gap.item) {
                Label(Words.Saving.title, systemImage: "banknote")
                    .foregroundStyle(Theme.primaryText)
                Spacer(minLength: Gap.item)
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
