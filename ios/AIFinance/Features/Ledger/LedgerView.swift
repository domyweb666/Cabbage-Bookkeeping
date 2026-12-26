import FinanceCore
import SwiftUI
import UIKit

/// 帳本分頁：總額卡和每天的明細。
/// 最上面是資源列（ResourceBar，水族館開著才有），再來一條：左邊月份（點了跳月曆查某一天）和現在是哪一本帳
/// （點了換帳本）、右邊月曆、分析和設定。最下面浮著分頁列（RootTabBar）。總額卡下面是存錢。
/// 水族館開著時，每天的標題有那天拿到的材料和門票，這個月沒記的日子有一列「這天沒記，館沒開」。
/// 對帳、月結、「今天沒花錢」在館的今天卡（MuseumTodayCard）上，不在這一頁。
/// 喊價（BidHomeSlot）、小魚缸（HomeTanksStrip）是舊的水族館，帶 -oldAquarium 才有。
struct LedgerView: View {
    @Environment(LedgerModel.self) private var model

    /// 分頁列有沒有水族館那一格。
    private let showsMuseum: Bool
    /// 推進設定頁、推進分析頁、彈出記一筆、換到水族館分頁，都交給外面的 RootView。
    private let onSettings: () -> Void
    private let onAnalysis: () -> Void
    private let onEntry: () -> Void
    private let onAquarium: () -> Void

