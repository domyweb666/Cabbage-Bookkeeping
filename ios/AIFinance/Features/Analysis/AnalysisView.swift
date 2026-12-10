import FinanceCore
import SwiftUI

/// 分析頁。多米 2026-12-10 說太亂看不懂，收成四塊：月份、一句話、一張圖、分類預算。
/// 圖可以切長條、圓餅、月曆（AnalysisMode），選了記住。還能花搬到主畫面和預算頁。
/// 題目、算法、句子分別在 .analytics/01、05、06-08。
struct AnalysisView: View {
    @Environment(LedgerModel.self) private var model

    @AppStorage(AnalysisMode.storageKey) private var mode = AnalysisMode.standard

    init() {
        _ = AnalysisMode.forgetWhenTesting
    }

    /// nil 代表這個月。
    @State private var pickedMonth: String?
    @State private var path: [CategoryPick] = []
    @State private var estimating: EstimateTarget?

    private var thisMonth: String { model.days.monthStart(of: model.today) }
    private var month: String { pickedMonth ?? thisMonth }

    var body: some View {
        NavigationStack(path: $path) {
            let report = model.report(month: month)
            DomyPage(background: Theme.background, bottomInset: Theme.pageBottom) {
                if model.loadFailed {
                    EmptyMessage(title: Words.Failure.loadTitle, message: Words.Failure.loadMessage)
                } else {
                    monthSwitcher
                    summary(report)
                    modePicker
                    switch mode {
                    case .bar:
                        BarModeView(report: report, onPick: { path.append($0) })
                    case .pie:
                        PieModeView(report: report, onPick: { path.append($0) })
                    case .calendar:
                        CalendarModeView(report: report)
                    }
                    // 當月分類預算（多米 2026-12-10）。沒訂就不放，要訂去預算頁或長按主畫面。
                    CategoryBudgetCard(month: report.month, showsWhenEmpty: false)
                }
            }
            .safeAreaInset(edge: .top, spacing: 0) { PageTopBar(Words.Analysis.title) }
            .toolbar(.hidden, for: .navigationBar)
            .safeAreaInset(edge: .bottom) {
                VStack(spacing: Gap.group) {
                    ToastSlot().padding(.horizontal, Gap.screenMargin)
                    // 推進某一類的明細時不放，只放在分析頁本身。
                    if path.isEmpty { AdSlot() }
                }
                .padding(.bottom, Gap.group)
            }
            .navigationDestination(for: CategoryPick.self) { CategoryDetailView(pick: $0) }
            .sheet(item: $estimating) { EstimateSheet(range: $0.range) }
        }
        .onAppear { model.refreshToday() }
    }

    // MARK: - 看法

    private var modePicker: some View {
        Picker(Words.AnalysisModes.picker, selection: $mode) {
            ForEach(AnalysisMode.allCases) { Text($0.title).tag($0) }
        }
        .pickerStyle(.segmented)
        .accessibilityIdentifier("analysisMode")
    }

    // MARK: - 月份

    private var monthSwitcher: some View {
        HStack {
            Button {
                pick(model.days.adding(months: -1, toMonthOf: month))
            } label: {
                monthArrow("chevron.left", enabled: true)
            }
            .buttonStyle(.press)
            .accessibilityLabel(Words.Analysis.previousMonth)
            .accessibilityIdentifier("previousMonth")

            Spacer()
            Text(model.days.monthTitle(of: month))
                .font(Typo.headline.font)
                .foregroundStyle(Theme.primaryText)
                .accessibilityIdentifier("monthTitle")
            Spacer()

            Button {
                pick(model.days.adding(months: 1, toMonthOf: month))
            } label: {
                monthArrow("chevron.right", enabled: month < thisMonth)
            }
            .buttonStyle(.press)
            .disabled(month >= thisMonth)
            .accessibilityLabel(Words.Analysis.nextMonth)
            .accessibilityIdentifier("nextMonth")
        }
    }

