import Accessibility
import FinanceCore
import SwiftUI

// 長期趨勢和年度回顧共用的樣子，照 design/analysis-plus/index.html。

/// 最上面一句結論，下面一兩行小的。不放在卡片裡，跟分析頁「一句話」的開頭一樣。
struct LongViewHead: View {
    let title: String
    let titleID: String
    let details: [String]

    var body: some View {
        VStack(alignment: .leading, spacing: Gap.item) {
            Text(title)
                .font(Typo.title1.font)
                .foregroundStyle(Theme.primaryText)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityAddTraits(.isHeader)
                .accessibilityIdentifier(titleID)
            ForEach(details, id: \.self) { detail in
                Text(detail)
                    .font(Typo.subheadline.font)
                    .foregroundStyle(Theme.secondaryText)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// 圖上面那一行：左邊色點和名字，右邊數字。字放大到擠不下時，數字換到下一行。
struct LongViewRowTitle: View {
    let name: String
    /// nil 就不放色點（全部那一排）。
    let tint: CategoryTint?
    let value: String

    var body: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: Gap.group) {
                label
                Spacer(minLength: 0)
                figure
            }
            VStack(alignment: .leading, spacing: Gap.tight) {
                label
                figure
            }
        }
        .font(Typo.subheadline.font)
        .foregroundStyle(Theme.primaryText)
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var label: some View {
        HStack(spacing: Gap.item) {
            if let tint {
                Circle()
                    .fill(Theme.tint(tint))
                    .frame(width: Theme.Part.groupDot, height: Theme.Part.groupDot)
                    .accessibilityHidden(true)
            }
            Text(name)
        }
    }

    private var figure: some View {
        AmountText(text: value, font: Typo.subheadline.font)
    }
}

/// 卡片最下面的動作，整列都按得到。
struct LongViewLink: View {
    let text: String
    var showsArrow = false
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: Gap.item) {
                Text(text)
                    .multilineTextAlignment(.leading)
                    .fixedSize(horizontal: false, vertical: true)
                if showsArrow {
                    Image(systemName: "chevron.right").accessibilityHidden(true)
                }
            }
            .font(Typo.subheadline.font.weight(.semibold))
            .foregroundStyle(Theme.accent)
            .frame(maxWidth: .infinity, minHeight: Metric.touch, alignment: .leading)
            .contentShape(Rectangle())
        }
        .buttonStyle(.row)
    }
}

/// 圖上的尺寸，只有這個檔用。
private enum TrendSize {
    static let height: CGFloat = 34
    static let barGap: CGFloat = 3
    static let corner: CGFloat = 3
    /// 金額很小的時候也看得到。
    static let minBar: CGFloat = 2
    /// 月份那一行放不下時最多縮到這樣。
    static let minTextScale: CGFloat = 0.7
}

/// 一個月一根，分成更早、前三個月、最近三個月三段，最近的那段是深色。每一排照自己最多的那個月畫。
struct TrendBars: View {
    let amounts: [Int]
    let periods: [Range<Int>]

    var body: some View {
        let most = max(1, amounts.max() ?? 1)
        PeriodRow(counts: periods.map(\.count), gap: Gap.group) {
            ForEach(periods, id: \.lowerBound) { period in
                VStack(spacing: 0) {
                    HStack(alignment: .bottom, spacing: TrendSize.barGap) {
                        ForEach(period, id: \.self) { index in
                            bar(amounts[index], most: most, isRecent: period.upperBound == amounts.count)
                        }
                    }
                    .frame(height: TrendSize.height, alignment: .bottom)
                    RowDivider()
                }
            }
        }
        .accessibilityHidden(true)
    }

    private func bar(_ amount: Int, most: Int, isRecent: Bool) -> some View {
        let height = TrendSize.height * CGFloat(amount) / CGFloat(most)
        return UnevenRoundedRectangle(topLeadingRadius: TrendSize.corner, topTrailingRadius: TrendSize.corner)
            .fill(isRecent ? Theme.primaryText : Theme.band)
            .frame(maxWidth: .infinity)
            .frame(height: amount > 0 ? max(TrendSize.minBar, height) : 0)
    }
}

/// 直條下面的月份，跟上面三段對齊。跟月曆的星期一樣，字放到一定大小就不再放，不然會疊在一起。
struct TrendPeriodLabels: View {
    let report: TrendReport

    var body: some View {
        let periods = report.periods
        PeriodRow(counts: periods.map(\.count), gap: Gap.group) {
            ForEach(periods, id: \.lowerBound) { period in
                Text(LongViewText.period(Array(report.months[period]), isFirst: period.lowerBound == 0))
                    .font(Typo.caption.font)
                    .foregroundStyle(Theme.secondaryText)
                    .lineLimit(1)
                    .minimumScaleFactor(TrendSize.minTextScale)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .dynamicTypeSize(...DynamicTypeSize.xxLarge)
        .accessibilityHidden(true)
    }
}

/// 橫排幾段，寬度照每段有幾個月分。直條和月份用同一個，才會對齊。
private struct PeriodRow: Layout {
    let counts: [Int]
    let gap: CGFloat

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let total = proposal.replacingUnspecifiedDimensions().width
        let sizes = widths(in: total)
        var height: CGFloat = 0
        for (subview, width) in zip(subviews, sizes) {
            height = max(height, subview.sizeThatFits(ProposedViewSize(width: width, height: nil)).height)
        }
        return CGSize(width: total, height: height)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        var x = bounds.minX
        for (subview, width) in zip(subviews, widths(in: bounds.width)) {
            subview.place(
                at: CGPoint(x: x, y: bounds.minY), anchor: .topLeading,
                proposal: ProposedViewSize(width: width, height: bounds.height)
            )
            x += width + gap
        }
    }

    private func widths(in total: CGFloat) -> [CGFloat] {
        let months = CGFloat(max(1, counts.reduce(0, +)))
        let unit = max(0, total - gap * CGFloat(max(0, counts.count - 1))) / months
        return counts.map { CGFloat($0) * unit }
    }
}

/// 讀螢幕的人用「圖表」聽每個月的數字。
struct TrendChartInfo: AXChartDescriptorRepresentable {
    let title: String
    let summary: String
    let months: [String]
    let amounts: [Int]

    func makeChartDescriptor() -> AXChartDescriptor {
        let names = months.map(Days.shortMonth(of:))
        let most = Double(max(1, amounts.max() ?? 1))
        let points = zip(names, amounts).map { AXDataPoint(x: $0, y: Double($1)) }
        return AXChartDescriptor(
            title: title,
            summary: summary,
            xAxis: AXCategoricalDataAxisDescriptor(title: Words.LongView.monthAxis, categoryOrder: names),
            yAxis: AXNumericDataAxisDescriptor(
                title: Words.LongView.amountAxis, range: 0...most, gridlinePositions: [],
                valueDescriptionProvider: { Money.format(Int($0)) }
            ),
            additionalAxes: [],
            series: [AXDataSeriesDescriptor(name: title, isContinuous: false, dataPoints: points)]
        )
    }
}

extension View {
    /// 打開時算一次，紀錄、分類或今天變了才重算。整本帳不在 body 裡掃。
    @MainActor
    func recalculates(_ model: LedgerModel, _ action: @escaping () -> Void) -> some View {
        onAppear {
            model.refreshToday()
            action()
        }
        .onChange(of: model.today) { action() }
        .onChange(of: model.transactions) { action() }
        .onChange(of: model.book) { action() }
    }
}