    init(
        showsMuseum: Bool, onSettings: @escaping () -> Void, onAnalysis: @escaping () -> Void,
        onEntry: @escaping () -> Void, onAquarium: @escaping () -> Void
    ) {
        self.showsMuseum = showsMuseum
        self.onSettings = onSettings
        self.onAnalysis = onAnalysis
        self.onEntry = onEntry
        self.onAquarium = onAquarium
    }

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.isCurrentPage) private var isCurrentPage
    /// 設定頁的水族館開關。一動主畫面就跟著變，所以放在這裡讀。
    @AppStorage(GameLayer.storageKey) private var aquariumOn = true

    @State private var editing: Txn?
    @State private var showBudget = false
    @State private var showLedgers = false
    @State private var showSavings = false
    @State private var showDayLookup = false
    @State private var bidSheet: BidSheetKind?
    /// 共用帳本總額卡上面那一條分帳，沒有人要給誰是 nil。算和打開都在 LedgerSplitBar.swift。
    @State private var splitLine: LedgerSplitLine?
    @State private var opensSplit = false
    /// 剛左滑刪掉、還在揉的那幾筆（刪之前的樣子）。資料當下就刪了、提示條也出來了；
    /// 清單多畫它們一下，揉完才拿掉（揉掉紙條，多米 2026-12-20 手感）。
    @State private var crumpling: [UUID: Txn] = [:]

    var body: some View {
        VStack(spacing: 0) {
            // 上面那條一定在：讀不出來時也要能打開設定（匯出在裡面）。
            topBar
            // 讀不出來的時候不顯示總數，0 元是錯的。
            if model.loadFailed {
                EmptyMessage(title: Words.Failure.loadTitle, message: Words.Failure.loadMessage)
            } else {
                // 最後一筆左滑刪掉時，等它揉完才換成空的樣子。
                if model.isEmpty, crumpling.isEmpty {
                    if MuseumLayer.shows(aquariumOn) {
                        // 多了資源列，小手機、字放大時一頁放不下，要能捲。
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
        // 最下面：提示條（刪一筆、改一筆後，含復原）、分頁列。
        // 後面一層往上淡出，清單捲到這裡看得出被蓋住，不會跟分頁列疊在一起。
        // 清單會自己讓出這一塊的高度，最後一筆捲得到分頁列上面。
        .safeAreaInset(edge: .bottom, spacing: 0) {
            VStack(spacing: Gap.group) {
                // 預算視窗裡的固定支出、換帳本的視窗自己有提示條，這條先收著，復原才不會有兩顆。
                ToastSlot().environment(\.isCurrentPage, isCurrentPage && !showBudget && !showLedgers)
                RootTabBar(tab: .ledger, showsMuseum: showsMuseum, onPick: pick, onEntry: onEntry)
            }
            .padding(.horizontal, Gap.screenMargin)
            .padding(.vertical, Gap.group)
            .background { EntryFade() }
        }
        // 彈出視窗裡的鍵盤不要把後面的分頁列頂上來。
        .ignoresSafeArea(.keyboard, edges: .bottom)
        .sheet(item: $editing) { EntrySheet(mode: .edit($0)) }
        .sheet(isPresented: $showBudget) { BudgetSheet() }
        .sheet(isPresented: $showLedgers) { LedgerSwitchSheet() }
        .sheet(isPresented: $showSavings) { savingsSheet }
        .sheet(isPresented: $showDayLookup) { DayLookupSheet() }
        .bidSheets($bidSheet)
        .ledgerSplit($splitLine, opens: $opensSplit)
    }

    private func pick(_ tab: RootTab) {
        if tab == .museum { onAquarium() }
    }

    /// 一筆紀錄都沒有時，由上到下。
    @ViewBuilder
    private var emptyPage: some View {
        summary
            .card()
            .padding(.horizontal, Gap.screenMargin)
        TravelHomeSlot(place: .page)
        BidHomeSlot(.page, sheet: $bidSheet, onAquarium: onAquarium)
        if !tanks.isEmpty {
            tanksStrip
                .card()
                .padding(.horizontal, Gap.screenMargin)
                .padding(.top, Gap.group)
        }
        savingsRow
            .card()
            .padding(.horizontal, Gap.screenMargin)
            .padding(.top, Gap.group)
        // 按過「今天沒花錢」就不再叫人記一筆（草稿 B）。
        if !MuseumLayer.shows(aquariumOn) || model.museumNoSpend != .done {
            EmptyMessage(title: Words.Ledger.emptyTitle, message: Words.Ledger.emptyMessage)
                .padding(.top, MuseumLayer.shows(aquariumOn) ? Gap.section : 0)
        }
    }

    /// 上面這幾排固定不捲，總額那張卡跟著清單捲。
    private var topBar: some View {
        VStack(alignment: .leading, spacing: Gap.item) {
            if MuseumLayer.shows(aquariumOn), !model.loadFailed {
                ResourceBar(state: model.museum)
                    .padding(.horizontal, Theme.Part.hallEdge)
            }
            HomeTopBar(
                onMonth: openDayLookup, onLedger: { showLedgers = true }, onAnalysis: onAnalysis, onSettings: onSettings
            )
        }
        .padding(.bottom, Gap.group)
    }

    private func openDayLookup() {
        model.refreshToday()
        showDayLookup = true
    }

    /// 總額卡。有訂預算：還能花或超出多少、用掉多少的一條、改預算（HomeBudgetCard，多米 2026-12-15）。
    /// 還沒訂：右邊是訂預算的入口，一筆紀錄都沒有時也在（預算和固定支出只從這裡進）。
    @ViewBuilder
    private var summary: some View {
        let report = model.home
        if let budget = report.budget {
            HomeBudgetCard(
                expense: report.expense, status: budget, settlesLate: justAdded,
                // 那一筆有對應的缸就晃那一缸，線只換顏色；沒有缸（水族館關著也是）照舊晃線。
                sloshesLine: { model.stripTouched(in: tanks) == nil }
            ) { showBudget = true }
        } else {
            summaryWithoutBudget(report)
        }
    }

    /// 還沒訂預算：右邊是訂預算的入口。
    private func summaryWithoutBudget(_ report: HomeFigures) -> some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: Gap.group) {
                spokenTotal(report).fixedSize(horizontal: true, vertical: false)
                Spacer(minLength: 0)
                budgetButton.fixedSize(horizontal: true, vertical: false)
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

    /// 存錢那一條。還沒開始存的人看到的是一列入口。
    @ViewBuilder
    private var savingsRow: some View {
        if let progress = model.savings {
            SavingsBar(progress: progress) { showSavings = true }
        } else {
            SavingsEntryRow { showSavings = true }
        }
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
        let items = MuseumLayer.shows(aquariumOn)
            ? model.ledgerDays(sections) : sections.map { LedgerDayItem.section($0) }
        return List {
            // 剛換帳本的那一下還是上一本的，先不畫。
            if let splitLine, splitLine.ledger == model.currentLedgerId {
                Section {
                    LedgerSplitBar(line: splitLine) { opensSplit = true }
                        .listRowInsets(
                            EdgeInsets(top: Gap.group, leading: Gap.cardPad, bottom: Gap.group, trailing: Gap.cardPad)
                        )
                }
                .listRowBackground(Theme.card)
                .listSectionSpacing(Gap.group)
            }
            Section {
                summary.listRowInsets(
                    EdgeInsets(top: Gap.cardPad, leading: Gap.cardPad, bottom: Gap.cardPad, trailing: Gap.cardPad)
                )
            }
            .listRowBackground(Theme.card)
            TravelHomeSlot(place: .list)
            BidHomeSlot(.list, sheet: $bidSheet, onAquarium: onAquarium)
            if !tanks.isEmpty {
                Section {
                    tanksStrip
                        .listRowInsets(
                            EdgeInsets(top: Gap.group, leading: Gap.cardPad, bottom: Gap.group, trailing: Gap.cardPad)
                        )
                }
                .listRowBackground(Theme.card)
                .listSectionSpacing(Gap.group)
            }
            Section {
                savingsRow
                    .listRowInsets(
                        EdgeInsets(top: Gap.group, leading: Gap.cardPad, bottom: Gap.group, trailing: Gap.cardPad)
                    )
            }
            .listRowBackground(Theme.card)
            .listSectionSpacing(Gap.group)
            ForEach(items) { item in
                switch item {
                case .section(let section): daySection(section)
                case .quiet(let run): quietSection(run)
                }
            }
        }
        .ledgerList()
        .contentMargins(.top, 0, for: .scrollContent)
        .animation(reduceMotion ? Motion.changeReduced : Motion.change, value: items)
    }

    private func daySection(_ section: DaySection) -> some View {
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
        .listRowBackground(Theme.card)
    }

    /// 沒有帳的一天（連著幾天就合成一列），虛線框自己畫，不要清單的白底。
    private func quietSection(_ run: LedgerQuietRun) -> some View {
        Section {
            LedgerQuietRow(run: run)
                .listRowInsets(EdgeInsets())
                .listRowBackground(Color.clear)
                .listRowSeparator(.hidden)
        }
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
