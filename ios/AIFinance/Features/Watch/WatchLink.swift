import FinanceCore
import Foundation
import Observation
import UIKit
import WatchConnectivity

/// 手錶記帳，手機這一邊。整個 App 只有這一份。
///
/// - 手機 → 手錶：買了沒、現在哪一本帳、幾個分類、還能花多少（WatchContext）。
///   資料讀好、回到前景、紀錄或帳本變了、買斷狀態變了都會重送；內容沒變就不送。沒配對手錶或手錶沒裝 app 就不動作。
/// - 手錶 → 手機：一筆支出（WatchEntry）。收到先存好（WatchInboxStore），帳本讀好了就走平常記一筆的 LedgerModel.add。
///   手錶重送同一筆只會記一次。沒買、退款之後送到的也照樣記：那是使用者已經按下去的帳。
///
/// app 被手錶在背景叫醒時畫面不一定會建，帳本就不會讀；那些帳先留在收件匣，下次打開 app 才記進去。
@MainActor
final class WatchLink {
    static let shared = WatchLink()

    private let inbox: WatchInboxStore
    /// WCSession 只弱參考它的 delegate，這裡要留著。
    private let receiver: WatchReceiver
    /// 畫面測試不連手錶。
    private let isTest: Bool
    private weak var model: LedgerModel?
    /// 最後一次送給手錶的。一樣就不再送。
    private var lastSent: WatchContext?
    private var watching = false

    private init() {
        #if DEBUG
        isTest = AppConfig.current.inMemory || AppConfig.current.wipe
        #else
        isTest = false
        #endif
        inbox = WatchInboxStore(defaults: isTest ? nil : .standard)
        receiver = WatchReceiver(inbox: inbox)
    }

    /// 開 App 時叫一次，資料還沒讀也要叫：手錶排著的帳會在 app 一啟動就送過來。
    func start() {
        guard !isTest, WCSession.isSupported() else { return }
        let session = WCSession.default
        session.delegate = receiver
        session.activate()
    }

    /// 清除所有資料（Preferences.reset）。
    func forgetInbox() { inbox.forget() }

    /// 資料讀好時叫一次。
    func attach(_ model: LedgerModel) {
        self.model = model
        #if DEBUG
        WatchDemo.feed(receiver)
        #endif
        refresh()
        guard !watching else { return }
        watching = true
        watch(model)
        NotificationCenter.default.addObserver(
            forName: UIApplication.didBecomeActiveNotification, object: nil, queue: .main
        ) { _ in
            Task { @MainActor in WatchLink.shared.refresh() }
        }
    }

    /// 把收到的記進帳本，再把最新的狀況送給手錶。
    func refresh() {
        drain()
        push()
    }

    /// 手錶換了、或手錶剛裝好 app：上次送過的不算，重送一次。
    func resend() {
        lastSent = nil
        push()
    }

    // MARK: - 手錶 → 手機

    /// 收件匣裡等著的，一筆一筆記進帳本。帳本還沒讀好就先不動，讀好會再叫一次。
    func drain() {
        guard let model, !model.loadFailed else { return }
        let waiting = inbox.waiting
        guard !waiting.isEmpty else { return }
        // app 可能在背景過了半夜，「今天」先對一次，日期才不會算錯。
        model.refreshToday()
        for entry in waiting {
            // 帳本裡已經有這個編號（上次記完還來不及劃掉 app 就被關了）：不再記。
            if model.allTransactions.contains(where: { $0.id == entry.id }) {
                inbox.finish(entry.id)
                continue
            }
            let fields = TxnFields(
                type: .expense, amount: entry.amount, occurredOn: day(of: entry, in: model),
                categoryId: entry.categoryId
            )
            // 記在手錶當時顯示的那一本；那一本不在了就記進現在這一本。
            let ledger = entry.ledgerId.flatMap { id in model.ledgerList.contains(where: { $0.id == id }) ? id : nil }
            // 沒存成就留在收件匣，下次再試。
            if model.add(fields, to: ledger, id: entry.id) { inbox.finish(entry.id) }
        }
    }

    /// 這一筆算哪一天：手錶上按下去的那一天。手錶的時間比今天晚、或離譜地早，就算今天。
    private func day(of entry: WatchEntry, in model: LedgerModel) -> String {
        let day = model.days.day(of: Date(timeIntervalSince1970: entry.createdAt))
        let earliest = model.days.adding(days: -Self.oldestDays, to: model.today)
        return day > model.today || day < earliest ? model.today : day
    }

    /// 手錶離開手機最久多少天還照手錶的日期記。
    private static let oldestDays = 366

    // MARK: - 手機 → 手錶

