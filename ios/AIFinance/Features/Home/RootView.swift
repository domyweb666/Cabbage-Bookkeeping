import FinanceCore
import SwiftUI
import UIKit
import VeggieKit

extension EnvironmentValues {
    /// 這一頁是不是現在看得到的那頁。主畫面被別的頁推到後面時是 false，
    /// 用它關掉只該出現一次的東西（提示條、廣告），免得同一則提示有兩條、復原按鈕有兩顆。
    @Entry var isCurrentPage = true
}

/// 整個 app 的骨架（主畫面 B，多米 2026-12-15 選的）：沒有分頁列，一個主畫面就是明細。
/// - 左上選單：明細、水族館（設定頁可以關掉）、分析、預算、對帳、成就、固定支出、常用分類、存錢，分隔線下面是設定。
///   點了推進那一頁（預算、對帳是彈出視窗）。
/// - 右上分析：直接推進分析頁。
/// - 底部「記一筆」：彈出記一筆視窗，記下後回到主畫面。
/// 開 app 自動彈記一筆（2026-11-27）；退到背景再回來，不管隔多久也彈（多米 2026-12-22：每次打開都要）。
/// 小工具、控制中心（baicai://entry）也是彈這個。
struct RootView: View {
    @Environment(LedgerModel.self) private var model
    @Environment(\.scenePhase) private var scenePhase

    /// 主畫面上面推了哪些頁。空的就是停在主畫面。
    @State private var route: [MenuRoute] = []
    @State private var menuOpen = false
    @State private var showEntry = false
    @State private var showBudget = false
    @State private var showReconcile = false
    /// 對帳視窗按了「我想起來了，自己補記」：等對帳視窗收掉，再打開記一筆。
    @State private var entryAfterReconcile = false
    /// 有沒有退到背景過。退過再回來就是「重新打開」，自動彈記一筆。
    /// 只拉下通知中心、控制中心不算（那是 inactive，不是 background）。
    @State private var wentToBackground = false

    var body: some View {
        NavigationStack(path: $route) {
            LedgerView(
                onMenu: { menuOpen = true },
                onAnalysis: { route.append(.analysis) },
                onEntry: { EntryRequest.shared.ask() },
                onAquarium: { route.append(.aquarium) }
            )
            .environment(\.isCurrentPage, route.isEmpty)
            // 推進去的頁左上角回來的按鈕寫「明細」。主畫面自己有上面那一條，不要系統的導覽列。
            .navigationTitle(Words.Tab.ledger)
            .toolbar(.hidden, for: .navigationBar)
            .navigationDestination(for: MenuRoute.self) { page($0) }
        }
        // 設定頁和它推進去的頁（蔬菜家族）都要這個樣式。
        .veggieStyle(.baicai)
        // 選單打開時，後面的主畫面不讓讀屏念（選單自己也標成 isModal）。
        .accessibilityHidden(menuOpen)
        .overlay { SideMenu(isOpen: $menuOpen, onPick: pick) }
        // 系統標準的彈出視窗，轉場不自己寫。記下後回到主畫面。
        .sheet(isPresented: $showEntry) {
            EntrySheet(mode: .new) { route.removeAll() }
        }
        .sheet(isPresented: $showBudget) { BudgetSheet() }
        .sheet(isPresented: $showReconcile, onDismiss: reconcileClosed) {
            ReconcileSheet(onRemember: { entryAfterReconcile = true })
        }
        .onAppear {
            // 水族館：資料變了就換日、補今天的材料。關掉時什麼都不做。
            AquariumCenter.shared.start(model)
            if AppConfig.current.autoEntry, !model.loadFailed { EntryRequest.shared.ask() }
            // 開 app 這一次不做動畫：冷啟動時畫面還在建，升起來的動畫一定掉格。
            // 打開 app，記一筆就已經在那裡（多米 2026-12-15）。之後從背景回來、點記一筆的照常有動畫。
            openEntryIfAsked(animated: false)
        }
        // 開 app 時問一次支援對話有沒有新回覆；之後回到前景在下面 scenePhase 那裡問
        .task { await SupportChatSetup.refreshUnread() }
        .onChange(of: EntryRequest.shared.asked) { _, asked in
            if asked { openEntryIfAsked() }
        }
        .onChange(of: scenePhase) { _, phase in
            switch phase {
            case .background:
                wentToBackground = true
            case .active:
                model.refreshToday()
                // 問一次支援對話有沒有新回覆（還沒送過訊息就不連網）
                Task { await SupportChatSetup.refreshUnread() }
                if wentToBackground, AppConfig.current.autoEntry, !model.loadFailed {
                    EntryRequest.shared.ask()
                }
                wentToBackground = false
            default:
                break
            }
        }
    }

