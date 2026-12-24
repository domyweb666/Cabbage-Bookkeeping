import FinanceCore
import SwiftUI
import UIKit

/// 主畫面（主畫面 B，多米 2026-12-15）：主畫面就是明細。
/// 上面一條：左邊選單、中間月份（點了跳月曆查某一天）、右邊分析。下面是總額卡和每天的明細，
/// 最下面浮著一顆「記一筆」，再下面是橫幅廣告。
/// 兩本以上的帳多一顆換帳本；總額卡下面依序是水族館卡片和月結（MuseumHomeSlot）、存錢、「今天沒花錢」，有才出現。
/// 喊價（BidHomeSlot）、小魚缸（HomeTanksStrip）是舊的水族館，帶 -oldAquarium 才有。
struct LedgerView: View {
    @Environment(LedgerModel.self) private var model

    /// 打開左上選單、推進分析頁、彈出記一筆、去水族館頁，都交給外面的 RootView。
    private let onMenu: () -> Void
    private let onAnalysis: () -> Void
    private let onEntry: () -> Void
    private let onAquarium: () -> Void

    init(
        onMenu: @escaping () -> Void, onAnalysis: @escaping () -> Void, onEntry: @escaping () -> Void,
        onAquarium: @escaping () -> Void = {}
    ) {
        self.onMenu = onMenu
        self.onAnalysis = onAnalysis
        self.onEntry = onEntry
        self.onAquarium = onAquarium
    }

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    /// 設定頁的水族館開關。一動主畫面就跟著變，所以放在這裡讀。
    @AppStorage(GameLayer.storageKey) private var aquariumOn = true

    @State private var editing: Txn?
    @State private var showBudget = false
    @State private var showNewLedger = false
    @State private var showSavings = false
    @State private var showDayLookup = false
    @State private var bidSheet: BidSheetKind?
    /// 正在月結哪個月。視窗掛在整頁上（museumHome），結完那一列不見了視窗還在。
    @State private var closingMonth: MonthCloseTarget?
    /// 剛左滑刪掉、還在揉的那幾筆（刪之前的樣子）。資料當下就刪了、提示條也出來了；
    /// 清單多畫它們一下，揉完才拿掉（揉掉紙條，多米 2026-12-20 手感）。
    @State private var crumpling: [UUID: Txn] = [:]

    var body: some View {
        VStack(spacing: 0) {
            // 上面那條一定在：讀不出來時也要能打開選單（設定、匯出都在裡面）。
            topBar
            // 讀不出來的時候不顯示總數，0 元是錯的。
            if model.loadFailed {
                EmptyMessage(title: Words.Failure.loadTitle, message: Words.Failure.loadMessage)
            } else {
                // 最後一筆左滑刪掉時，等它揉完才換成空的樣子。
                if model.isEmpty, crumpling.isEmpty {
                    if MuseumLayer.shows(aquariumOn) {
                        // 多了一張水族館卡片，小手機、字放大時一頁放不下，要能捲。
                        ScrollView {
                            VStack(spacing: 0) { emptyPage }
                                .padding(.bottom, Gap.section)
                        }
                    } else {
                        emptyPage
                    }
                } else {
                    list
                }
            }
        }
        .background(Theme.background.ignoresSafeArea())
        // 最下面：提示條（刪一筆、改一筆後，含復原）、記一筆、橫幅廣告。
        // 記一筆浮在廣告上面；後面一層往上淡出，清單捲到這裡看得出被蓋住，不會跟按鈕疊在一起。
        // 清單會自己讓出這一塊的高度，最後一筆捲得到按鈕上面。
        .safeAreaInset(edge: .bottom, spacing: 0) {
            VStack(spacing: Gap.group) {
                VStack(spacing: Gap.group) {
                    ToastSlot()
                    EntryButton(action: onEntry)
                }
                .padding(.horizontal, Gap.screenMargin)
                .padding(.top, Gap.group)
                AdSlot()
            }
            .padding(.bottom, Gap.group)
            .background { EntryFade() }
        }
        .sheet(item: $editing) { EntrySheet(mode: .edit($0)) }
        .sheet(isPresented: $showBudget) { BudgetSheet() }
        .sheet(isPresented: $showNewLedger) { LedgerEditView(ledger: nil) }
        .sheet(isPresented: $showSavings) { savingsSheet }
        .sheet(isPresented: $showDayLookup) { DayLookupSheet() }
        .bidSheets($bidSheet)
        .museumHome(closing: $closingMonth, onAquarium: onAquarium)
    }

