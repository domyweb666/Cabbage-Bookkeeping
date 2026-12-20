import FinanceCore
import SwiftUI

/// 調缸（白菜水族館第二段，多米 2026-12-20）：把預算從一缸移到另一缸，就是真的改這兩類的預算，總預算不變。
/// 示意圖：docs/handoff/boards/V2BaicaiMove.png（顏色、字體照 app 現有的）。
/// 預設從最空的移到最擠的，移一半；兩邊都可以換。拉的時候兩缸的水位和數字當場跟著變，按「移 NT$800 過去」才存。
struct MoveSheet: View {
    @Environment(LedgerModel.self) private var model
    @Environment(\.dismiss) private var dismiss

    /// 選了哪兩缸（TankStatus.id）。還沒選是 nil。
    @State private var fromID: String?
    @State private var toID: String?
    /// 移多少。滑桿要用小數，存的時候換回整數。
    @State private var amount: Double = 0
    @State private var saveFailed = false

    private var tanks: [TankStatus] { AquariumView.movable(model.dailyTanks) }

    private var plan: MovePlan? {
        guard let from = tanks.first(where: { $0.id == fromID }),
              let to = tanks.first(where: { $0.id == toID }),
              from.id != to.id else { return nil }
        return MovePlan(from: from, to: to, amount: Int(amount))
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: Gap.group) {
                    Text(Words.Aquarium.moveIntro)
                        .font(Typo.subheadline.font)
                        .foregroundStyle(Theme.secondaryText)
                        .fixedSize(horizontal: false, vertical: true)
                        .accessibilityIdentifier("moveIntro")
                    if let plan {
                        pair(plan)
                        amountCard(plan)
                    }
                    tip
                }
                .padding(Gap.screenMargin)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .background(Theme.background.ignoresSafeArea())
            .safeAreaInset(edge: .bottom, spacing: 0) { bottomBar }
            .navigationTitle(Words.Aquarium.move)
            .navigationBarTitleDisplayMode(.inline)
            .alert(Words.Failure.saveTitle, isPresented: $saveFailed) {
                Button(Words.ok, role: .cancel) {}
            } message: {
                Text(Words.Failure.saveMessage)
            }
        }
        .tint(Theme.accent)
        .presentationDetents([.large])
        .presentationDragIndicator(.visible)
        .onAppear(perform: pickDefault)
    }

    // MARK: - 兩缸

    private func pair(_ plan: MovePlan) -> some View {
        HStack(alignment: .top, spacing: Gap.item) {
            MoveTankColumn(
                side: Words.Aquarium.moveFrom, tank: plan.from, after: plan.fromAfter, choices: tanks,
                id: "moveFrom", onPick: pickFrom
            )
            Image(systemName: "arrow.right")
                .font(Typo.title2.font)
                .foregroundStyle(Theme.accent)
                .dynamicTypeSize(...DynamicTypeSize.xxLarge)
                .frame(height: Theme.Part.tankTall)
                .accessibilityHidden(true)
            MoveTankColumn(
                side: Words.Aquarium.moveTo, tank: plan.to, after: plan.toAfter, choices: tanks,
                id: "moveTo", onPick: pickTo
            )
        }
    }

    // MARK: - 移多少

    private func amountCard(_ plan: MovePlan) -> some View {
        VStack(alignment: .leading, spacing: Gap.item) {
            ViewThatFits(in: .horizontal) {
                HStack(alignment: .firstTextBaseline) {
                    amountTitle
                    Spacer(minLength: Gap.item)
                    amountFigure(plan.amount)
                }
                VStack(alignment: .leading, spacing: Gap.tight) {
                    amountTitle
                    amountFigure(plan.amount)
                }
            }
            // 上下限一樣的滑桿會當掉：能移的是 0 就不放滑桿。
            if plan.limit > 0 {
                Slider(value: $amount, in: 0...Double(plan.limit), step: Double(Tanks.moveStep))
                    .tint(Theme.accent)
                    .accessibilityLabel(Words.Aquarium.moveAmount)
                    .accessibilityValue(Money.format(plan.amount))
                    .accessibilityIdentifier("moveSlider")
                line(
                    Words.Aquarium.moveResult(
                        to: plan.to, percent: plan.toAfter.fillPercent, from: plan.from, daysLeft: daysLeft
                    ),
                    id: "moveResult"
                )
            } else {
                line(Words.Aquarium.moveNothing, id: "moveNothing")
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .card()
    }

    private var amountTitle: some View {
        Text(Words.Aquarium.moveAmount)
            .font(Typo.body.font)
            .foregroundStyle(Theme.primaryText)
    }

    private func amountFigure(_ value: Int) -> some View {
        Text(Money.format(value))
            .font(Typo.title2.font.monospacedDigit())
            .foregroundStyle(Theme.accentStrong)
            .accessibilityIdentifier("moveAmount")
    }

    private func line(_ text: String, id: String) -> some View {
        Text(text)
            .font(Typo.subheadline.font.monospacedDigit())
            .foregroundStyle(Theme.secondaryText)
            .fixedSize(horizontal: false, vertical: true)
            .accessibilityIdentifier(id)
    }

    /// 這個月還剩幾天，不含今天。
    private var daysLeft: Int {
        model.days.length(ofMonth: model.today) - Days.number(of: model.today)
    }

    private var tip: some View {
        let count = AquariumRules.moves(inMonthOf: model.today, state: model.aquarium)
        return Text(Words.Aquarium.moveTip(count: count))
            .font(Typo.subheadline.font.monospacedDigit())
            .foregroundStyle(Theme.accentStrong)
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(Gap.cardPad)
            .background(Theme.accentSoft, in: RoundedRectangle(cornerRadius: Theme.cardRadius, style: .continuous))
            .accessibilityIdentifier("moveTip")
    }

    // MARK: - 底部

    private var bottomBar: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: Gap.group) {
                cancelButton
                doneButton
            }
            VStack(spacing: Gap.item) {
                doneButton
                cancelButton
            }
        }
        .padding(.horizontal, Gap.screenMargin)
        .padding(.vertical, Gap.group)
        .background(Theme.background)
    }

    private var cancelButton: some View {
        Button {
            dismiss()
        } label: {
            AquariumSideLabel(title: Words.Aquarium.moveCancel)
        }
        .buttonStyle(.press)
        .accessibilityIdentifier("moveCancel")
    }

    private var doneButton: some View {
        let value = plan?.amount ?? 0
        return Button(action: save) {
            ReconcileButtonLabel(title: Words.Aquarium.moveConfirm(value))
        }
        .buttonStyle(.press)
        .disabled(value == 0)
        .accessibilityIdentifier("moveDone")
    }

    // MARK: - 動作

    /// 從最空的、而且有得移的那一缸，移到最擠的那一缸。只做一次。
    private func pickDefault() {
        guard fromID == nil else { return }
        let list = tanks
        guard let to = list.max(by: { $0.fillPercent < $1.fillPercent }) else { return }
        let others = list.filter { $0.id != to.id }
        let free = others.filter { Tanks.moveLimit(from: $0) > 0 }
        let candidates = free.isEmpty ? others : free
        guard let from = candidates.min(by: { $0.fillPercent < $1.fillPercent }) else { return }
        fromID = from.id
        toID = to.id
        resetAmount()
    }

    /// 換來源。選到跟另一邊同一缸就兩邊對調。
    private func pickFrom(_ id: String) {
        guard id != fromID else { return }
        if id == toID { toID = fromID }
        fromID = id
        resetAmount()
    }

    private func pickTo(_ id: String) {
        guard id != toID else { return }
        if id == fromID { fromID = toID }
        toID = id
        resetAmount()
    }

    /// 換了缸就從一半開始，取到百位，至少一格。
    private func resetAmount() {
        guard let from = tanks.first(where: { $0.id == fromID }) else { return }
        let limit = Tanks.moveLimit(from: from)
        let half = limit / 2 / Tanks.moveStep * Tanks.moveStep
        amount = Double(min(limit, max(Tanks.moveStep, half)))
    }

    /// 存好就收掉視窗，震動在 LedgerModel.moveBudget。
    private func save() {
        guard let plan, plan.amount > 0 else { return }
        if model.moveBudget(from: plan.from, to: plan.to, amount: plan.amount) {
            dismiss()
        } else {
            saveFailed = true
        }
    }
}