    /// 選單推進去的頁。常用分類、固定支出、存錢、成就只從選單進（設定頁不再重複放，2026-12-22）。
    @ViewBuilder
    private func page(_ target: MenuRoute) -> some View {
        switch target {
        case .aquarium:
            if MuseumLayer.isOn {
                MuseumView(onEntry: { EntryRequest.shared.ask() })
            } else {
                AquariumView(onRemember: openEntryNow)
            }
        case .analysis: AnalysisView()
        case .achievements: AchievementsView()
        case .fixed: FixedListView()
        case .categories: CategoryPickerView(showsDone: false)
        case .savings: SavingsPage()
        case .settings: SettingsView()
        }
    }

    /// 點選單的一項：選單收回去，同時換到那一頁（預算是彈出視窗，明細就是主畫面）。
    private func pick(_ item: MenuItem) {
        if let target = item.route {
            // 選單收回去的時候，後面直接換成那一頁，不再多一段從右邊推進來的動畫（一個東西只准一段動，準則 3-23）。
            // 寫明是 SwiftUI 的 Transaction，免得跟別的套件的同名型別搞混。
            var quiet = SwiftUI.Transaction()
            quiet.disablesAnimations = true
            withTransaction(quiet) { route = [target] }
        }
        withAnimation(Motion.sideMenu) { menuOpen = false }
        if item == .budget { showBudget = true }
        if item == .reconcile {
            // 對帳看的是今天：過了半夜沒關 app 的話先換日。
            model.refreshToday()
            showReconcile = true
        }
    }

    /// 對帳視窗收掉了。剛才按的是「自己補記」就接著打開記一筆。
    /// 不走 EntryRequest：它看到還有視窗開著會整個不開，這裡是等視窗收完才來的，直接開。
    private func reconcileClosed() {
        guard entryAfterReconcile else { return }
        entryAfterReconcile = false
        openEntryNow()
    }

    /// 視窗剛收完，直接打開記一筆。水族館頁上的對帳視窗收掉之後也走這裡。
    private func openEntryNow() {
        model.refreshToday()
        showEntry = true
    }

    /// 要開記一筆（開 app、小工具、控制中心、主畫面的記一筆）。已經有別的畫面開著就不打斷，免得填到一半的不見。
    /// animated 是 false 的時候直接出現，不做升起來的動畫（只有開 app 那一次）。
    private func openEntryIfAsked(animated: Bool = true) {
        let request = EntryRequest.shared
        guard request.asked else { return }
        request.asked = false
        guard !showEntry, !hasPresentedScreen else { return }
        model.refreshToday()
        // 選單開著就順手收起來，記完回來不會還蓋著。
        menuOpen = false
        guard !animated else {
            showEntry = true
            return
        }
        var quiet = SwiftUI.Transaction()
        quiet.disablesAnimations = true
        withTransaction(quiet) { showEntry = true }
    }

    private var hasPresentedScreen: Bool {
        UIApplication.shared.connectedScenes
            .compactMap { $0 as? UIWindowScene }
            .flatMap(\.windows)
            .contains { $0.rootViewController?.presentedViewController != nil }
    }
}
