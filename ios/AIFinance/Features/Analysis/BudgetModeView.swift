import Charts
import FinanceCore
import SwiftUI

/// 看法「還能花」（畫布 K2）：還能花當主角，下面每天一根長條，分類收成一行。
/// 沒訂預算時主角改用一句話的結論。數字都從 report 來，跟記帳頁、小工具上的一樣。
struct BudgetModeView: View {
    @Environment(LedgerModel.self) private var model

    let report: MonthReport
    let onBudget: () -> Void
    let onPick: (CategoryPick) -> Void

    /// 要開的「如果少花一點」。
    @State private var whatIfTarget: WhatIfTarget?

    var body: some View {
        let daily = Analysis.daily(
            month: report.month, today: model.today, transactions: model.transactions, days: model.days
        )
        VStack(alignment: .leading, spacing: Gap.section) {
            if let status = report.budget {
                budgetHero(status)
            } else {
                sentenceHero
            }
            // 有訂分類預算才有這張卡（多米 2026-12-15）。看以前的月份照那個月的數字，但不能改。
            if !report.categoryBudgets.isEmpty {
                CategoryBudgetCard(
                    items: report.categoryBudgets,
                    canEdit: report.isCurrent,
                    onPick: { onPick(CategoryPick(month: report.month, categoryId: $0.id)) },
                    onEdit: onBudget
                )
            }
            if let answer = AnalysisText.dailyAnswer(daily) {
                dailyCard(daily, answer: answer)
            }
            categoryLine
        }
        .sheet(item: $whatIfTarget) { WhatIfSheet(base: $0.base) }
    }

    // MARK: - 主角

