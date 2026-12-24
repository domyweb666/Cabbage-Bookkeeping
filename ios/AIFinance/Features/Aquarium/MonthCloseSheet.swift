import FinanceCore
import SwiftUI
import UIKit

/// 月結（白菜水族館第三段，多米 2026-12-20）：過完的那個月每一缸花了多少、預算多少、有沒有花超過。
/// 按「把這個月的魚放回大海」拿珍珠，視窗留著換成結果，按「好」才收。
/// 看的是目前這本帳的缸；月結全 app 一個月一次。紀錄都不動。
/// 經營水族館開著時（多米 2026-12-23）換一套字，不提魚和缸，拿到的是自選材料。
struct MonthCloseSheet: View {
    @Environment(LedgerModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    /// 哪個月（yyyy-MM）。
    let month: String

    /// 月結拿到幾顆珍珠；經營水族館開著時是幾份自選材料。有了就換成結果畫面。
    @State private var earned: Int?
    @State private var saveFailed = false

    private var isMuseum: Bool { MuseumLayer.isOn }

    private var tanks: [TankStatus] { Tanks.daily(report: model.report(month: month)) }

    var body: some View {
        NavigationStack {
            Group {
                if let earned {
                    result(earned)
                } else {
                    review
                }
            }
            .background(Theme.background.ignoresSafeArea())
            .navigationTitle(Words.AquariumMonth.closeTitle)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    // 結完了就沒有東西可以取消，結果畫面下面有「好」。
                    if earned == nil {
                        Button(Words.cancel) { dismiss() }
                            .accessibilityIdentifier("monthCloseCancel")
                    }
                }
            }
            .alert(Words.Failure.saveTitle, isPresented: $saveFailed) {
                Button(Words.ok, role: .cancel) {}
            } message: {
                Text(Words.AquariumMonth.saveFailed)
            }
        }
        .tint(Theme.accent)
        .presentationDetents([.large])
        .presentationDragIndicator(.visible)
    }

    // MARK: - 回顧

    private var review: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Gap.section) {
                heading
                tankPart
            }
            .padding(.horizontal, Gap.screenMargin)
            .padding(.vertical, Gap.group)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .safeAreaInset(edge: .bottom, spacing: 0) {
            mainButton(isMuseum ? Words.MuseumHome.monthDone : Words.AquariumMonth.release, id: "monthCloseDone", action: release)
        }
    }

    private var heading: some View {
        VStack(alignment: .leading, spacing: Gap.tight) {
            Text(Words.AquariumMonth.over(month))
                .font(Typo.title1.font)
                .foregroundStyle(Theme.primaryText)
                .accessibilityAddTraits(.isHeader)
                .accessibilityIdentifier("monthCloseTitle")
            if model.hasManyLedgers {
                Text(ledgerNote)
                    .font(Typo.subheadline.font)
                    .foregroundStyle(Theme.secondaryText)
            }
        }
        .fixedSize(horizontal: false, vertical: true)
    }

    /// 有好幾本帳的時候，寫下面是哪一本的。
    private var ledgerNote: String {
        let name = model.currentLedger.name
        return isMuseum ? Words.MuseumHome.monthLedger(name) : Words.AquariumMonth.ledger(name)
    }

    private var tankPart: some View {
        VStack(alignment: .leading, spacing: Gap.item) {
            Text(isMuseum ? Words.MuseumHome.monthLines : Words.AquariumMonth.tanks)
                .font(Typo.footnote.font)
                .foregroundStyle(Theme.secondaryText)
                .padding(.horizontal, Gap.tight)
                .accessibilityAddTraits(.isHeader)
            VStack(alignment: .leading, spacing: Gap.cardPad) {
                ForEach(tanks) { tank in
                    MonthTankRow(tank: tank, isMuseum: isMuseum)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .card()
        }
    }

    // MARK: - 結果

    private var resultTitle: String { isMuseum ? Words.MuseumHome.monthResult : Words.AquariumMonth.released }

    /// 拿到的：舊的水族館是珍珠，經營水族館是自選材料。已經拿過就沒有這張卡。
    @ViewBuilder
    private func gain(_ count: Int) -> some View {
        if count > 0 {
            if isMuseum {
                MuseumGainCard(count: count, label: Words.AquariumMonth.earned, id: "museum-month-gain")
            } else {
                PearlGain(pearls: count, label: Words.AquariumMonth.earned, id: "monthClosePearls")
            }
        }
    }

    private func result(_ count: Int) -> some View {
        ScrollView {
            VStack(spacing: Gap.group) {
                VStack(spacing: Gap.item) {
                    Text(resultTitle)
                        .font(Typo.title1.font)
                        .foregroundStyle(Theme.primaryText)
                        .accessibilityAddTraits(.isHeader)
                        .accessibilityIdentifier("monthCloseResultTitle")
                    Text(Words.AquariumMonth.kept(month))
                        .font(Typo.subheadline.font)
                        .foregroundStyle(Theme.secondaryText)
                }
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity)
                .padding(.vertical, Gap.item)
                .card()
                gain(count)
            }
            .padding(.horizontal, Gap.screenMargin)
            .padding(.vertical, Gap.group)
            .frame(maxWidth: .infinity)
        }
        .safeAreaInset(edge: .bottom, spacing: 0) {
            mainButton(Words.ok, id: "monthCloseClose", action: { dismiss() })
        }
    }

    private func mainButton(_ title: String, id: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            ReconcileButtonLabel(title: title)
        }
        .buttonStyle(.press)
        .accessibilityIdentifier(id)
        .padding(.horizontal, Gap.screenMargin)
        .padding(.vertical, Gap.group)
        .background(Theme.background)
    }

    /// 存好才換成結果。震動由 LedgerModel.closeMonth 決定，這裡不另外震。
    private func release() {
        guard let count = model.closeMonth(month) else {
            saveFailed = true
            return
        }
        UIAccessibility.post(notification: .announcement, argument: resultTitle)
        // 減少動態時也只是淡入淡出，換個曲線。
        withAnimation(reduceMotion ? Motion.changeReduced : Motion.change) { earned = count }
    }
}

