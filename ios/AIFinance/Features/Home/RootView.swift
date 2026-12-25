import FinanceCore
import SwiftUI
import UIKit
import VeggieKit

extension EnvironmentValues {
    /// 這一頁是不是現在看得到的那頁。帳本被別的頁推到後面時是 false，
    /// 用它關掉只該出現一次的東西（提示條），免得同一則提示有兩條、復原按鈕有兩顆。
    @Entry var isCurrentPage = true
}

/// 整個 app 的骨架（多米 2026-12-25 介面重新規劃）：底部三格，水族館、記一筆、帳本。一打開是水族館。
/// - 水族館關著時（設定頁的開關），一打開是帳本，分頁列只剩記一筆和帳本。
/// - 分析、設定從帳本右上推進去；預算、存錢從帳本彈出來；對帳在設定頁；成就在館的收藏裡。
/// - 記一筆：彈出視窗，記下後留在原本那一頁。
/// 開 app 自動彈記一筆（2026-11-27）；退到背景再回來，不管隔多久也彈（多米 2026-12-22：每次打開都要）。
/// 小工具、控制中心（baicai://entry）也是彈這個。
struct RootView: View {
    @Environment(LedgerModel.self) private var model
    @Environment(\.scenePhase) private var scenePhase
    /// 設定頁的水族館開關，一動分頁列就跟著變。
    @AppStorage(GameLayer.storageKey) private var aquariumOn = true

    /// 帶 -oldAquarium 的舊水族館也從帳本開始。
    @State private var tab: RootTab = MuseumLayer.isOn ? .museum : .ledger
    /// 帳本上面推了哪些頁。空的就是停在帳本。
    @State private var ledgerRoute: [MenuRoute] = []
    @State private var showEntry = false
    @State private var showReconcile = false
    /// 正在月結哪個月。
    @State private var closingMonth: MonthCloseTarget?
    /// 對帳視窗按了「我想起來了，自己補記」：等對帳視窗收掉，再打開記一筆。
    @State private var entryAfterReconcile = false
    /// 有沒有退到背景過。退過再回來就是「重新打開」，自動彈記一筆。
    /// 只拉下通知中心、控制中心不算（那是 inactive，不是 background）。
    @State private var wentToBackground = false

    /// 紀錄讀不出來時沒有館可以看，只留帳本，那裡會說明。
    private var showsMuseum: Bool { GameLayer.shows(aquariumOn) && !model.loadFailed }
    private var current: RootTab { showsMuseum ? tab : .ledger }

    var body: some View {
        root
            // 設定頁和它推進去的頁（蔬菜家族）都要這個樣式。
            .veggieStyle(.baicai)
            .environment(\.openReconcile, openReconcile)
            .environment(\.closeMonth, { closingMonth = MonthCloseTarget(month: $0) })
            .museumHome(
                closing: $closingMonth, isHome: current == .museum || ledgerRoute.isEmpty, onAquarium: { go(.museum) }
            )
            // 系統標準的彈出視窗，轉場不自己寫。記下後留在原本那一頁。
            .sheet(isPresented: $showEntry) { EntrySheet(mode: .new) }
            .sheet(isPresented: $showReconcile, onDismiss: reconcileClosed) {
                ReconcileSheet(onRemember: { entryAfterReconcile = true })
            }
            // 在設定頁關掉水族館：之後再打開也留在帳本，不會突然跳走。
            .onChange(of: aquariumOn) { _, isOn in
                if !isOn { tab = .ledger }
            }
            .onAppear {
                // 紀錄讀不出來時停在帳本。之後在設定頁清掉全部資料，才不會突然跳去館。
                if model.loadFailed { tab = .ledger }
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

    /// 只掛現在那一頁：立體的館離開分頁就整個拆掉，不用另外管暫停。
    /// 外面一定要包這層 ZStack：body 的 onAppear、視窗都掛在它上面，換分頁時才不會重跑一次、又自動彈出記一筆。
    private var root: some View {
        ZStack {
            switch current {
            case .museum:
                NavigationStack { museumRoot }
            case .ledger:
                NavigationStack(path: $ledgerRoute) { ledgerRoot }
            }
        }
    }

    private var ledgerRoot: some View {
        LedgerView(
            showsMuseum: showsMuseum,
            onSettings: { ledgerRoute.append(.settings) },
            onAnalysis: { ledgerRoute.append(.analysis) },
            onEntry: { EntryRequest.shared.ask() },
            onAquarium: { go(.museum) }
        )
        .environment(\.isCurrentPage, ledgerRoute.isEmpty)
        // 推進去的頁左上角回來的按鈕寫「帳本」。這一頁自己有上面那一條，不要系統的導覽列。
        .navigationTitle(Words.Tab.ledger)
        .toolbar(.hidden, for: .navigationBar)
        .navigationDestination(for: MenuRoute.self) { page($0) }
    }

    @ViewBuilder
    private var museumRoot: some View {
        if MuseumLayer.isOn {
            MuseumView(onTab: go, onEntry: { EntryRequest.shared.ask() })
        } else {
            // 舊的水族館（-oldAquarium，只有畫面測試在用）自己的底部有按鈕，分頁列墊在它下面。
            AquariumView(onRemember: openEntryNow)
                .safeAreaInset(edge: .bottom, spacing: 0) {
                    VStack(spacing: Gap.group) {
                        ToastSlot()
                        RootTabBar(
                            tab: .museum, showsMuseum: true, onPick: go, onEntry: { EntryRequest.shared.ask() }
                        )
                    }
                    .padding(.horizontal, Gap.screenMargin)
                    .padding(.bottom, Gap.group)
                    .background(Theme.background)
                }
        }
    }

    @ViewBuilder
    private func page(_ target: MenuRoute) -> some View {
        switch target {
        case .analysis: AnalysisView()
        case .settings: SettingsView()
        }
    }

    private func go(_ target: RootTab) {
        ledgerRoute = []
        tab = target
    }

    /// 對帳看的是今天：過了半夜沒關 app 的話先換日。
    private func openReconcile() {
        model.refreshToday()
        showReconcile = true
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

    /// 要開記一筆（開 app、小工具、控制中心、分頁列的加號）。已經有別的畫面開著就不打斷，免得填到一半的不見。
    /// animated 是 false 的時候直接出現，不做升起來的動畫（只有開 app 那一次）。
    private func openEntryIfAsked(animated: Bool = true) {
        let request = EntryRequest.shared
        guard request.asked else { return }
        request.asked = false
        guard !showEntry, !hasPresentedScreen else { return }
        model.refreshToday()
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
