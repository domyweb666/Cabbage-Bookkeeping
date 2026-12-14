import FinanceCore
import SwiftUI

/// 輸入格的尺寸，只有這個檔用。
private enum FieldSize {
    /// 每一類右邊那一格，放得下六位數。
    static let width: CGFloat = 112
}

/// 訂每月預算。從這個月起生效，之前的月份不變。
/// 多米 2026-12-15：每個人對不同東西的心理帳戶不同，只訂一個總數看不太出來，所以每一類可以各訂一個。
/// 上面一張卡是每一類，下面一張是整個月；整個月沒填就用各類加起來。按「存預算」才存，有變的才寫。
struct BudgetSheet: View {
    @Environment(LedgerModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @Environment(\.dynamicTypeSize) private var typeSize

    /// 打開時先停在哪一類的格子上。nil 就不自己跳鍵盤，先讓人看到整張表。
    var focusCategory: UUID?

    @State private var draft = BudgetDraft()
    /// 打開時的樣子，用來看有沒有動過。
    @State private var saved = BudgetDraft()
    @State private var loaded = false
    @State private var saveFailed = false
    @State private var confirmClear = false
    @State private var showFixed = false
    @FocusState private var focus: Field?

    /// 輸入格：整個月一格，每一類一格。
    private enum Field: Hashable {
        case month
        case category(UUID)
    }

    private var isLarge: Bool { typeSize.isAccessibilitySize }

    /// 每一格都看得懂、而且跟打開時不一樣才能存。
    private var canSave: Bool { draft.isValid && draft != saved && !model.loadFailed }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: Gap.section) {
                    // 過去實際花多少，放在要決定的這一刻。
                    Text(AnalysisText.budgetHint(model.monthlyRange))
                        .font(Typo.subheadline.font)
                        .foregroundStyle(Theme.primaryText)
                        .fixedSize(horizontal: false, vertical: true)
                        .accessibilityIdentifier("budgetHint")
                    categoryPart
                    monthPart
                    fixedRow
                    if model.hasAnyBudget { clearButton }
                }
                .padding(Gap.screenMargin)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .scrollDismissesKeyboard(.interactively)
            .background(Theme.background.ignoresSafeArea())
            .navigationTitle(Words.Budget.title)
            .navigationBarTitleDisplayMode(.inline)
            .navigationDestination(isPresented: $showFixed) {
                FixedListView()
            }
            .toolbar { toolbarItems }
            .alert(Words.Failure.saveTitle, isPresented: $saveFailed) {
                Button(Words.ok, role: .cancel) {}
            } message: {
                Text(Words.Failure.saveMessage)
            }
            .confirmationDialog(Words.Budget.clearTitle, isPresented: $confirmClear, titleVisibility: .visible) {
                Button(Words.Budget.clearConfirm, role: .destructive) { clear() }
                Button(Words.cancel, role: .cancel) {}
            } message: {
                Text(Words.Budget.clearMessage)
            }
        }
        .tint(Theme.accent)
        // 填到一半不小心往下滑，整張表就白填了。
        .interactiveDismissDisabled(draft != saved)
        .presentationDetents([.large])
        .presentationDragIndicator(.visible)
        .onAppear(perform: load)
    }

    @ToolbarContentBuilder
    private var toolbarItems: some ToolbarContent {
        ToolbarItem(placement: .cancellationAction) {
            Button(Words.cancel) { dismiss() }
                .accessibilityIdentifier("budgetCancel")
        }
        ToolbarItem(placement: .confirmationAction) {
            Button(Words.Budget.save) { save() }
                .fontWeight(.semibold)
                .disabled(!canSave)
                .accessibilityIdentifier("budgetSave")
        }
        // 數字鍵盤沒有收起來的鍵，上面放一顆「完成」。
        ToolbarItemGroup(placement: .keyboard) {
            Spacer()
            Button(Words.done) { focus = nil }
                .accessibilityIdentifier("budgetKeyboardDone")
        }
    }

    // MARK: - 每一類

    private var categoryPart: some View {
        let items = model.budgetCategories
        let spent = spentByCategory
        return part(Words.Budget.categories, note: Words.Budget.categoriesNote, noteID: "budgetCategoriesNote") {
            ForEach(items) { category in
                if category.id != items.first?.id { RowDivider() }
                categoryRow(category, spent: spent[category.id] ?? 0)
            }
        }
    }

    /// 這個月每一類花了多少，跟分析頁的分類金額是同一份。
    private var spentByCategory: [UUID: Int] {
        var result: [UUID: Int] = [:]
        for line in model.report(month: model.today).categories { result[line.id] = line.total }
        return result
    }

    private func categoryRow(_ category: TxCategory, spent: Int) -> some View {
        Group {
            if isLarge {
                // 字很大時一排放不下：名字一行，輸入格排到下面。
                VStack(alignment: .leading, spacing: Gap.item) {
                    categoryLabel(category, spent: spent)
                    categoryField(category)
                }
            } else {
                HStack(spacing: Gap.group) {
                    categoryLabel(category, spent: spent)
                    categoryField(category)
                        .frame(width: FieldSize.width)
                }
            }
        }
        .padding(.vertical, Gap.item)
        .frame(minHeight: Metric.row)
        .contentShape(Rectangle())
        // 點這一列的任何地方都開始填，不用瞄準右邊那一格。
        .onTapGesture { focus = .category(category.id) }
    }

    private func categoryLabel(_ category: TxCategory, spent: Int) -> some View {
        HStack(spacing: Gap.group) {
            CategoryIcon(category: category)
            VStack(alignment: .leading, spacing: Gap.tight) {
                Text(category.name)
                    .font(Typo.body.font)
                    .foregroundStyle(Theme.primaryText)
                    .lineLimit(isLarge ? nil : 1)
                Text(AnalysisText.budgetSpent(spent))
                    .font(Typo.footnote.font.monospacedDigit())
                    .foregroundStyle(Theme.secondaryText)
                    .lineLimit(isLarge ? nil : 1)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }

    /// 灰底的一格，看得出是可以填的。沒填顯示「不訂」。
    private func categoryField(_ category: TxCategory) -> some View {
        TextField(Words.Budget.none, text: text(of: category.id))
            .keyboardType(.numberPad)
            .multilineTextAlignment(isLarge ? .leading : .trailing)
            .font(Typo.body.font.monospacedDigit())
            .foregroundStyle(Theme.primaryText)
            .focused($focus, equals: .category(category.id))
            .padding(.horizontal, Gap.group)
            .frame(minHeight: Metric.touch)
            .background(Theme.background, in: RoundedRectangle(cornerRadius: Theme.badgeRadius, style: .continuous))
            .accessibilityLabel(Words.Budget.field(category.name))
            .accessibilityIdentifier("budgetCategory_\(category.name)")
    }

    private func text(of category: UUID) -> Binding<String> {
        Binding(
            get: { draft.text(of: category) },
            set: { draft.set($0, for: category) }
        )
    }

    // MARK: - 整個月

    private var monthPart: some View {
        part(Words.Budget.month, note: monthNote, noteID: "budgetMonthNote") {
            HStack(spacing: Gap.item) {
                Text(Words.currency).foregroundStyle(Theme.secondaryText)
                TextField(monthPrompt, text: $draft.total)
                    .keyboardType(.numberPad)
                    .foregroundStyle(Theme.primaryText)
                    .focused($focus, equals: .month)
                    .accessibilityLabel(Words.Budget.monthField)
                    .accessibilityIdentifier("budgetAmount")
            }
            .font(Typo.title2.font.weight(.regular).monospacedDigit())
            .padding(.vertical, Gap.item)
            .frame(minHeight: Metric.row)
            .contentShape(Rectangle())
            .onTapGesture { focus = .month }
        }
    }

    /// 沒填的時候格子裡的灰字：有填分類就先給看加起來是多少，沒有就是「不訂」。
    private var monthPrompt: String {
        let sum = draft.categorySum
        return sum > 0 ? Money.grouped(sum) : Words.Budget.none
    }

    /// 整個月那張卡下面的一句：沒填會用各類加起來；填得比各類加起來少就提醒一句（不擋）。
    private var monthNote: String? {
        let sum = draft.categorySum
        if let over = draft.shortfall { return AnalysisText.budgetBelowCategories(sum: sum, over: over) }
        if draft.totalAmount == 0, sum > 0 { return AnalysisText.budgetFromCategories(sum) }
        return nil
    }

    // MARK: - 固定支出、不訂預算

    /// 固定支出在還能花裡先扣，訂預算的時候順便看得到。
    private var fixedRow: some View {
        VStack(alignment: .leading, spacing: Gap.item) {
            Button {
                focus = nil
                showFixed = true
            } label: {
                HStack(spacing: Gap.item) {
                    Text(Words.Fixed.title).foregroundStyle(Theme.primaryText)
                    Spacer(minLength: 0)
                    Text(Words.Fixed.count(model.activeFixedCount)).foregroundStyle(Theme.secondaryText)
                    Image(systemName: "chevron.right").font(Typo.footnote.font).foregroundStyle(Theme.accent)
                }
                .font(Typo.body.font)
                .padding(.horizontal, Gap.cardPad)
                .frame(minHeight: Metric.row)
                .background(Theme.card, in: RoundedRectangle(cornerRadius: Theme.cardRadius, style: .continuous))
                .contentShape(Rectangle())
            }
            .buttonStyle(.row)
            .accessibilityIdentifier("budgetFixed")
            note(Words.Budget.fixedHint)
        }
    }

    /// 整個月和每一類一起清掉，所以先問一次。
    private var clearButton: some View {
        Button(Words.Budget.clear) {
            focus = nil
            confirmClear = true
        }
        .frame(minHeight: Metric.touch)
        .accessibilityIdentifier("budgetClear")
    }

    // MARK: - 一組：小標、一張白卡、下面一句說明

    private func part<Rows: View>(
        _ title: String, note text: String?, noteID: String, @ViewBuilder rows: () -> Rows
    ) -> some View {
        VStack(alignment: .leading, spacing: Gap.item) {
            Text(title)
                .font(Typo.footnote.font)
                .foregroundStyle(Theme.secondaryText)
                .padding(.horizontal, Gap.tight)
                .accessibilityAddTraits(.isHeader)
            VStack(spacing: 0) {
                rows()
            }
            .padding(.horizontal, Gap.cardPad)
            .background(Theme.card, in: RoundedRectangle(cornerRadius: Theme.cardRadius, style: .continuous))
            if let text {
                note(text)
                    .padding(.horizontal, Gap.tight)
                    .accessibilityIdentifier(noteID)
            }
        }
    }

    private func note(_ text: String) -> some View {
        Text(text)
            .font(Typo.footnote.font.monospacedDigit())
            .foregroundStyle(Theme.secondaryText)
            .fixedSize(horizontal: false, vertical: true)
    }

    // MARK: - 讀與存

    /// 打開時把現在訂的填進去。只做一次：從固定支出那一頁回來不能把填到一半的蓋掉。
    private func load() {
        guard !loaded else { return }
        loaded = true
        let current = BudgetDraft(total: model.monthBudget, categories: model.categoryBudgets)
        draft = current
        saved = current
        if let focusCategory { focus = .category(focusCategory) }
    }

    private func save() {
        guard draft.isValid, let total = draft.totalAmount else { return }
        // 打開時有訂、現在清空的那幾類要寫成不訂。
        var categories = saved.categoryAmounts.mapValues { _ in 0 }
        for (id, amount) in draft.categoryAmounts { categories[id] = amount }
        if model.saveBudgets(total: total, categories: categories) { dismiss() } else { saveFailed = true }
    }

    private func clear() {
        if model.clearBudgets() { dismiss() } else { saveFailed = true }
    }
}
