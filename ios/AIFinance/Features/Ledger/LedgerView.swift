import FinanceCore
import SwiftUI
import UIKit

/// 主畫面（多米 2026-12-10：「我要有個主畫面」）。打開 app 就在這裡，由上到下：
/// 一條細的頂列（選單鈕、月份、換帳本）→ 這個月花了多少、還能花多少、超出或還剩的提醒 → 分類預算 → 存錢 → 每天的明細
/// → 最下面一顆醒目的「記一筆」。不放大字標題。
/// 長按：上面那張卡改每月預算，分類預算那一列改那一類，一筆紀錄改或刪。點月份跳月曆查某一天。
struct LedgerView: View {
    @Environment(LedgerModel.self) private var model

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @State private var editing: Txn?
    @State private var showBudget = false
    @State private var showNewLedger = false
    @State private var showSavings = false
    @State private var showDayLookup = false

    var body: some View {
        VStack(spacing: 0) {
            // 讀不出來的時候不顯示總數，0 元是錯的。
            if model.loadFailed {
                topBar
                EmptyMessage(title: Words.Failure.loadTitle, message: Words.Failure.loadMessage)
            } else {
                topBar
                if model.isEmpty {
                    summary
                        .card()
                        .padding(.horizontal, Gap.screenMargin)
                    if let progress = model.savings {
                        SavingsBar(progress: progress) { showSavings = true }
                            .card()
                            .padding(.horizontal, Gap.screenMargin)
                            .padding(.top, Gap.group)
                    }
                    EmptyMessage(title: Words.Ledger.emptyTitle, message: Words.Ledger.emptyMessage)
                } else {
                    list
                }
            }
        }
        .background(Theme.background.ignoresSafeArea())
        // 提示條（含復原）、記一筆、橫幅廣告。
        .safeAreaInset(edge: .bottom, spacing: 0) {
            VStack(spacing: Gap.group) {
                ToastSlot()
                    .padding(.horizontal, Gap.screenMargin)
                if !model.loadFailed { entryButton }
                AdSlot()
            }
            .padding(.vertical, Gap.group)
            .background(Theme.background)
        }
        .sheet(item: $editing) { EntrySheet(mode: .edit($0)) }
        .sheet(isPresented: $showBudget) { BudgetSheet() }
        .sheet(isPresented: $showNewLedger) { LedgerEditView(ledger: nil) }
        .sheet(isPresented: $showSavings) { savingsSheet }
        .sheet(isPresented: $showDayLookup) { DayLookupSheet() }
    }

    /// 最上面一條：選單鈕、月份（點了查某一天）、兩本以上時換帳本。
    private var topBar: some View {
        HStack(spacing: Gap.item) {
            MenuButton()
            monthTitle
            Spacer(minLength: Gap.item)
            if model.hasManyLedgers, !model.loadFailed {
                LedgerChip { showNewLedger = true }
            }
        }
        .padding(.horizontal, Gap.screenMargin - Gap.item)
        .frame(minHeight: Metric.touch)
        .padding(.bottom, Gap.item)
    }

    /// 點一下跳月曆，查某一天花了多少。旁邊的小箭頭讓人看得出點得下去。
    private var monthTitle: some View {
        Button {
            model.refreshToday()
            showDayLookup = true
        } label: {
            HStack(alignment: .firstTextBaseline, spacing: Gap.tight) {
                Text(model.days.monthTitle(of: model.today))
                    .font(Typo.headline.font)
                    .foregroundStyle(Theme.primaryText)
                    .lineLimit(1)
                Image(systemName: "chevron.down")
                    .font(Typo.footnote.font.weight(.semibold))
                    .foregroundStyle(Theme.accent)
            }
            .frame(minHeight: Metric.touch)
            .contentShape(Rectangle())
        }
        .buttonStyle(.press)
        .disabled(model.loadFailed)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(model.days.monthTitle(of: model.today))
        .accessibilityHint(Words.DayLookup.openHint)
        .accessibilityAddTraits([.isHeader, .isButton])
        .accessibilityIdentifier("monthTitle")
    }

    /// 記一筆：主畫面最下面、整排寬的實心按鈕，一眼就找得到（多米 2026-12-10：記一筆得凸顯一點）。
    private var entryButton: some View {
        Button {
            Haptics.selected()
            EntryRequest.shared.ask()
        } label: {
            Label(Words.Menu.entry, systemImage: "plus")
                .font(Typo.title3.font.weight(.semibold))
                .frame(maxWidth: .infinity, minHeight: Theme.Part.entryButton)
                .primaryFill()
                .clipShape(Capsule())
                .shadow(color: Theme.accent.opacity(Theme.entryGlow), radius: Gap.group, y: Gap.tight)
        }
        .buttonStyle(.press)
        .padding(.horizontal, Gap.screenMargin)
        .accessibilityIdentifier("homeEntry")
    }