    private func push() {
        guard !isTest, WCSession.isSupported(), let model, !model.loadFailed else { return }
        let session = WCSession.default
        guard session.activationState == .activated, session.isPaired, session.isWatchAppInstalled else { return }
        let context = makeContext(model)
        guard context != lastSent, let packed = WatchWire.pack(context) else { return }
        do {
            try session.updateApplicationContext(packed)
            lastSent = context
        } catch {
            // 沒送成：下次有變化或回到前景再送。
            lastSent = nil
        }
    }

    private func makeContext(_ model: LedgerModel) -> WatchContext {
        let ledger = model.currentLedger
        let isUnlocked = FullVersion.shared.isUnlocked
        // 沒買就不送分類和預算，手錶只會顯示一句話。
        let categories = isUnlocked
            ? WatchPicks.categories(
                shown: model.book.shown(of: .expense), rows: model.transactions, today: model.today, days: model.days
            )
            : []
        return WatchContext(
            isUnlocked: isUnlocked, ledgerId: ledger.id, ledgerName: ledger.name,
            sign: model.travel?.currency.sign ?? Money.home,
            categories: categories,
            budgetLine: isUnlocked ? model.home.budget.map(AnalysisText.homeBudget) : nil
        )
    }

    /// 等資料變。onChange 只會叫一次，而且是在值要變之前叫，所以排到這一輪做完再送，送完重新等下一次。
    private func watch(_ model: LedgerModel) {
        withObservationTracking {
            _ = model.transactions
            _ = model.budgets
            _ = model.fixed
            _ = model.book
            _ = model.today
            _ = model.currentLedgerId
            _ = model.ledgerList
            _ = FullVersion.shared.isUnlocked
        } onChange: {
            Task { @MainActor [weak self, weak model] in
                guard let self, let model else { return }
                self.push()
                self.watch(model)
            }
        }
    }
}

/// WatchConnectivity 的回呼。都在背景執行緒叫，所以另外放一個類別，不跟畫面的資料混在一起。
final class WatchReceiver: NSObject, WCSessionDelegate {
    private let inbox: WatchInboxStore

    init(inbox: WatchInboxStore) {
        self.inbox = inbox
    }

    /// 收下一筆。要在這個函式回去之前存好：回去之後系統就當作送到了，不會再送。
    func take(_ userInfo: [String: Any]) {
        guard let entry = WatchWire.entry(from: userInfo) else { return }
        inbox.receive(entry)
        Task { @MainActor in WatchLink.shared.drain() }
    }

    func session(_ session: WCSession, didReceiveUserInfo userInfo: [String: Any] = [:]) {
        take(userInfo)
    }

    func session(
        _ session: WCSession, activationDidCompleteWith activationState: WCSessionActivationState, error: (any Error)?
    ) {
        Task { @MainActor in WatchLink.shared.refresh() }
    }

    /// 手錶裝好或移除 app、配對變了。
    func sessionWatchStateDidChange(_ session: WCSession) {
        Task { @MainActor in WatchLink.shared.resend() }
    }

    func sessionDidBecomeInactive(_ session: WCSession) {}

    /// 換了一支手錶：重新連上新的那支。
    func sessionDidDeactivate(_ session: WCSession) {
        session.activate()
        Task { @MainActor in WatchLink.shared.resend() }
    }
}

#if DEBUG
/// 畫面測試用（-watchDemo）：假裝手錶送來兩筆，其中一筆送了兩次。走的是真的收件和記帳那條路，只是不經過藍牙。
/// 記好之後這個月支出應該是 155：120 只算一次，加上 35。
enum WatchDemo {
    private static let repeated = UUID(uuid: (0xBA, 0x1C, 0xA1, 0, 0, 0, 0x40, 0, 0x80, 0, 0, 0, 0, 0, 0x0E, 0x01))
    private static let other = UUID(uuid: (0xBA, 0x1C, 0xA1, 0, 0, 0, 0x40, 0, 0x80, 0, 0, 0, 0, 0, 0x0E, 0x02))

    static func feed(_ receiver: WatchReceiver) {
        guard ProcessInfo.processInfo.arguments.contains("-watchDemo") else { return }
        let now = Date().timeIntervalSince1970
        let food = Categories.named("飲食").id
        let rows = [
            WatchEntry(id: repeated, amount: 120, categoryId: food, createdAt: now, ledgerId: nil),
            WatchEntry(id: repeated, amount: 120, categoryId: food, createdAt: now, ledgerId: nil),
            WatchEntry(id: other, amount: 35, categoryId: Categories.named("交通").id, createdAt: now, ledgerId: nil),
        ]
        for row in rows {
            if let packed = WatchWire.pack(row) { receiver.take(packed) }
        }
    }
}
#endif