    private func budgetHero(_ status: BudgetStatus) -> some View {
        VStack(alignment: .leading, spacing: Gap.group) {
            VStack(alignment: .leading, spacing: Gap.tight) {
                AnalysisCardTitle(AnalysisText.homeBudgetLabel(status))
                // 超出時大字是超出多少（多米 2026-12-15）；顏色 2026-12-20 從警示紅改成淡橘，跟明細頁總額卡一致。
                AmountText(
                    text: Money.format(AnalysisText.homeBudgetAmount(status)),
                    value: AnalysisText.homeBudgetAmount(status),
                    color: status.isOver ? Theme.overBudgetText : Theme.accentStrong,
                    font: Typo.largeTitle.font
                )
                .accessibilityIdentifier("budgetHero")
                Text(AnalysisText.budgetDays(status))
                    .font(Typo.title3.font)
                    .foregroundStyle(Theme.primaryText)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityIdentifier("budgetDays")
            }
            // 實心是記了的，空心是先留給固定支出的，整條是預算。
            CompareBar(
                value: status.spent, extra: status.reserved, usual: nil,
                scale: max(status.budget, status.spent + status.reserved)
            )
            .accessibilityHidden(true)
            AnalysisSmall(AnalysisText.budgetDetail(status))
            if let text = AnalysisText.yearlyPaid(status) { AnalysisSmall(text) }
            if report.isCurrent { actions(Words.AnalysisModes.changeBudget) }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .card()
    }

    private var sentenceHero: some View {
        VStack(alignment: .leading, spacing: Gap.group) {
            VStack(alignment: .leading, spacing: Gap.item) {
                Text(AnalysisText.headline(report))
                    .font(Typo.title2.font)
                    .foregroundStyle(Theme.primaryText)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityAddTraits(.isHeader)
                    .accessibilityIdentifier("budgetHero")
                if let detail = AnalysisText.headlineDetail(report) {
                    Text(detail)
                        .font(Typo.subheadline.font)
                        .foregroundStyle(Theme.secondaryText)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            if report.isCurrent { actions(Words.Analysis.setBudget) }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .card()
    }

    private func budgetButton(_ title: String) -> some View {
        Button(action: onBudget) {
            HStack(spacing: Gap.item) {
                Text(title).font(Typo.subheadline.font)
                Spacer(minLength: 0)
                Image(systemName: "chevron.right").font(Typo.footnote.font)
            }
            .foregroundStyle(Theme.accent)
            .frame(minHeight: Metric.touch)
            .contentShape(Rectangle())
        }
        .buttonStyle(.row)
        .accessibilityIdentifier("budgetButton")
    }

    /// 預算那一列，下面隔一條線接「如果少花一點」。這個月以前沒有記滿一個月就沒有第二列。
    /// 有紀錄但還沒訂分類預算時，最下面多一列引導，點了一樣開預算視窗；不為了這個多放一張空卡。
    private func actions(_ budgetTitle: String) -> some View {
        VStack(spacing: 0) {
            budgetButton(budgetTitle)
            if model.whatIf != nil {
                RowDivider()
                whatIfButton
            }
            if report.categoryBudgets.isEmpty, report.expenseCount > 0 {
                RowDivider()
                perCategoryButton
            }
        }
    }

    private var perCategoryButton: some View {
        Button(action: onBudget) {
            HStack(spacing: Gap.item) {
                Text(Words.Budget.perCategory).font(Typo.subheadline.font)
                Spacer(minLength: 0)
                Image(systemName: "chevron.right").font(Typo.footnote.font)
            }
            .foregroundStyle(Theme.accent)
            .frame(minHeight: Metric.touch)
            .contentShape(Rectangle())
        }
        .buttonStyle(.row)
        .accessibilityIdentifier("categoryBudgetHint")
    }

    /// 樣子跟上面那一列一樣。點下去那一刻才算，開著的時候數字不跟著變。
    private var whatIfButton: some View {
        Button {
            if let base = model.whatIf { whatIfTarget = WhatIfTarget(base: base) }
        } label: {
            HStack(spacing: Gap.item) {
                Text(Words.WhatIf.title).font(Typo.subheadline.font)
                Spacer(minLength: 0)
                Image(systemName: "chevron.right").font(Typo.footnote.font)
            }
            .foregroundStyle(Theme.accent)
            .frame(minHeight: Metric.touch)
            .contentShape(Rectangle())
        }
        .buttonStyle(.row)
        .accessibilityIdentifier("whatIfEntry")
    }

    // MARK: - 每天

    private func dailyCard(_ daily: DailySpending, answer: String) -> some View {
        VStack(alignment: .leading, spacing: Gap.group) {
            AnalysisCardTitle(AnalysisText.dailyTitle)
            AnalysisAnswer(answer, id: "dailyAnswer")
            DailyBars(daily: daily)
            if let text = AnalysisText.dailyHidden(daily.hidden) { AnalysisSmall(text) }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .card()
    }

    // MARK: - 分類收成一行

    @ViewBuilder
    private var categoryLine: some View {
        // 有觀察就去觀察的那一類，跟那一句講的一樣。
        if let text = AnalysisText.categoryAnswer(report),
           let target = report.observation?.category.id ?? report.categories.first?.id {
            VStack(alignment: .leading, spacing: Gap.tight) {
                AnalysisCardTitle(AnalysisText.categoryTitle)
                AnalysisLinkRow(text: text) {
                    onPick(CategoryPick(month: report.month, categoryId: target))
                }
                .accessibilityIdentifier("categoryOneLine")
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .card()
        }
    }
}

/// 圖上的尺寸，只有這個檔用。
private enum BarSize {
    static let height: CGFloat = 110
    static let corner: CGFloat = 3
}

/// 每天一根，固定支出不畫。還沒到的日子留空，看得出這個月還剩多少天。
struct DailyBars: View {
    let daily: DailySpending

    private var axisLabels: [String] {
        guard let first = daily.days.first, let last = daily.days.last else { return [] }
        let middle = daily.days[(daily.days.count - 1) / 2]
        return [first, middle, last].map { Days.slash($0.day) }
    }

    var body: some View {
        Chart(daily.days) { item in
            BarMark(
                x: .value("日", Days.slash(item.day)),
                y: .value("金額", item.amount)
            )
            .foregroundStyle(Theme.primaryText)
            .cornerRadius(BarSize.corner)
            .accessibilityLabel(Days.slash(item.day))
            .accessibilityValue(Words.AnalysisModes.day(item))
        }
        .chartXAxis {
            // 一根的位子放不下日期，預設會縮成「…」。頭尾往內靠，不切到。
            AxisMarks(values: axisLabels) { mark in
                AxisValueLabel(
                    anchor: mark.index == 0 ? .topLeading : mark.index == mark.count - 1 ? .topTrailing : .top,
                    collisionResolution: .disabled
                ) {
                    if let day = mark.as(String.self) { Text(day).fixedSize() }
                }
            }
        }
        .chartYAxis(.hidden)
        .frame(height: BarSize.height)
        .accessibilityIdentifier("dailyBars")
    }
}