/// 現在選的這一次調缸：從哪缸到哪缸、移多少、移完兩缸各變怎樣。
struct MovePlan {
    let from: TankStatus
    let to: TankStatus
    /// 最多能移多少。
    let limit: Int
    /// 真的會移多少，不會超過能移的。
    let amount: Int
    let fromAfter: TankStatus
    let toAfter: TankStatus

    init(from: TankStatus, to: TankStatus, amount: Int) {
        let limit = Tanks.moveLimit(from: from)
        let clean = min(limit, max(0, amount))
        let budgets = Tanks.moved(from: from, to: to, amount: clean)
        self.from = from
        self.to = to
        self.limit = limit
        self.amount = clean
        self.fromAfter = Self.changed(from, budget: budgets.from)
        self.toAfter = Self.changed(to, budget: budgets.to)
    }

    /// 同一缸換一個預算，水位跟著變，花的錢和魚不變。
    private static func changed(_ tank: TankStatus, budget: Int) -> TankStatus {
        TankStatus(category: tank.category, budget: budget, spent: tank.spent, entries: tank.entries)
    }
}

/// 調缸的一邊：上面小標，中間缸（畫移完之後的水位），下面缸名（點了換一缸）和預算怎麼變。
private struct MoveTankColumn: View {
    let side: String
    let tank: TankStatus
    let after: TankStatus
    let choices: [TankStatus]
    let id: String
    let onPick: (String) -> Void

