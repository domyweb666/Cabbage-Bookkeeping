import FinanceCore
import SwiftUI

/// 水族館頁（白菜水族館第二段，多米 2026-12-20）。從左上選單「水族館」推進來。
/// 示意圖：docs/handoff/boards/V2BaicaiHome.png（顏色、字體照 app 現有的）。
/// 由上到下：對帳和珍珠那顆膠囊、飼料；日常缸一類一缸；固定缸；儲蓄深海；第三段的月結和訪客；圖鑑、造景兩個入口。
/// 最下面固定兩顆：調缸、記一筆。
struct AquariumView: View {
    /// 對帳視窗按了「我想起來了，自己補記」，等那個視窗收完再叫，由 RootView 直接打開記一筆。
    var onRemember: () -> Void = {}

    @Environment(LedgerModel.self) private var model
    @Environment(\.dynamicTypeSize) private var typeSize

    @State private var showReconcile = false
    @State private var showBudget = false
    @State private var showMove = false
    @State private var openFailed = false
    /// 對帳視窗收掉之後要不要接著打開記一筆。
    @State private var entryAfterReconcile = false

    private var center: AquariumCenter { .shared }

    var body: some View {
        Group {
            if model.loadFailed {
                EmptyMessage(title: Words.Failure.loadTitle, message: Words.Failure.loadMessage)
            } else {
                page
            }
        }
        .background(Theme.background.ignoresSafeArea())
        .navigationTitle(Words.Aquarium.pageTitle(Days.shortMonth(of: model.today)))
        .navigationBarTitleDisplayMode(.inline)
        .toolbar(.visible, for: .navigationBar)
        .sheet(isPresented: $showReconcile, onDismiss: reconcileClosed) {
            ReconcileSheet(onRemember: { entryAfterReconcile = true })
        }
        .sheet(isPresented: $showBudget) { BudgetSheet() }
        .sheet(isPresented: $showMove) { MoveSheet() }
        .alert(Words.Failure.saveTitle, isPresented: $openFailed) {
            Button(Words.ok, role: .cancel) {}
        } message: {
            Text(Words.Aquarium.openFailed)
        }
        // 先開始、算好，再推得進圖鑑：還沒開始的話一條魚都不會遇到。
        .onAppear {
            model.startAquarium()
            // 要排在開始之後：還沒開始的話不會有訪客。
            model.refreshAquariumMonth()
            center.check()
        }
        // 離開這一頁就當作都看過了，選單上的小紅點收掉。
        .onDisappear { center.markAllSeen() }
    }

