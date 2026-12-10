import FinanceCore
import SwiftUI

/// 看法「長條」：這個月每一類花多少，一類一條，由多到少（多米 2026-12-10：以前有長條圖，加回來）。
/// 條的顏色照分類的大組。訂了分類預算的那一類，條後面淡淡畫出預算有多長，超過就換成提醒色。
/// 點一條進那一類的明細。
struct BarModeView: View {
    @Environment(LedgerModel.self) private var model
    @Environment(\.dynamicTypeSize) private var typeSize

    let report: MonthReport
    let onPick: (CategoryPick) -> Void

    var body: some View {
        let lines = report.categories
        let budgets = Dictionary(
            model.categoryBudgets(month: report.month).map { ($0.category.id, $0.budget) },
            uniquingKeysWith: { first, _ in first }
        )
        let scale = max(lines.map(\.total).max() ?? 0, budgets.values.max() ?? 0, 1)
        VStack(alignment: .leading, spacing: Gap.group) {
            AnalysisCardTitle(Words.AnalysisModes.barTitle)
            AnalysisAnswer(AnalysisText.categoryAnswer(report) ?? AnalysisText.headline(report), id: "barAnswer")
            if !lines.isEmpty {
                VStack(spacing: Gap.item) {
                    ForEach(lines) { line in
                        row(line, budget: budgets[line.category.id], scale: scale)
                    }
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .card()
    }

    private func row(_ line: CategoryLine, budget: Int?, scale: Int) -> some View {
        Button {
            onPick(CategoryPick(month: report.month, categoryId: line.category.id))
        } label: {
            let layout = typeSize.isAccessibilitySize
                ? AnyLayout(VStackLayout(alignment: .leading, spacing: Gap.tight))
                : AnyLayout(HStackLayout(spacing: Gap.item))
            layout {
                Text(line.category.name)
                    .font(Typo.subheadline.font)
                    .foregroundStyle(Theme.primaryText)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
                    .frame(width: typeSize.isAccessibilitySize ? nil : BarSize.name, alignment: .leading)
                bar(line, budget: budget, scale: scale)
                AmountText(text: Money.format(line.total), font: Typo.subheadline.font.weight(.medium))
                    .frame(minWidth: typeSize.isAccessibilitySize ? nil : BarSize.amount, alignment: .trailing)
            }
            .frame(minHeight: Metric.touch)
            .contentShape(Rectangle())
        }
        .buttonStyle(.row)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Words.AnalysisModes.weekBar(label: line.category.name, amount: line.total))
        .accessibilityAddTraits(.isButton)
        .accessibilityIdentifier("bar_\(line.category.name)")
    }

    private func bar(_ line: CategoryLine, budget: Int?, scale: Int) -> some View {
        GeometryReader { proxy in
            let width = proxy.size.width
            ZStack(alignment: .leading) {
                if let budget {
                    // 預算有多長，淡淡一條墊在後面。
                    Capsule()
                        .fill(Theme.tint(line.category.tint).opacity(Theme.tintSoftOpacity))
                        .frame(width: width * CGFloat(budget) / CGFloat(scale))
                }
                Capsule()
                    .fill(budget.map { line.total > $0 } == true ? Theme.destructive : Theme.tint(line.category.tint))
                    .frame(width: max(BarSize.minimum, width * CGFloat(line.total) / CGFloat(scale)))
            }
            .frame(width: width, height: proxy.size.height, alignment: .leading)
        }
        .frame(height: BarSize.height)
        .frame(maxWidth: .infinity)
    }
}

/// 長條的尺寸，只有這個檔用。
private enum BarSize {
    static let height: CGFloat = 14
    /// 左邊分類名那一欄。
    static let name: CGFloat = 56
    /// 右邊金額那一欄。
    static let amount: CGFloat = 84
    /// 金額很小也看得到一點點。
    static let minimum: CGFloat = 4
}
