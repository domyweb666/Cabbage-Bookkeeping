import FinanceCore
import SwiftUI
import UIKit
import VeggieKit

@main
struct AIFinanceApp: App {
    /// 只為了接共用帳本的邀請連結（Features/Shared/SharedInvite.swift）。
    @UIApplicationDelegateAdaptor(AppDelegate.self) private var delegate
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
            if config.bidDemo == nil { try? store.save(demo.transactions(today: today, days: days)) }
            demo.budgets(today: today, days: days).forEach { try? store.save($0) }
            demo.fixed(today: today, days: days).forEach { try? store.save($0) }
            if config.aquariumPlayed {
                let played = AquariumDemo(
                    today: today, transactions: demo.transactions(today: today, days: days), days: days
                )
                try? store.save([played.goal])
                played.reconciliations.forEach { try? store.save($0, with: nil) }
                try? store.save(played.state)
            }
        }
        if let bids = config.bidDemo {
            let days = Days.local
            let today = config.today ?? bids.today
            try? store.save(bids.transactions(today: today, days: days))
            try? store.save(bids.state(today: today, days: days))
        }
        if let museum = config.museumDemo {
            let content = museum.content(today: config.today ?? MuseumDemo.today, days: Days.local)
            try? store.save(content.transactions)
            try? store.save(content.budgets)
            content.reconciliations.forEach { try? store.save($0, with: nil) }
            try? store.save(content.state)
        }
        // 旅行帳本的假資料（-travelDemo）：多一本日圓的。
        TravelDemo.seed(store, config: config)
        // 畫面測試互不影響：設定從頭開始，要的話連手機上的資料庫也清掉。
        if config.inMemory || config.wipe { Preferences.forget() }
        // 畫面測試驗「更新後第一次打開」：假裝上次打開的是比較舊的版本。
        if let version = config.lastOpenedVersion {
            UpdateNoticeSetup.center.setLastOpenedVersionForTesting(version)
        }
        if config.wipe { try? store.wipe() }
        // 問 Apple 買了完整版沒有，也開始聽家長同意、退款這些晚到的結果。
        FullVersion.shared.start()
        // 手錶記帳：手錶排著的帳，app 一啟動就會送過來，所以資料還沒讀就要先接好。
        WatchLink.shared.start()
        // 紀錄多的時候解全部資料要一段時間，放背景讀，主執行緒先把畫面畫出來（效能清單第 4 項）。
        _boot = State(initialValue: .loading(store))
    }

    private func load(_ store: LocalStore) async {
        let reader = store.reader
        let saved = await Task.detached(priority: .userInitiated) {
            Result { try reader.readAll() }
        }.value
        let model = LedgerModel(store: store, saved: saved)
        SharedLedgers.shared.start(model)
        // 固定支出到期前的提醒：資料讀好排一次，之後有變就重排。
        FixedReminders.shared.start(model)
        // 手錶記帳：把手錶送來的記進帳本，再把現在的狀況送給手錶。
        WatchLink.shared.attach(model)
        boot = .ready(model)
    }

    private static var showsSample: Bool {
        #if DEBUG
        return MuseumSampleView.hall != nil
        #else
        return false
        #endif
    }

    var body: some Scene {
        WindowGroup {
            Group {
                #if DEBUG
                // 水族館 3D 樣張（-museumSample 0）：整個畫面換成樣張。
                if MuseumSampleView.hall != nil { MuseumSampleView() }
                #endif
                if !Self.showsSample { switch boot {
                case .ready(let model):
                    // 主畫面 B：一個主畫面就是明細，選單在左上（Features/Home/RootView.swift）。
                    RootView()
                        // 成就：資料變了重新算、拿到時從上面滑一條下來（要在 environment(model) 裡面）。
                        .achievementsHost()
                        // 記帳小魚：第一次記某個分類，等視窗收了升起一張小卡（要在 environment(model) 裡面）。
                        .smallFishHost()
                        // 存錢存到了送一條魚，等視窗收了升起一張小卡（Features/Savings/SavingsGiftCard.swift）。
                        .savingsGiftHost()
                        // 更新提示：有新版本、更新後的新功能頁。等記一筆這類視窗收了才出現。
                        .updateNotices { model.hasAnyRecord }
                        .environment(model)
                case .loading(let store):
                    // 只有底色，一下子就換掉。不放「還沒有紀錄」，免得有紀錄的人先看到空的。
                    Theme.background.ignoresSafeArea()
                        .task { await load(store) }
                case .failed:
                    EmptyMessage(title: Words.Failure.storeTitle, message: Words.Failure.storeMessage)
                        .background(Theme.background.ignoresSafeArea())
                } }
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