    private var page: some View {
        let tanks = model.dailyTanks
        return ScrollView {
            VStack(alignment: .leading, spacing: Gap.group) {
                status
                daily(tanks)
                FixedTankCard(onOpen: { open(.fixed) })
                DeepTankCard(depth: center.snapshot.depth, onOpen: { open(.deep) })
                // 第三段：月結卡、訪客卡。
                AquariumExtras()
                entries
            }
            .padding(Gap.screenMargin)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .safeAreaInset(edge: .bottom, spacing: 0) { bottomBar(canMove: Self.movable(tanks).count > 1) }
    }

    /// 能調的缸：要是一類一缸、而且有訂預算。
    static func movable(_ tanks: [TankStatus]) -> [TankStatus] {
        tanks.filter { $0.category != nil && $0.hasBudget }
    }

    // MARK: - 最上面

    private var status: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: Gap.group) {
                pill
                Spacer(minLength: 0)
                feed
            }
            VStack(alignment: .leading, spacing: Gap.item) {
                pill
                feed
            }
        }
    }

    /// 「本週已對帳 · 珍珠 35」，點了打開對帳。
    private var pill: some View {
        let text = Words.Aquarium.status(reconciled: model.reconciledThisWeek, pearls: model.aquarium.pearls)
        return Button(action: openReconcile) {
            Text(text)
                .font(Typo.subheadline.font.weight(.medium).monospacedDigit())
                .foregroundStyle(Theme.accentStrong)
                .multilineTextAlignment(.leading)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.horizontal, Gap.cardPad)
                .padding(.vertical, Gap.item)
                .background(
                    Theme.accentSoft, in: RoundedRectangle(cornerRadius: Theme.cardRadius, style: .continuous)
                )
                // 看起來比較矮，按得到的範圍補到 44。
                .frame(minHeight: Metric.touch)
                .contentShape(Rectangle())
        }
        .buttonStyle(.press)
        .accessibilityLabel(text)
        .accessibilityHint(Words.Aquarium.statusHint)
        .accessibilityIdentifier("aquariumStatus")
    }

    private var feed: some View {
        AmountText(
            text: Words.AquariumDex.feed(model.aquarium.feed), value: model.aquarium.feed,
            color: Theme.secondaryText, font: Typo.subheadline.font
        )
        .accessibilityIdentifier("aquariumFeed")
    }

    // MARK: - 日常缸

    /// 一排兩缸。只有一缸、或字放很大時一排一缸。
    private func daily(_ tanks: [TankStatus]) -> some View {
        let single = tanks.count < 2 || typeSize.isAccessibilitySize
        let column = GridItem(.flexible(), spacing: Gap.group, alignment: .top)
        let columns = Array(repeating: column, count: single ? 1 : 2)
        let fish = model.aquarium.swimming(in: .daily)
        let decor = Decor.all.filter { model.aquarium.owns($0) }
        return LazyVGrid(columns: columns, spacing: Gap.group) {
            ForEach(tanks.indices, id: \.self) { index in
                TankCard(
                    status: tanks[index],
                    residents: AquariumShare.items(fish, tank: index, of: tanks.count),
                    decor: AquariumShare.items(decor, tank: index, of: tanks.count),
                    onBudget: { showBudget = true }
                )
            }
        }
    }

    // MARK: - 入口、底部

    private var entries: some View {
        VStack(spacing: 0) {
            NavigationLink {
                FishDexView()
            } label: {
                AquariumEntryRow(title: Words.AquariumDex.title, icon: "book")
            }
            .buttonStyle(.row)
            .accessibilityIdentifier("aquariumDex")
            RowDivider()
            NavigationLink {
                DecorShopView()
            } label: {
                AquariumEntryRow(title: Words.AquariumShop.title, icon: "leaf")
            }
            .buttonStyle(.row)
            .accessibilityIdentifier("aquariumDecor")
        }
        .padding(.horizontal, Gap.cardPad)
        .background(Theme.card, in: RoundedRectangle(cornerRadius: Theme.cardRadius, style: .continuous))
    }

    /// 調缸要有兩缸以上訂了預算才能按。字放大到一排放不下時，兩顆改成上下排。
    private func bottomBar(canMove: Bool) -> some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: Gap.group) {
                moveButton(canMove)
                entryButton
            }
            VStack(spacing: Gap.item) {
                entryButton
                moveButton(canMove)
            }
        }
        .padding(.horizontal, Gap.screenMargin)
        .padding(.vertical, Gap.group)
        .background(Theme.background)
    }

    private func moveButton(_ canMove: Bool) -> some View {
        Button {
            model.refreshToday()
            showMove = true
        } label: {
            AquariumSideLabel(title: Words.Aquarium.move)
        }
        .buttonStyle(.press)
        .disabled(!canMove)
        .accessibilityIdentifier("aquariumMove")
    }

    private var entryButton: some View {
        Button {
            EntryRequest.shared.ask()
        } label: {
            ReconcileButtonLabel(title: Words.Tab.entry)
        }
        .buttonStyle(.press)
        .accessibilityIdentifier("aquariumEntry")
    }

    // MARK: - 動作

    private func openReconcile() {
        // 對帳看的是今天：過了半夜沒關 app 的話先換日。
        model.refreshToday()
        showReconcile = true
    }

    private func reconcileClosed() {
        guard entryAfterReconcile else { return }
        entryAfterReconcile = false
        onRemember()
    }

    private func open(_ tank: SpecialTank) {
        if !model.openTank(tank) { openFailed = true }
    }
}