    /// 一筆紀錄都沒有時，由上到下。
    @ViewBuilder
    private var emptyPage: some View {
        summary
            .card()
            .padding(.horizontal, Gap.screenMargin)
        BidHomeSlot(.page, sheet: $bidSheet, onAquarium: onAquarium)
        if !tanks.isEmpty {
            tanksStrip
                .card()
                .padding(.horizontal, Gap.screenMargin)
                .padding(.top, Gap.group)
        }
        MuseumHomeSlot(place: .page, closing: $closingMonth, onAquarium: onAquarium)
        if let progress = model.savings {
            SavingsBar(progress: progress) { showSavings = true }
                .card()
                .padding(.horizontal, Gap.screenMargin)
                .padding(.top, Gap.group)
        }
        MuseumNoSpendSlot(place: .page)
        // 按過「今天沒花錢」就不再叫人記一筆（草稿 B）。
        if !MuseumLayer.shows(aquariumOn) || model.museumNoSpend != .done {
            EmptyMessage(title: Words.Ledger.emptyTitle, message: Words.Ledger.emptyMessage)
                .padding(.top, MuseumLayer.shows(aquariumOn) ? Gap.section : 0)
        }
    }

    /// 上面那條固定不捲，總額那張卡跟著清單捲。兩本以上時下面多一顆換帳本。
    private var topBar: some View {
        VStack(alignment: .leading, spacing: Gap.item) {
            HomeTopBar(onMenu: onMenu, onMonth: openDayLookup, onAnalysis: onAnalysis)
            if model.hasManyLedgers, !model.loadFailed {
                LedgerChip { showNewLedger = true }
                    .padding(.horizontal, Gap.screenMargin)
            }
        }
        .padding(.bottom, Gap.group)
    }

    private func openDayLookup() {
        model.refreshToday()
        showDayLookup = true
    }