/// 回顧裡的一缸：名字、花了多少和預算，下面一條水位和有沒有花超過。花超過用淡橘。
private struct MonthTankRow: View {
    let tank: TankStatus
    /// 經營水族館開著：名字不寫「缸」。
    let isMuseum: Bool

    private var isOver: Bool { tank.level == .over }

    var body: some View {
        VStack(alignment: .leading, spacing: Gap.tight) {
            // 字放大到一排放不下時，數字換到名字下面。
            ViewThatFits(in: .horizontal) {
                HStack(alignment: .firstTextBaseline, spacing: Gap.item) {
                    name
                    Spacer(minLength: Gap.item)
                    figure
                }
                VStack(alignment: .leading, spacing: Gap.tight) {
                    name
                    figure
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            if tank.hasBudget {
                BudgetBar(used: tank.spent, budget: tank.budget)
            }
            Text(Words.AquariumMonth.result(tank))
                .font(Typo.footnote.font.monospacedDigit())
                .foregroundStyle(isOver ? Theme.overBudgetText : Theme.secondaryText)
                .fixedSize(horizontal: false, vertical: true)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(isMuseum ? Words.MuseumHome.monthLineSpoken(tank) : Words.AquariumMonth.spoken(tank))
        .accessibilityIdentifier("monthTank_\(tank.category?.name ?? "month")")
    }

    private var name: some View {
        Text(isMuseum ? Words.MuseumHome.monthLine(tank) : Words.AquariumMonth.tankName(tank))
            .font(Typo.body.font)
            .foregroundStyle(Theme.primaryText)
    }

    private var figure: some View {
        Text(Words.AquariumMonth.amounts(tank))
            .font(Typo.body.font.monospacedDigit())
            .foregroundStyle(Theme.primaryText)
    }
}