    @ViewBuilder
    private var summary: some View {
        let report = model.home
        VStack(alignment: .leading, spacing: Gap.group) {
            if report.budget == nil, !model.isEmpty {
                summaryWithoutBudget(report)
            } else {
                summaryFigures(report)
            }
            if let budget = report.budget { reminder(budget) }
        }
        .contentShape(Rectangle())
        // 長按改每月預算（多米 2026-12-10）。
        .contextMenu {
            Button(report.budget == nil ? Words.Analysis.setBudget : Words.Budget.editMonthly, systemImage: "target") {
                showBudget = true
            }
        }
    }

    /// 進度條和一句提醒：還能花多少、每天多少，或已經超出多少（多米 2026-12-10）。
    private func reminder(_ budget: BudgetStatus) -> some View {
        VStack(alignment: .leading, spacing: Gap.item) {
            BudgetProgress(
                fraction: budget.budget > 0 ? Double(budget.spent + budget.reserved) / Double(budget.budget) : 1,
                isOver: budget.left < 0
            )
            Text(Words.Home.reminder(budget))
                .font(Typo.subheadline.font)
                .foregroundStyle(budget.left < 0 ? Theme.destructive : Theme.secondaryText)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityIdentifier("homeReminder")
        }
    }

    /// 還沒訂預算：右邊是訂預算的入口。
    private func summaryWithoutBudget(_ report: HomeFigures) -> some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: Gap.group) {
                spokenTotal(report)
                Spacer(minLength: 0)
                budgetButton
            }
            VStack(alignment: .leading, spacing: Gap.group) {
                spokenTotal(report)
                budgetButton
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private func spokenTotal(_ report: HomeFigures) -> some View {
        VStack(alignment: .leading, spacing: Gap.tight) {
            caption(Words.Ledger.monthTotal)
            monthAmount(report)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Words.Ledger.monthSpoken(total: report.expense, budget: nil))
        .accessibilityIdentifier("monthTotal")
    }

    private var budgetButton: some View {
        Button {
            showBudget = true
        } label: {
            HStack(spacing: Gap.tight) {
                Text(Words.Analysis.setBudget).lineLimit(1)
                Image(systemName: "chevron.right").font(Typo.footnote.font)
            }
            .font(Typo.subheadline.font)
            .foregroundStyle(Theme.accent)
            .frame(minHeight: Metric.touch)
            .contentShape(Rectangle())
        }
        .buttonStyle(.press)
        .accessibilityIdentifier("homeBudgetButton")
    }

    private func summaryFigures(_ report: HomeFigures) -> some View {
        // 標籤一排、數字一排才對得齊。字放大到一排放不下時，改成上下兩塊。
        ViewThatFits(in: .horizontal) {
            VStack(spacing: Gap.tight) {
                HStack {
                    caption(Words.Ledger.monthTotal)
                    Spacer(minLength: Gap.group)
                    if let budget = report.budget { caption(Words.Home.budgetLabel(budget)) }
                }
                HStack(alignment: .firstTextBaseline) {
                    monthAmount(report)
                    Spacer(minLength: Gap.group)
                    if let budget = report.budget { budgetAmount(budget) }
                }
            }
            VStack(alignment: .leading, spacing: Gap.group) {
                VStack(alignment: .leading, spacing: Gap.tight) {
                    caption(Words.Ledger.monthTotal)
                    monthAmount(report)
                }
                if let budget = report.budget {
                    VStack(alignment: .leading, spacing: Gap.tight) {
                        caption(Words.Home.budgetLabel(budget))
                        budgetAmount(budget)
                    }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(
            Words.Ledger.monthSpoken(total: report.expense, budget: report.budget.map(Words.Home.reminder))
        )
        .accessibilityIdentifier("monthTotal")
    }

    private func caption(_ text: String) -> some View {
        Text(text)
            .font(Typo.subheadline.font)
            .foregroundStyle(Theme.secondaryText)
    }

    private func monthAmount(_ report: HomeFigures) -> some View {
        AmountText(text: Money.format(report.expense), value: report.expense, font: Typo.title1.font)
            .lineLimit(1)
            .minimumScaleFactor(0.6)
    }

    /// 右邊的大數字：還能花多少；超過了改顯示超出多少，用提醒色。
    private func budgetAmount(_ budget: BudgetStatus) -> some View {
        let amount = abs(budget.left)
        return AmountText(
            text: Money.grouped(amount), value: amount,
            color: budget.left < 0 ? Theme.destructive : Theme.accentStrong, font: Typo.title3.font
        )
        .lineLimit(1)
    }

    /// 點存錢那一條打開的頁。
    private var savingsSheet: some View {
        NavigationStack {
            SavingsPage()
                .toolbar {
                    ToolbarItem(placement: .confirmationAction) {
                        Button(Words.done) { showSavings = false }
                            .accessibilityIdentifier("savingsDone")
                    }
                }
        }
        .tint(Theme.accent)
        .presentationDragIndicator(.visible)
    }

    private var list: some View {
        let sections = model.sections
        let categoryBudgets = model.categoryBudgets()
        return List {
            Section {
                summary.listRowInsets(
                    EdgeInsets(top: Gap.cardPad, leading: Gap.cardPad, bottom: Gap.cardPad, trailing: Gap.cardPad)
                )
            }
            // 有訂分類預算才出現（多米 2026-12-10：當月分類預算）。
            if !categoryBudgets.isEmpty {
                Section {
                    CategoryBudgetCard(showsWhenEmpty: false, isCard: false)
                        .listRowInsets(
                            EdgeInsets(top: Gap.cardPad, leading: Gap.cardPad, bottom: Gap.cardPad, trailing: Gap.cardPad)
                        )
                }
                .listSectionSpacing(Gap.group)
            }
            if let progress = model.savings {
                Section {
                    SavingsBar(progress: progress) { showSavings = true }
                        .listRowInsets(
                            EdgeInsets(top: Gap.group, leading: Gap.cardPad, bottom: Gap.group, trailing: Gap.cardPad)
                        )
                }
                .listSectionSpacing(Gap.group)
            }
            ForEach(sections) { section in
                Section {
                    ForEach(section.items) { item in
                        Button {
                            editing = item
                        } label: {
                            TxnRow(item: item)
                        }
                        .buttonStyle(.row)
                        // 長按改或刪（多米 2026-12-10）。
                        .contextMenu {
                            Button(Words.Ledger.edit, systemImage: "pencil") { editing = item }
                            Button(Words.Ledger.delete, systemImage: "trash", role: .destructive) { model.delete(item) }
                        }
                        .swipeActions(edge: .trailing, allowsFullSwipe: true) {
                            Button(role: .destructive) {
                                model.delete(item)
                            } label: {
                                Label(Words.Ledger.delete, systemImage: "trash")
                            }
                        }
                    }
                } header: {
                    DayHeader(section: section)
                }
            }
        }
        .ledgerList()
        .contentMargins(.top, 0, for: .scrollContent)
        .animation(reduceMotion ? Motion.changeReduced : Motion.change, value: sections)
    }
}

/// 一天的標題：日期粗、星期灰，右邊是小計。只有一筆的時候小計跟那筆一樣，不重複寫。
private struct DayHeader: View {
    @Environment(LedgerModel.self) private var model

    let section: DaySection

    var body: some View {
        let label = model.days.sectionLabel(for: section.day, today: model.today)
        // 字放大到一排放不下時，小計換到下一排。
        ViewThatFits(in: .horizontal) {
            HStack(alignment: .firstTextBaseline, spacing: Gap.item) {
                date(label)
                Spacer(minLength: Gap.item)
                totals
            }
            VStack(alignment: .leading, spacing: Gap.tight) {
                date(label)
                totals
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .textCase(nil)
        .listRowInsets(EdgeInsets(top: 0, leading: Gap.cardPad, bottom: Gap.item, trailing: Gap.cardPad))
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isHeader)
    }

    private func date(_ label: (title: String, detail: String)) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: Gap.item) {
            Text(label.title)
                .font(Typo.title3.font.monospacedDigit())
                .foregroundStyle(Theme.primaryText)
            Text(label.detail)
                .font(Typo.footnote.font.monospacedDigit())
                .foregroundStyle(Theme.secondaryText)
        }
        .lineLimit(1)
    }

    @ViewBuilder
    private var totals: some View {
        if section.items.count > 1 {
            HStack(alignment: .firstTextBaseline, spacing: Gap.item) {
                if section.incomeTotal > 0 {
                    Text(Money.listed(section.incomeTotal, type: .income)).foregroundStyle(Theme.income)
                }
                if section.expenseTotal > 0 {
                    Text(Words.Ledger.dayTotal(section.expenseTotal)).foregroundStyle(Theme.secondaryText)
                }
            }
            .font(Typo.subheadline.font.monospacedDigit())
            .lineLimit(1)
        }
    }
}

/// 一筆紀錄的列。
struct TxnRow: View {
    @Environment(LedgerModel.self) private var model

    let item: Txn
    /// 在分類明細裡要顯示日期，在每天的明細裡不用。
    var dayText: String?

    private var category: TxCategory { model.category(of: item) }

    @Environment(\.dynamicTypeSize) private var typeSize

    private var subtitle: String {
        var parts: [String] = []
        if let dayText { parts.append(dayText) }
        if !item.note.isEmpty, dayText == nil { parts.append(category.name) }
        if let source = AnalysisText.source(of: item) { parts.append(source) }
        return parts.joined(separator: " · ")
    }

    var body: some View {
        HStack(spacing: Gap.group) {
            CategoryIcon(category: category)
            VStack(alignment: .leading, spacing: Gap.tight) {
                Text(model.title(of: item))
                    .font(Typo.headline.font)
                    .foregroundStyle(Theme.primaryText)
                    .lineLimit(1)
                if !subtitle.isEmpty {
                    Text(subtitle)
                        .font(Typo.footnote.font)
                        .foregroundStyle(Theme.secondaryText)
                        // 字放大時日期和「一次性」會排不下，不限行數。
                        .lineLimit(typeSize.isAccessibilitySize ? nil : 1)
                }
            }
            Spacer(minLength: Gap.item)
            AmountText(
                text: Money.listed(item.amount, type: item.type),
                color: item.type == .income ? Theme.income : Theme.primaryText,
                font: Typo.headline.font
            )
        }
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
        .accessibilityLabel("\(model.title(of: item))，\(category.name)，\(item.type.label) \(Money.format(item.amount))")
    }
}

/// 分類色塊。顏色照大組，圖示照分類。
struct CategoryIcon: View {
    let category: TxCategory

    var body: some View {
        Image(systemName: category.icon)
            .font(Typo.body.font)
            // 色塊大小固定，圖示放大到這裡為止，不撐出去。
            .dynamicTypeSize(...DynamicTypeSize.xxLarge)
            .foregroundStyle(Theme.onTint)
            .frame(width: Theme.Part.badge, height: Theme.Part.badge)
            .background(
                Theme.tint(category.tint), in: RoundedRectangle(cornerRadius: Theme.badgeRadius, style: .continuous)
            )
            .accessibilityHidden(true)
    }
}

/// 提示條的位置。每個會動到紀錄的畫面底部放一個。
struct ToastSlot: View {
    @Environment(LedgerModel.self) private var model
    /// 三頁常駐，藏起來那頁的提示條不出來，免得同一則提示有兩條、復原按鈕有兩顆。
    @Environment(\.isCurrentPage) private var isCurrentPage

    var body: some View {
        Group {
            if isCurrentPage, let toast = model.toast {
                HStack(spacing: Gap.group) {
                    Text(toast.message)
                        .font(Typo.subheadline.font)
                        .foregroundStyle(Theme.primaryText)
                        .accessibilityIdentifier("toastText")
                    Spacer(minLength: 0)
                    if toast.undo != nil {
                        Button(Words.Ledger.undo) { model.undo(toast) }
                            .font(Typo.subheadline.font.weight(.semibold))
                            .frame(minHeight: Metric.touch)
                            .accessibilityIdentifier("undoButton")
                    }
                }
                .padding(.horizontal, Gap.cardPad)
                .frame(minHeight: Metric.field)
                .background(Theme.card, in: RoundedRectangle(cornerRadius: Theme.cardRadius, style: .continuous))
                // 提示條浮在內容上面。分析頁底下常常也是白卡，白疊白分不出來，看起來像字直接寫在圖上，
                // 所以加一圈細線和陰影，讓它看得出是浮起來的一張（深色時陰影看不到，靠細線）。
                .overlay {
                    RoundedRectangle(cornerRadius: Theme.cardRadius, style: .continuous)
                        .strokeBorder(Theme.separator, lineWidth: Metric.hairline)
                }
                .shadow(
                    color: DomyTokens.Neutral.shadow.opacity(DomyTokens.Elevation.level2.opacity),
                    radius: DomyTokens.Elevation.level2.radius,
                    y: DomyTokens.Elevation.level2.y
                )
                .transition(.opacity)
            }
        }
        .animation(Motion.change, value: model.toast)
    }
}