    private func monthArrow(_ name: String, enabled: Bool) -> some View {
        Image(systemName: name)
            .font(Typo.headline.font)
            .foregroundStyle(enabled ? Theme.accent : Theme.disabledText)
            .frame(width: Metric.touch, height: Metric.touch)
            .contentShape(Rectangle())
    }

    private func pick(_ target: String) {
        pickedMonth = target >= thisMonth ? nil : target
    }

    // MARK: - 一句話

    /// 這個月花了多少、跟平常比，一張卡講完。中間有幾天沒記時給「補上大概」。
    private func summary(_ report: MonthReport) -> some View {
        VStack(alignment: .leading, spacing: Gap.item) {
            Text(AnalysisText.headline(report))
                .font(Typo.title3.font)
                .foregroundStyle(Theme.primaryText)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityAddTraits(.isHeader)
                .accessibilityIdentifier("analysisTotal")
            if let detail = AnalysisText.headlineDetail(report) {
                Text(detail)
                    .font(Typo.subheadline.font)
                    .foregroundStyle(Theme.secondaryText)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityIdentifier("comparisonText")
            }
            if report.income > 0 {
                Text(Words.Analysis.income(report.income))
                    .font(Typo.footnote.font)
                    .foregroundStyle(Theme.secondaryText)
            }
            if let gap = report.gapToFill {
                Button(AnalysisText.estimateLink) { estimating = EstimateTarget(range: gap) }
                    .font(Typo.subheadline.font.weight(.semibold))
                    .frame(minHeight: Metric.touch)
                    .accessibilityIdentifier("estimateButton")
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .card()
    }
}

struct CategoryPick: Hashable {
    let month: String
    let categoryId: UUID
}

// MARK: - 圖

/// 圖上的尺寸，只有這個檔用。
private enum Chart {
    static let bar: CGFloat = 8
    static let range: CGFloat = 5
    static let gap: CGFloat = 3
    static let outline: CGFloat = 1.5
    /// 金額很小的時候也看得到。
    static let minBar: CGFloat = 2
    static let minOutline: CGFloat = 4
    /// 範圍很窄的時候也看得到。
    static let minRange: CGFloat = 8
}

/// 兩條都從 0 開始：上面是這個月（實心平常的花費、空心一次性），下面灰色那段是平常範圍。
struct CompareBar: View {
    let value: Int
    let extra: Int
    let usual: UsualRange?
    let scale: Int

    private var totalHeight: CGFloat {
        usual == nil ? Chart.bar : Chart.bar + Chart.gap + Chart.range
    }

    var body: some View {
        GeometryReader { geo in
            let unit = geo.size.width / CGFloat(max(1, scale))
            VStack(alignment: .leading, spacing: Chart.gap) {
                HStack(spacing: 0) {
                    Capsule()
                        .fill(Theme.primaryText)
                        .frame(width: value > 0 ? max(Chart.minBar, CGFloat(value) * unit) : 0, height: Chart.bar)
                    if extra > 0 {
                        Capsule()
                            .strokeBorder(Theme.primaryText, lineWidth: Chart.outline)
                            .frame(width: max(Chart.minOutline, CGFloat(extra) * unit), height: Chart.bar)
                    }
                }
                if let usual {
                    let width = max(Chart.minRange, CGFloat(usual.high - usual.low) * unit)
                    Capsule()
                        .fill(Theme.band)
                        .frame(width: width, height: Chart.range)
                        .offset(x: min(CGFloat(usual.low) * unit, max(0, geo.size.width - width)))
                }
            }
        }
        .frame(height: totalHeight)
    }
}

struct PlainBar: View {
    let value: Int
    let scale: Int
    let isHollow: Bool

    var body: some View {
        GeometryReader { geo in
            let width = max(Chart.minBar, geo.size.width * CGFloat(value) / CGFloat(max(1, scale)))
            if isHollow {
                Capsule().strokeBorder(Theme.primaryText, lineWidth: Chart.outline).frame(width: width, height: Chart.bar)
            } else {
                Capsule().fill(Theme.primaryText).frame(width: width, height: Chart.bar)
            }
        }
        .frame(height: Chart.bar)
    }
}
