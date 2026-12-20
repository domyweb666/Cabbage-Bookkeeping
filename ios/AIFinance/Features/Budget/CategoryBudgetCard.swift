import FinanceCore
import SwiftUI

/// 分析頁「還能花」看法裡的「分類預算」卡（多米 2026-12-15）：有訂預算的每一類一列，
/// 右邊寫還剩多少或超出多少，下面一條用掉多少。超出最多的排最前面（順序是 FinanceCore 排好的）。
/// 點一列看那一類的每一筆；最下面一列改預算，只有看這個月時才有。
struct CategoryBudgetCard: View {
    let items: [CategoryBudgetStatus]
    /// 看以前的月份時不能改。
    let canEdit: Bool
    let onPick: (CategoryBudgetStatus) -> Void
    let onEdit: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: Gap.group) {
            AnalysisCardTitle(Words.Budget.categories)
            ForEach(items) { item in
                Button {
                    onPick(item)
                } label: {
                    CategoryBudgetRow(item: item)
                }
                .buttonStyle(.row)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(AnalysisText.categoryBudgetSpoken(item))
                .accessibilityAddTraits(.isButton)
                .accessibilityIdentifier("categoryBudget_\(item.category.name)")
            }
            if canEdit {
                VStack(spacing: 0) {
                    RowDivider()
                    editRow
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .card()
    }

    /// 樣子跟「還能花」那張卡下面的列一樣。
    private var editRow: some View {
        Button(action: onEdit) {
            HStack(spacing: Gap.item) {
                Text(Words.Budget.edit).font(Typo.subheadline.font)
                Spacer(minLength: 0)
                Image(systemName: "chevron.right").font(Typo.footnote.font)
            }
            .foregroundStyle(Theme.accent)
            .frame(minHeight: Metric.touch)
            .contentShape(Rectangle())
        }
        .buttonStyle(.row)
        .accessibilityIdentifier("categoryBudgetEdit")
    }
}

/// 一類一列：色塊、名字、右邊還剩或超出，下面一條和「花了／預算」。
private struct CategoryBudgetRow: View {
    let item: CategoryBudgetStatus

    var body: some View {
        HStack(alignment: .top, spacing: Gap.group) {
            CategoryIcon(category: item.category)
            VStack(alignment: .leading, spacing: Gap.tight) {
                // 字放大到一排放不下時，還剩多少換到名字下面。
                ViewThatFits(in: .horizontal) {
                    HStack(spacing: Gap.item) {
                        name
                        Spacer(minLength: Gap.item)
                        left
                        chevron
                    }
                    VStack(alignment: .leading, spacing: Gap.tight) {
                        name
                        HStack(spacing: Gap.item) {
                            left
                            chevron
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
                BudgetBar(used: item.spent, budget: item.budget)
                Text(AnalysisText.categoryBudgetDetail(item))
                    .font(Typo.caption.font.monospacedDigit())
                    .foregroundStyle(Theme.secondaryText)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .contentShape(Rectangle())
    }

    private var name: some View {
        Text(item.category.name)
            .font(Typo.subheadline.font)
            .foregroundStyle(Theme.primaryText)
            .lineLimit(1)
    }

    /// 還剩用一般的字色，超出用淡橘（跟明細頁總額卡一致，多米 2026-12-20 手感：超出不變紅）。
    private var left: some View {
        Text(AnalysisText.categoryBudgetLeft(item))
            .font(Typo.subheadline.font.weight(.medium).monospacedDigit())
            .foregroundStyle(item.isOver ? Theme.overBudgetText : Theme.primaryText)
            .lineLimit(1)
    }

    private var chevron: some View {
        Image(systemName: "chevron.right")
            .font(Typo.caption.font)
            .foregroundStyle(Theme.accent)
            .accessibilityHidden(true)
    }
}
