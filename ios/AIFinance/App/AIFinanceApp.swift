import FinanceCore
import SwiftUI
import UIKit
import VeggieKit

@main
struct AIFinanceApp: App {
    @State private var boot: Boot

    /// 開 app 的三個樣子：資料還在背景讀、讀好了、資料庫打不開。
    private enum Boot {
        case loading(LocalStore)
        case ready(LedgerModel)
        case failed
    }

    init() {
        let config = AppConfig.current
        // 紀錄存在這支手機上，這份資料庫打不開就不能假裝沒事繼續記。
        guard let store = try? LocalStore(inMemory: config.inMemory) else {
            _boot = State(initialValue: .failed)
            return
        }
        if let demo = config.demo {
            let days = Days.local
            let today = config.today ?? days.day(of: Date())
            try? store.save(demo.transactions(today: today, days: days))
            demo.budgets(today: today, days: days).forEach { try? store.save($0) }
            demo.fixed(today: today, days: days).forEach { try? store.save($0) }
        }
        // 畫面測試互不影響：設定從頭開始，要的話連手機上的資料庫也清掉。
        if config.inMemory { Preferences.forget() }
        if config.wipe { try? store.wipe() }
        // 廣告 SDK 先在背景準備，切到明細、分析時比較快出來。
        Ads.start()
        // 紀錄多的時候解全部資料要一段時間，放背景讀，主執行緒先把畫面畫出來（效能清單第 4 項）。
        _boot = State(initialValue: .loading(store))
    }

    private func load(_ store: LocalStore) async {
        let reader = store.reader
        let saved = await Task.detached(priority: .userInitiated) {
            Result { try reader.readAll() }
        }.value
        boot = .ready(LedgerModel(store: store, saved: saved))
    }

    var body: some Scene {
        WindowGroup {
            Group {
                switch boot {
                case .ready(let model):
                    RootView()
                        .environment(model)
                case .loading(let store):
                    // 只有底色，一下子就換掉。不放「還沒有紀錄」，免得有紀錄的人先看到空的。
                    Theme.background.ignoresSafeArea()
                        .task { await load(store) }
                case .failed:
                    EmptyMessage(title: Words.Failure.storeTitle, message: Words.Failure.storeMessage)
                        .background(Theme.background.ignoresSafeArea())
                }
            }
            .onOpenURL { url in
                // 小工具按下去的網址。認得這一個，其他不理。還在讀資料時也先記著，畫面出來就開。
                if url.scheme == Shared.scheme, url.host() == Shared.entryHost {
                    EntryRequest.shared.ask()
                }
            }
            .tint(Theme.accent)
            // 設定頁選過的外觀。設在視窗上，彈出來的畫面也會一起變。
            .onAppear {
                let appearance = AppConfig.current.forceDark ? Appearance.dark : Appearance.stored
                appearance.apply()
            }
        }
    }
}

/// 一個主畫面加側邊選單（多米 2026-12-10，取代原本下面四格的分頁列）。開 app 停在主畫面。
/// 記一筆是主畫面最下面的大按鈕，點了彈出記一筆視窗。
/// 開 app 也自動彈出來（2026-11-27），離開超過 5 分鐘再回來也會彈。
private struct RootView: View {
    @Environment(LedgerModel.self) private var model
    @Environment(\.scenePhase) private var scenePhase

    @State private var page: Page = .home
    @State private var menuOpen = false
    @State private var showEntry = false
    /// 什麼時候退到背景。離開夠久再回來，當作「重新打開」，自動彈記一筆。
    @State private var leftAt: Date?

    /// 離開多久回來算重新打開。短短切去別的 app 看一下再回來，不打斷正在看的頁面。
    private static let reopenAfter: TimeInterval = 5 * 60

    var body: some View {
        ZStack {
            current
                .environment(\.isCurrentPage, !menuOpen)
                .environment(\.openMenu, { menuOpen = true })
                // 選單開著時，後面那頁讀螢幕的人摸不到。
                .accessibilityHidden(menuOpen)
            SideMenu(page: $page, isOpen: $menuOpen)
        }
        .sheet(isPresented: $showEntry, onDismiss: checkAchievements) {
            EntrySheet(mode: .new) { page = .home }
        }
        // 成就（多米 2026-12-10）：紀錄或預算變了就看有沒有新拿到的。
        // 記一筆的視窗開著時先不跳，等視窗收好再跳，小卡才看得到，也不會卡住收視窗的動畫。
        .achievementBanner()
        .onChange(of: model.allTransactions) { _, _ in checkAchievements() }
        .onChange(of: model.budgets) { _, _ in checkAchievements() }
        .onChange(of: page) { _, _ in
            model.refreshToday()
            checkAchievements()
        }
        .onAppear {
            AchievementCenter.shared.check(model.achievements)
            if AppConfig.current.autoEntry, !model.loadFailed { EntryRequest.shared.ask() }
            openEntryIfAsked()
        }
        .onChange(of: EntryRequest.shared.asked) { _, asked in
            if asked { openEntryIfAsked() }
        }
        .onChange(of: scenePhase) { _, phase in
            switch phase {
            case .background:
                leftAt = Date()
            case .active:
                model.refreshToday()
                if let leftAt, Date().timeIntervalSince(leftAt) >= Self.reopenAfter,
                   AppConfig.current.autoEntry, !model.loadFailed {
                    EntryRequest.shared.ask()
                }
                leftAt = nil
            default:
                break
            }
        }
    }

    /// 現在那一頁。分析頁每次記帳都會重算報表，只有看得到時才建。
    @ViewBuilder
    private var current: some View {
        switch page {
        case .home: LedgerView()
        case .analysis: AnalysisView()
        case .budget: BudgetPage()
        case .achievements: AchievementsPage()
        case .settings: SettingsView()
        }
    }

    /// 看有沒有新拿到的成就。有視窗開著時先不跳，等下次（收記一筆的視窗、換頁、再記一筆）再看；
    /// 沒慶祝過的會留著，不會漏掉。
    private func checkAchievements() {
        guard !showEntry, !hasPresentedScreen else { return }
        AchievementCenter.shared.check(model.achievements)
    }

    /// 要開記一筆（開 app、小工具、控制中心、主畫面的大按鈕）。已經有別的畫面開著就不打斷，免得填到一半的不見。
    private func openEntryIfAsked() {
        let request = EntryRequest.shared
        guard request.asked else { return }
        request.asked = false
        guard !showEntry, !hasPresentedScreen else { return }
        model.refreshToday()
        showEntry = true
    }

    private var hasPresentedScreen: Bool {
        UIApplication.shared.connectedScenes
            .compactMap { $0 as? UIWindowScene }
            .flatMap(\.windows)
            .contains { $0.rootViewController?.presentedViewController != nil }
    }
}
