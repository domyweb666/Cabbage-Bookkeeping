import FinanceCore
import SwiftUI

/// 水族館頁（白菜水族館第二段，多米 2026-12-20）。從左上選單「水族館」推進來。
/// 2026-12-22 從卡片清單改成地圖「往下潛的海」（docs/水族館地圖佈局規劃-2026-12-22.md，示意圖 design/aquarium/map_a.png）。
/// 最上面固定薄薄一條：對帳和珍珠那顆膠囊、飼料。中間是一張直的海（AquariumMap），往下捲就是下潛。
/// 最下面固定兩顆：調缸、記一筆。點一座缸升起小卡（TankPeekCard），按「進去看」推進缸內頁（TankInsideView）。
struct AquariumView: View {
    /// 對帳視窗按了「我想起來了，自己補記」，等那個視窗收完再叫，由 RootView 直接打開記一筆。
    var onRemember: () -> Void = {}

    @Environment(LedgerModel.self) private var model

    @State private var showReconcile = false
    @State private var showBudget = false
    @State private var showMove = false
    @State private var openFailed = false
    /// 對帳視窗收掉之後要不要接著打開記一筆。
    @State private var entryAfterReconcile = false
    /// 點了哪一座缸，小卡開著。
    @State private var peek: TankPeek?
    /// 小卡上按了什麼。等小卡收完才做，兩個視窗才不會疊在一起。
    @State private var afterPeek: TankPeekAction?
    /// 推進哪一缸的缸內頁。
    @State private var inside: TankPeek?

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
        // 海的顏色淺色深色都一樣，導覽列一直鋪頁面的底色，標題才不會壓在海上看不清楚。
        .toolbarBackground(Theme.background, for: .navigationBar)
        .toolbarBackground(.visible, for: .navigationBar)
        .navigationDestination(item: $inside) { TankInsideView(tankID: $0.id) }
        .sheet(item: $peek, onDismiss: peekClosed) { picked in
            TankPeekCard(tankID: picked.id, onPick: { afterPeek = $0 })
        }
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
            AquariumMap(
                tanks: tanks,
                depth: center.snapshot.depth,
                onTank: { peek = TankPeek(id: $0.id) },
                onBudget: { showBudget = true },
                onOpen: { open($0) }
            )
        }
        // 捲過頭的時候，上面露出來的是天空，下面是海底。
        .background {
            VStack(spacing: 0) {
                Theme.mapSky
                Theme.mapAbyss
            }
        }
        .safeAreaInset(edge: .top, spacing: 0) { topBar }
        .safeAreaInset(edge: .bottom, spacing: 0) { bottomBar(canMove: Self.movable(tanks).count > 1) }
    }

    /// 能調的缸：要是一類一缸、而且有訂預算。
    static func movable(_ tanks: [TankStatus]) -> [TankStatus] {
        tanks.filter { $0.category != nil && $0.hasBudget }
    }

    // MARK: - 最上面

    /// 固定在最上面的薄薄一條，地圖在它下面捲。
    private var topBar: some View {
        status
            .padding(.horizontal, Gap.screenMargin)
            .padding(.vertical, Gap.item)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Theme.background)
    }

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

    // MARK: - 底部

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

    /// 小卡收完了：按了「進去看」就推進缸內頁，按了「調缸」就打開調缸。直接拉掉的話什麼都不做。
    private func peekClosed() {
        guard let action = afterPeek else { return }
        afterPeek = nil
        switch action {
        case .enter(let id):
            inside = TankPeek(id: id)
        case .move:
            model.refreshToday()
            showMove = true
        }
    }

    private func open(_ tank: SpecialTank) {
        if !model.openTank(tank) { openFailed = true }
    }
}
