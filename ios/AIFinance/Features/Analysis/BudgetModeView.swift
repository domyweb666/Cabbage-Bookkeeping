import Charts
import FinanceCore
import SwiftUI
import VeggieKit

/// 預算頁的內容（以前是分析頁的看法「還能花」，畫布 K2）：還能花當主角，下面每天一根長條、
/// 分類預算、固定支出、存錢。沒訂預算時主角改用一句話的結論。數字都從 report 來，跟主畫面、小工具上的一樣。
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
            if let answer = AnalysisText.dailyAnswer(daily) {
                dailyCard(daily, answer: answer)
            }
            // 當月分類預算（多米 2026-12-10）。
            CategoryBudgetCard(month: report.month)
            fixedRow
            SavingsCard()
        }
        .sheet(item: $whatIfTarget) { WhatIfSheet(base: $0.base) }
    }

    // MARK: - 主角

    private func budgetHero(_ status: BudgetStatus) -> some View {
        VStack(alignment: .leading, spacing: Gap.group) {
            VStack(alignment: .leading, spacing: Gap.tight) {
                AnalysisCardTitle(AnalysisText.homeBudgetLabel(status))
                AmountText(
                    text: Money.format(AnalysisText.homeBudgetAmount(status)),
                    value: AnalysisText.homeBudgetAmount(status),
                    color: Theme.accentStrong,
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
            AnalysisSmall(AnalysisText.budgetDetail(status)).accessibilityIdentifier("budgetDetail")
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
    private func actions(_ budgetTitle: String) -> some View {
        VStack(spacing: 0) {
            budgetButton(budgetTitle)
            if model.whatIf != nil {
                RowDivider()
                whatIfButton
            }
        }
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

    // MARK: - 固定支出

    /// 每月、每年固定要付的。訂預算時會先留給它們，所以放在預算頁。
    private var fixedRow: some View {
        NavigationLink {
            FixedListView()
        } label: {
            VeggieRow(icon: "calendar.badge.clock", title: Words.Fixed.title, accessory: .push)
        }
        .buttonStyle(.row)
        .card()
        .accessibilityIdentifier("budgetFixedRow")
    }
}

/// 側邊選單裡的「預算」那一頁：這個月的還能花、分類預算、固定支出、存錢。
struct BudgetPage: View {
    @Environment(LedgerModel.self) private var model
    @State private var showBudget = false
    @State private var path: [CategoryPick] = []

    var body: some View {
        NavigationStack(path: $path) {
            let report = model.report(month: model.days.monthStart(of: model.today))
            DomyPage(background: Theme.background, bottomInset: Theme.pageBottom) {
                if model.loadFailed {
                    EmptyMessage(title: Words.Failure.loadTitle, message: Words.Failure.loadMessage)
                } else {
                    BudgetModeView(report: report, onBudget: { showBudget = true }, onPick: { path.append($0) })
                }
            }
            .safeAreaInset(edge: .top, spacing: 0) { PageTopBar(Words.Menu.budget) }
            .toolbar(.hidden, for: .navigationBar)
            .safeAreaInset(edge: .bottom) {
                ToastSlot().padding(.horizontal, Gap.screenMargin).padding(.bottom, Gap.group)
            }
            .navigationDestination(for: CategoryPick.self) { CategoryDetailView(pick: $0) }
            .sheet(isPresented: $showBudget) { BudgetSheet() }
        }
        .onAppear { model.refreshToday() }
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
            AxisMarks(values: axisLabels) { _ in
                AxisValueLabel()
            }
        }
        .chartYAxis(.hidden)
        .frame(height: BarSize.height)
        .accessibilityIdentifier("dailyBars")
    }
}