    /// 總額卡。有訂預算：還能花或超出多少、用掉多少的一條、改預算（HomeBudgetCard，多米 2026-12-15）。
    /// 還沒訂：右邊是訂預算的入口。一筆紀錄都沒有也沒訂預算：只放本月支出。
    @ViewBuilder
    private var summary: some View {
        let report = model.home
        if let budget = report.budget {
            HomeBudgetCard(
                expense: report.expense, status: budget, settlesLate: justAdded,
                // 那一筆有對應的缸就晃那一缸，線只換顏色；沒有缸（水族館關著也是）照舊晃線。
                sloshesLine: { model.stripTouched(in: tanks) == nil }
            ) { showBudget = true }
        } else if !model.isEmpty {
            summaryWithoutBudget(report)
        } else {
            spokenTotal(report)
                .frame(maxWidth: .infinity, alignment: .leading)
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

    private func caption(_ text: String) -> some View {
        Text(text)
            .font(Typo.subheadline.font)
            .foregroundStyle(Theme.secondaryText)
    }

    private func monthAmount(_ report: HomeFigures) -> some View {
        AmountText(
            text: Money.format(report.expense), value: report.expense, font: Typo.title1.font, settlesLate: justAdded
        )
        .lineLimit(1)
        .minimumScaleFactor(0.6)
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
        let sections = shownSections
        return List {
            Section {
                summary.listRowInsets(
                    EdgeInsets(top: Gap.cardPad, leading: Gap.cardPad, bottom: Gap.cardPad, trailing: Gap.cardPad)
                )
            }
            BidHomeSlot(.list, sheet: $bidSheet, onAquarium: onAquarium)
            if !tanks.isEmpty {
                Section {
                    tanksStrip
                        .listRowInsets(
                            EdgeInsets(top: Gap.group, leading: Gap.cardPad, bottom: Gap.group, trailing: Gap.cardPad)
                        )
                }
                .listSectionSpacing(Gap.group)
            }
            MuseumHomeSlot(place: .list, closing: $closingMonth, onAquarium: onAquarium)
            if let progress = model.savings {
                Section {
                    SavingsBar(progress: progress) { showSavings = true }
                        .listRowInsets(
                            EdgeInsets(top: Gap.group, leading: Gap.cardPad, bottom: Gap.group, trailing: Gap.cardPad)
                        )
                }
                .listSectionSpacing(Gap.group)
            }
            MuseumNoSpendSlot(place: .list)
            ForEach(sections) { section in
                Section {
                    ForEach(section.items) { item in
                        row(item)
                            .moveActions(item, in: section, model: model)
                    }
                    // 按住一筆可以拖到同一天的別的位置（多米 2026-12-15）。只在同一天裡換，不會拖到別天。
                    .onMove { source, destination in
                        model.move(in: section.day, from: source, to: destination)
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

    /// 明細的一列：點了改，左滑刪除。
    private func row(_ item: Txn) -> some View {
        let crumpled = crumpling[item.id] != nil
        return Button {
            editing = item
        } label: {
            TxnRow(item: item, isFresh: isFresh(item))
                .modifier(Crumple(active: crumpled))
        }
        .buttonStyle(.row)
        // 還在揉的那一列已經刪了，不能點、讀屏也不念。
        .allowsHitTesting(!crumpled)
        .accessibilityHidden(crumpled)
        .swipeActions(edge: .trailing, allowsFullSwipe: true) {
            // 不用 role: .destructive：系統會自己把那一列滑走收掉，就看不到揉的那一下。
            // 底色照樣用警示色，滑到底一樣直接刪。
            Button {
                swipeDelete(item)
            } label: {
                Label(Words.Ledger.delete, systemImage: "trash")
            }
            .tint(Theme.destructive)
        }
    }
}

// MARK: - 手感（多米 2026-12-20，零件在 LedgerFeel.swift）

extension LedgerView {
    /// 總額卡下面那一條要畫的缸。水族館關著、或一缸預算都沒訂，就是空的，那一條不出現。
    private var tanks: [TankStatus] { model.stripTanks(on: aquariumOn) }

    private var tanksStrip: some View {
        HomeTanksStrip(tanks: tanks, leaving: Array(crumpling.values), action: onAquarium)
    }

    /// 提示條是不是「剛記下一筆」那一則。是的話，總額卡上的數字等記一筆的視窗收掉才滾（掉進今天）。
    private var justAdded: Bool { model.toast?.addedId != nil }

    /// 這一列是不是剛記下、要「掉進今天」的那一筆：提示條還是它的「記好了」，而且是這幾秒內記的。
    /// 補記的大概、連續記帳記的也算；復原放回來的、開 app 自動記的固定支出不算。
    /// 有對應的缸時改成一條魚游進缸裡，這一列直接在位置上。
    private func isFresh(_ item: Txn) -> Bool {
        model.toast?.addedId == item.id && Date().timeIntervalSince(item.createdAt) < Motion.dropWindow
            && model.stripTank(of: item, in: tanks) == nil
    }

    /// 清單上畫的每一天：還在揉的那幾筆先放回原來的位置，其他照 model 的。
    private var shownSections: [DaySection] {
        guard !crumpling.isEmpty else { return model.sections }
        return Timeline.sections(from: model.transactions.map { crumpling[$0.id] ?? $0 })
    }

    /// 左滑刪除：資料馬上刪、提示條（含復原）馬上出來；那一列多留一下揉成一團，揉完清單才把它拿掉。
    /// 減少動態時不揉，跟以前一樣直接拿掉。
    private func swipeDelete(_ item: Txn) {
        guard crumpling[item.id] == nil else { return }
        guard !reduceMotion else {
            model.delete(item)
            return
        }
        crumpling[item.id] = item
        model.delete(item)
        Task {
            try? await Task.sleep(for: .seconds(Motion.crumpleSeconds))
            crumpling[item.id] = nil
        }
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
    /// 剛記下的那一筆，要「掉進今天」（Landing）。只有主畫面的明細會給。
    var isFresh = false

    private var category: TxCategory { model.category(of: item) }

    @Environment(\.dynamicTypeSize) private var typeSize

    /// 共用帳本裡別人記的，寫是誰。自己記的、沒共用的帳本是 nil。
    private var writer: String? { SharedLedgers.shared.writer(of: item).map(Words.Shared.wrote) }

    private var subtitle: String {
        var parts: [String] = []
        if let dayText { parts.append(dayText) }
        if !item.note.isEmpty, dayText == nil { parts.append(category.name) }
        if let source = AnalysisText.source(of: item) { parts.append(source) }
        // 每年固定的一定是一次性，不重複寫。
        if item.isOneOff, item.fixed?.isYearly != true { parts.append(Words.Ledger.oneOff) }
        if let writer { parts.append(writer) }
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
        .modifier(Landing(isFresh: isFresh))
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
        .accessibilityLabel(
            ["\(model.title(of: item))，\(category.name)，\(item.type.label) \(Money.format(item.amount))", writer]
                .compactMap { $0 }.joined(separator: "，")
        )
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
    /// 主畫面被別的頁推到後面時，它的提示條不出來，免得同一則提示有兩條、復原按鈕有兩顆。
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
