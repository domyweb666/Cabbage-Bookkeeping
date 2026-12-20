import FinanceCore
import SwiftUI
import UIKit

/// 月結（白菜水族館第三段，多米 2026-12-20）：過完的那個月每一缸花了多少、預算多少、有沒有滿出來，
/// 那個月的訪客留下來沒有。按「把這個月的魚放回大海」拿珍珠，視窗留著換成結果，按「好」才收。
/// 看的是目前這本帳的缸；月結全 app 一個月一次。紀錄都不動。
struct MonthCloseSheet: View {
    @Environment(LedgerModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    /// 哪個月（yyyy-MM）。
    let month: String

    /// 月結拿到幾顆珍珠。有了就換成結果畫面。
    @State private var earned: Int?
    @State private var saveFailed = false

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
                if let outcome = model.visitorOutcome(month: month) {
                    MonthVisitorRow(outcome: outcome)
                }
            }
            .padding(.horizontal, Gap.screenMargin)
            .padding(.vertical, Gap.group)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .safeAreaInset(edge: .bottom, spacing: 0) {
            mainButton(Words.AquariumMonth.release, id: "monthCloseDone", action: release)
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
                Text(Words.AquariumMonth.ledger(model.currentLedger.name))
                    .font(Typo.subheadline.font)
                    .foregroundStyle(Theme.secondaryText)
            }
        }
        .fixedSize(horizontal: false, vertical: true)
    }

    private var tankPart: some View {
        VStack(alignment: .leading, spacing: Gap.item) {
            Text(Words.AquariumMonth.tanks)
                .font(Typo.footnote.font)
                .foregroundStyle(Theme.secondaryText)
                .padding(.horizontal, Gap.tight)
                .accessibilityAddTraits(.isHeader)
            VStack(alignment: .leading, spacing: Gap.cardPad) {
                ForEach(tanks) { tank in
                    MonthTankRow(tank: tank)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .card()
        }
    }

    // MARK: - 結果

    private func result(_ pearls: Int) -> some View {
        ScrollView {
            VStack(spacing: Gap.group) {
                VStack(spacing: Gap.item) {
                    Text(Words.AquariumMonth.released)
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
                if pearls > 0 {
                    PearlGain(pearls: pearls, label: Words.AquariumMonth.earned, id: "monthClosePearls")
                }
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
        guard let pearls = model.closeMonth(month) else {
            saveFailed = true
            return
        }
        // 月結只改水族館的進度，AquariumCenter 不會自己發現，叫它再算一次（月結才遇得到的魚）。
        AquariumCenter.shared.check()
        UIAccessibility.post(notification: .announcement, argument: Words.AquariumMonth.released)
        // 減少動態時也只是淡入淡出，換個曲線。
        withAnimation(reduceMotion ? Motion.changeReduced : Motion.change) { earned = pearls }
    }
}

/// 回顧裡的一缸：名字、花了多少和預算，下面一條水位和有沒有滿出來。滿出來用淡橘。
private struct MonthTankRow: View {
    let tank: TankStatus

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
        .accessibilityLabel(Words.AquariumMonth.spoken(tank))
        .accessibilityIdentifier("monthTank_\(tank.category?.name ?? "month")")
    }

    private var name: some View {
        Text(Words.AquariumMonth.tankName(tank))
            .font(Typo.body.font)
            .foregroundStyle(Theme.primaryText)
    }

    private var figure: some View {
        Text(Words.AquariumMonth.amounts(tank))
            .font(Typo.body.font.monospacedDigit())
            .foregroundStyle(Theme.primaryText)
    }
}

/// 那個月的訪客：留下來了，或這次游走了。
private struct MonthVisitorRow: View {
    let outcome: MonthVisitorOutcome

    var body: some View {
        HStack(spacing: Gap.group) {
            VisitorArt(kind: outcome.kind, size: Theme.Part.visitorArtSmall)
            VStack(alignment: .leading, spacing: Gap.tight) {
                Text(Words.AquariumMonth.outcomeTitle(outcome))
                    .font(Typo.headline.font)
                    .foregroundStyle(Theme.primaryText)
                Text(Words.AquariumMonth.outcomeNote(outcome))
                    .font(Typo.subheadline.font)
                    .foregroundStyle(Theme.secondaryText)
            }
            .multilineTextAlignment(.leading)
            .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .card()
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("monthCloseVisitor")
    }
}