    var body: some View {
        VStack(spacing: Gap.item) {
            TankView(status: after, residents: [], decor: [], animated: false)
                .frame(height: Theme.Part.tankTall)
                .accessibilityHidden(true)
            VStack(spacing: 0) {
                Text(side)
                    .font(Typo.footnote.font)
                    .foregroundStyle(Theme.secondaryText)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityHidden(true)
                picker
            }
            Text(Words.Aquarium.moveFigure(tank.budget, after.budget))
                .font(Typo.subheadline.font.monospacedDigit())
                .foregroundStyle(Theme.secondaryText)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityLabel(Words.Aquarium.moveFigureSpoken(tank, after.budget))
                .accessibilityIdentifier(id + "Figure")
        }
        .frame(maxWidth: .infinity)
    }

    private var picker: some View {
        Menu {
            ForEach(choices) { choice in
                Button {
                    onPick(choice.id)
                } label: {
                    if choice.id == tank.id {
                        Label(Words.Aquarium.tankName(choice), systemImage: "checkmark")
                    } else {
                        Text(Words.Aquarium.tankName(choice))
                    }
                }
            }
        } label: {
            HStack(spacing: Gap.tight) {
                Text(Words.Aquarium.tankName(tank))
                    .font(Typo.headline.font)
                    .foregroundStyle(Theme.primaryText)
                    .multilineTextAlignment(.center)
                Image(systemName: "chevron.down")
                    .font(Typo.footnote.font.weight(.semibold))
                    .foregroundStyle(Theme.accent)
            }
            .frame(maxWidth: .infinity, minHeight: Metric.touch)
            .contentShape(Rectangle())
        }
        .accessibilityLabel(Words.Aquarium.movePicked(side, tank))
        .accessibilityIdentifier(id)
    }
}
