import FinanceCore
import SwiftUI

/// 當月分類預算（多米 2026-12-10）：每一類用了多少、還剩多少。
/// 點一列或長按「改預算」打開那一類的預算；下面一顆加新的分類預算。
struct CategoryBudgetCard: View {
    @Environment(LedgerModel.self) private var model

    /// 看哪個月。nil 是這個月。只有這個月可以改。
    var month: String?
    /// 沒有任何分類預算時要不要出現（主畫面不出現，預算頁出現）。
    var showsWhenEmpty = true
    /// 自己包成一張卡。放在清單的一格裡時不用。
    var isCard = true

    @State private var editing: TxCategory?
    @State private var picking = false
    @State private var picked: TxCategory?

    private var isCurrent: Bool {
        guard let month else { return true }
        return model.days.monthStart(of: month) == model.days.monthStart(of: model.today)
    }

    var body: some View {
        let lines = model.categoryBudgets(month: month)
        if showsWhenEmpty || !lines.isEmpty {
            VStack(alignment: .leading, spacing: Gap.group) {
                Text(Words.Budget.categorySection)
                    .font(Typo.headline.font)
                    .foregroundStyle(Theme.primaryText)
                    .accessibilityAddTraits(.isHeader)
                ForEach(lines) { line in
                    Button {
                        if isCurrent { editing = line.category }
                    } label: {
                        CategoryBudgetRow(line: line)
                    }
                    .buttonStyle(.row)
                    .contextMenu {
                        if isCurrent {
                            Button(Words.Budget.edit, systemImage: "pencil") { editing = line.category }
                        }
                    }
                    .accessibilityIdentifier("categoryBudget_\(line.category.name)")
                }
                if isCurrent {
                    Button {
                        picking = true
                    } label: {
                        Label(Words.Budget.addCategory, systemImage: "plus.circle")
                            .font(Typo.subheadline.font)
                            .foregroundStyle(Theme.accent)
                            .frame(minHeight: Metric.touch)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.press)
                    .accessibilityIdentifier("addCategoryBudget")
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .modifier(CardIf(isOn: isCard))
            .sheet(item: $editing) { BudgetSheet(category: $0) }
            // 選好一類，等這張收好再開那一類的預算。
            .sheet(isPresented: $picking, onDismiss: { openPicked() }, content: { picker() })
        }
    }

    private func openPicked() {
        editing = picked
        picked = nil
    }

    private func picker() -> some View {
        CategoryBudgetPicker { category in
            picked = category
            picking = false
        }
    }
}

private struct CardIf: ViewModifier {
    let isOn: Bool

    func body(content: Content) -> some View {
        if isOn { content.card() } else { content }
    }
}

/// 一類的預算：圖示、名字、進度條、還剩或超出多少。
struct CategoryBudgetRow: View {
    let line: CategoryBudgetLine

    var body: some View {
        HStack(spacing: Gap.group) {
            CategoryIcon(category: line.category)
            VStack(alignment: .leading, spacing: Gap.tight) {
                HStack(alignment: .firstTextBaseline) {
                    Text(line.category.name)
                        .font(Typo.body.font)
                        .foregroundStyle(Theme.primaryText)
                    Spacer(minLength: Gap.item)
                    Text(line.isOver ? Words.Budget.over(-line.left) : Words.Budget.left(line.left))
                        .font(Typo.subheadline.font.monospacedDigit().weight(.semibold))
                        .foregroundStyle(line.isOver ? Theme.destructive : Theme.primaryText)
                }
                BudgetProgress(fraction: line.fraction, isOver: line.isOver, tint: Theme.tint(line.category.tint))
                Text(Words.Budget.used(line.spent, of: line.budget))
                    .font(Typo.footnote.font.monospacedDigit())
                    .foregroundStyle(Theme.secondaryText)
            }
        }
        .frame(minHeight: Metric.row)
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }
}

/// 預算進度條。超過就整條換成提醒色。
struct BudgetProgress: View {
    let fraction: Double
    let isOver: Bool
    var tint: Color = Theme.accent

    var body: some View {
        GeometryReader { proxy in
            ZStack(alignment: .leading) {
                Capsule().fill(Theme.disabled)
                Capsule()
                    .fill(isOver ? Theme.destructive : tint)
                    .frame(width: proxy.size.width * max(0, min(fraction, 1)))
            }
        }
        .frame(height: Theme.Part.progress)
        .accessibilityHidden(true)
    }
}

/// 要訂哪一類的預算。已經訂了的排在最後、打勾。
struct CategoryBudgetPicker: View {
    @Environment(LedgerModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    let onPick: (TxCategory) -> Void

    var body: some View {
        NavigationStack {
            List {
                ForEach(model.book.choices(.expense)) { category in
                    Button {
                        onPick(category)
                    } label: {
                        HStack(spacing: Gap.group) {
                            CategoryIcon(category: category)
                            Text(category.name).foregroundStyle(Theme.primaryText)
                            Spacer(minLength: 0)
                            if let amount = model.categoryBudget(category.id) {
                                Text(Money.format(amount))
                                    .font(Typo.subheadline.font.monospacedDigit())
                                    .foregroundStyle(Theme.secondaryText)
                            }
                        }
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.row)
                    .accessibilityIdentifier("pickBudget_\(category.name)")
                }
            }
            .ledgerList()
            .background(Theme.background.ignoresSafeArea())
            .navigationTitle(Words.Budget.pickCategory)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(Words.cancel) { dismiss() }
                }
            }
        }
        .tint(Theme.accent)
        .presentationDetents([.medium, .large])
    }
}
